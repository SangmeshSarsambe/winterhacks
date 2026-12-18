import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../config.dart';
import '../models/place.dart';
import '../services/route_api.dart';
import '../theme.dart';

/// What the driver chose. [from] is null for their own position; [to] is null to pick it on the map.
class PlaceSearchResult {
  const PlaceSearchResult({this.from, this.to});

  final Place? from;
  final Place? to;
}

/// Search for where to start and where to go by name or address, like a maps app.
class PlaceSearchScreen extends StatefulWidget {
  const PlaceSearchScreen({super.key, required this.api, this.near, this.from});

  final RouteApi api;

  /// Places near here come first.
  final LatLng? near;
  final Place? from;

  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  final _fromText = TextEditingController();
  final _toText = TextEditingController();
  final _fromFocus = FocusNode();
  final _toFocus = FocusNode();
  Place? _from;
  var _editingFrom = false;
  List<Place> _results = const [];
  var _searching = false;
  String? _problem;
  Timer? _wait;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _from = widget.from;
    _fromText.text = _from?.name ?? '';
    _fromFocus.addListener(() {
      if (_fromFocus.hasFocus) _edit(from: true);
    });
    _toFocus.addListener(() {
      if (_toFocus.hasFocus) _edit(from: false);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    for (final controller in [_fromText, _toText]) {
      controller.dispose();
    }
    _fromFocus.dispose();
    _toFocus.dispose();
    super.dispose();
  }

  void _edit({required bool from}) {
    if (_editingFrom == from) return;
    setState(() => _editingFrom = from);
    _search((from ? _fromText : _toText).text);
  }

  void _search(String text) {
    _wait?.cancel();
    final request = ++_request;
    if (text.trim().length < AppConfig.placeSearchMinLength) {
      setState(() {
        _results = const [];
        _searching = false;
        _problem = null;
      });
      return;
    }
    setState(() => _searching = true);
    _wait = Timer(AppConfig.placeSearchDelay, () async {
      try {
        final found = await widget.api.searchPlaces(text.trim(), near: widget.near);
        if (request != _request || !mounted) return;
        setState(() {
          _results = found;
          _problem = found.isEmpty ? 'No places found. Check the spelling, or choose on the map.' : null;
        });
      } catch (problem) {
        if (request != _request || !mounted) return;
        debugPrint('Place search failed: $problem');
        setState(() {
          _results = const [];
          _problem = 'Could not search right now. Check your connection, or choose on the map.';
        });
      }
      if (request == _request && mounted) setState(() => _searching = false);
    });
  }

  void _choose(Place? place) {
    if (!_editingFrom) {
      Navigator.of(context).pop(PlaceSearchResult(from: _from, to: place));
      return;
    }
    setState(() => _from = place);
    _fromText.text = place?.name ?? '';
    _toFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final emptyQuery = (_editingFrom ? _fromText : _toText).text.trim().isEmpty;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: Column(
                      spacing: 8,
                      children: [
                        _Field(
                          controller: _fromText,
                          focus: _fromFocus,
                          hint: 'Your location',
                          icon: const Icon(Icons.radio_button_checked, size: 18, color: MapColors.blue),
                          onChanged: _search,
                        ),
                        _Field(
                          controller: _toText,
                          focus: _toFocus,
                          hint: 'Search for a place or address',
                          icon: const Icon(Icons.location_on, size: 20, color: MapColors.pin),
                          autofocus: true,
                          onChanged: _search,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_searching) const LinearProgressIndicator(minHeight: 2) else const Divider(height: 2),
            Expanded(
              child: ListView(
                children: [
                  if (_editingFrom)
                    _Row(icon: Icons.my_location, title: 'Your location', onTap: () => _choose(null)),
                  if (!_editingFrom && emptyQuery)
                    _Row(icon: Icons.map_outlined, title: 'Choose on map', onTap: () => _choose(null)),
                  if (_problem case final problem? when !_searching)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(problem, style: const TextStyle(fontSize: 16, color: MapColors.textMuted)),
                    ),
                  for (final place in _results)
                    _Row(
                      icon: Icons.location_on_outlined,
                      title: place.name,
                      subtitle: place.address,
                      onTap: () => _choose(place),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.focus,
    required this.hint,
    required this.icon,
    required this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;
  final Widget icon;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focus,
      autofocus: autofocus,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: icon,
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: MapColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: MapColors.line),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.onTap, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: const Color(0xFFF1F3F4),
        child: Icon(icon, size: 20, color: MapColors.textMuted),
      ),
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
      subtitle: switch (subtitle) {
        final text? when text.isNotEmpty => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
        _ => null,
      },
    );
  }
}
