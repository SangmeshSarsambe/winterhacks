import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

/// The live connection to the server. Event names and payloads are in shared/events.md.
class SocketService {
  final connected = ValueNotifier(false);
  io.Socket? _socket;

  /// Connects, and keeps reconnecting by itself when the network drops.
  void connect(String serverUrl) {
    _socket = io.io(serverUrl, io.OptionBuilder().setTransports(['websocket']).disableAutoConnect().build())
      ..onConnect((_) => connected.value = true)
      ..onDisconnect((_) => connected.value = false)
      ..connect();
  }

  /// Listens for a server event. Call after [connect].
  void on(String event, void Function(dynamic data) handler) => _socket?.on(event, handler);

  /// Sends now, or once reconnected if the network is down.
  void sendWhenConnected(String event, Map<String, Object?> payload) => _socket?.emit(event, payload);

  /// Sends only while connected, so old positions are never delivered late.
  void send(String event, Map<String, Object?> payload) {
    if (connected.value) _socket?.emit(event, payload);
  }
}
