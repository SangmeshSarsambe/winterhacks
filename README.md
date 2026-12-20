# Dhundh Kavach

A phone-based crash warning network for fog and smog.

When a vehicle brakes hard, stops suddenly or crashes, app users behind it on the same road and in the same direction get an instant voice alert and a pop-up over the lower half of the screen, so the map stays visible. Everyone within 1.5 km is warned. Warnings are yellow at first and turn red once a crash is confirmed: the driver does not answer "Are you OK?", or a second vehicle reports the same spot. The app always works as if in dense fog, where drivers cannot see the danger themselves, so it never depends on a weather estimate.

It runs on AWS: see [how we use AWS](docs/WRITEUP.md).

## See it

- **Demo video:** [watch on YouTube](https://youtu.be/S7tpvHCClKI)
- **Android app:** [download the APK](https://github.com/SangmeshSarsambe/winterhacks/releases/latest/download/dhundh-kavach.apk), with [install steps](https://github.com/SangmeshSarsambe/winterhacks/releases/latest)
- **Live dashboard:** [52-65-26-134.sslip.io](https://52-65-26-134.sslip.io)

## Repository layout

| Folder | Contents |
|---|---|
| `shared/` | Socket and REST contract, demo road data |
| `server/` | Node.js backend (Express, Socket.IO) |
| `simulator/` | Simulated cars on the demo road |
| `dashboard/` | Live map (HTML, JS, Leaflet) |
| `app/` | Flutter mobile app (Android first) |
| `infra/` | CloudFormation template for AWS |
| `docs/` | Writeup |

## Setup

Needs Node.js 20 or newer.

### Server

```bash
cd server
cp .env.example .env
npm install
npm run dev
```

Check it at http://localhost:3000/api/health, which returns `{"ok":true}`.

### Simulator

With the server running, in a second terminal:

```bash
cd simulator
cp .env.example .env
npm install
npm start
```

This places 20 cars on the demo road. They wait until you press **Start** on the dashboard.

### Dashboard

The server also serves the dashboard. Open http://localhost:3000 to see the cars moving on a live map.

Press **Start** to set the cars driving. The panel shows how many are driving and their average speed, and each car shows its own speed. Click a car on the map, or pick it from the list, then press **Crash it** or **Brake it hard**. Cars behind it turn red or yellow, and the red ones slow down. Cars ahead and cars going the other way are not affected. **Reset** sends every car back to its starting place, ready for **Start**.

### Tests

```bash
cd server
npm test    # includes an end-to-end run of the server and simulator
```

### Mobile app

Needs Flutter. To run it in a browser, without Android Studio:

```bash
cd app
flutter run -d web-server --web-port 8080
```

Open http://localhost:8080, allow location access and press **Start trip**. With the server running, you appear on the dashboard.

To get a warning without driving, with the simulator running:

1. On the dashboard, press **Reset**. In the app, turn on **Demo drive**, which places you between cars 9 and 10.
2. Press **Start** on the dashboard and **Start trip** in the app. The map follows you and turns so the road ahead points up, with the nearest danger at the top and your speed at the bottom. Turn the map with two fingers if you like: **Recentre** brings it back.

   On Android, going back or to the home screen does not end the trip. The map shrinks into a small floating window, and a notification shows the road ahead with an **End trip** button. This works in a demo drive too.
3. On the dashboard, crash car 1. The app warns you of a possible accident in yellow, then in red once it is confirmed, each with a sound and voice. A 1.5 km circle marks the crash zone on the map. If you are still above 50 km/h inside it, the alarm repeats. On a phone the alert sounds like an alarm at full volume, even in silent mode, then the volume goes back to where it was.
4. To warn the cars behind you instead, press **Brake hard** or **Crash** in the app. A crash also starts an "Are you OK?" countdown, with a button to call 112. **I'm OK** turns the crash into a stopped vehicle for the cars behind. On a phone with a motion sensor, shaking it hard several times during a demo drive counts as a crash too.

To report something you pass, press **Report**, then **Stopped vehicle** or **Accident**. Cars behind you are warned.

Alerts are spoken in English or Hindi. Press the contacts icon to choose. Hindi needs a Hindi voice on the phone.

To set up the SOS, press the contacts icon at the top and add your name and up to five email addresses. If a crash countdown runs out without **I'm OK**, the server sends them your location. Locally it only prints the message in the server log. On AWS it sends an email.

To plan a route, press **Where to?** or **Directions** and search for a place or address, as in a maps app. You can also change where the route starts, or choose a place on the map. The route comes from OSRM through the server, with the number of crashes and stopped vehicles on it and the current weather along it from Open-Meteo, such as fog and how far you can see. The weather is only shown to you: warnings work the same in any weather. Start the trip, and a crash anywhere ahead on the route sends a quiet blue heads-up.

If the server is not at http://localhost:3000, add `--dart-define=SERVER_URL=<address>`.

### AWS

One command creates the server, database, logs and a $5 budget alert. First verify your email address in Amazon SES, in the same region.

```bash
aws cloudformation deploy --stack-name dhundh-kavach --template-file infra/template.yaml \
  --capabilities CAPABILITY_IAM --parameter-overrides Email=<verified address>
aws cloudformation describe-stacks --stack-name dhundh-kavach --query "Stacks[0].Outputs"
```

The second command shows the HTTPS address. It works about 10 minutes later, once the server has set itself up. Use it as `SERVER_URL` when you build the app. The server costs about $0.46 a day while it runs. To delete everything, run `aws cloudformation delete-stack --stack-name dhundh-kavach`.

## Credits and licences

| Name | Used for | Licence |
|---|---|---|
| [Express](https://expressjs.com) | HTTP server | MIT |
| [Socket.IO](https://socket.io) | Live connection | MIT |
| [Turf.js](https://turfjs.org) | Distances and positions along the road | MIT |
| [Zod](https://zod.dev) | Input validation | MIT |
| [dotenv](https://github.com/motdotla/dotenv) | Configuration | BSD-2-Clause |
| [Unbounded](https://fonts.google.com/specimen/Unbounded), [Inter](https://fonts.google.com/specimen/Inter), [JetBrains Mono](https://fonts.google.com/specimen/JetBrains+Mono) | Fonts | OFL 1.1 |
| [Leaflet](https://leafletjs.com) | Dashboard map | BSD-2-Clause |
| [AWS SDK for JavaScript](https://github.com/aws/aws-sdk-js-v3) | DynamoDB and SES | Apache-2.0 |
| [Caddy](https://caddyserver.com) | HTTPS on AWS, with certificates from [Let's Encrypt](https://letsencrypt.org) | Apache-2.0 |
| [sslip.io](https://sslip.io) | Free name for the server's address | Apache-2.0 (software) |
| [Flutter](https://flutter.dev) | Mobile app | BSD-3-Clause |
| [flutter_map](https://pub.dev/packages/flutter_map) | App map | BSD-3-Clause |
| [latlong2](https://pub.dev/packages/latlong2) | App coordinates | Apache-2.0 |
| [geolocator](https://pub.dev/packages/geolocator) | App location | MIT |
| [socket_io_client](https://pub.dev/packages/socket_io_client) | App live connection | MIT |
| [shared_preferences](https://pub.dev/packages/shared_preferences) | App local storage | BSD-3-Clause |
| [permission_handler](https://pub.dev/packages/permission_handler) | App permissions | MIT |
| [flutter_tts](https://pub.dev/packages/flutter_tts) | App voice alerts | MIT |
| [vibration](https://pub.dev/packages/vibration) | App vibration | BSD-2-Clause |
| [audioplayers](https://pub.dev/packages/audioplayers) | App alert sounds | MIT |
| [dio](https://pub.dev/packages/dio) | App requests to the REST API | MIT |
| [url_launcher](https://pub.dev/packages/url_launcher) | App button to call 112 | BSD-3-Clause |
| [sensors_plus](https://pub.dev/packages/sensors_plus) | App accelerometer | BSD-3-Clause |
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | Map tiles and road data, © OpenStreetMap contributors | ODbL 1.0 |
| [OSRM](https://project-osrm.org) | Demo road line, from its public demo server | BSD-2-Clause |
| [Photon](https://photon.komoot.io) by komoot | Place search, using OpenStreetMap data | Apache-2.0 (software), data ODbL |
| [Three.js](https://threejs.org) | Animation in the demo video | MIT |
| [Kokoro](https://github.com/hexgrad/kokoro) | Narration in the demo video | Apache-2.0 |
| [Poppins](https://fonts.google.com/specimen/Poppins) | Font in the demo video | OFL 1.1 |
| [Open-Meteo](https://open-meteo.com) | Weather along a planned route. Weather data by Open-Meteo.com | Data CC BY 4.0, free for non-commercial use |
