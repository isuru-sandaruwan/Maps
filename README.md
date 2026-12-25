# Maps

A personal map app for Android. It has its own map and search, built on
OpenStreetMap data, with turn-by-turn navigation inside the app.

## What it does

- Map with day and night looks, nine colour themes, natural
  colours that can be switched off, satellite images, a 2D and
  3D switch, and 3D buildings
- Search suggestions while typing, only for places in Sri Lanka, and nearby categories such as food and fuel
- Place details, saved places, Home, Work and recent places, kept on the phone
- Routes by car, motorbike, bicycle and on foot, with alternatives
- Live traffic from Mapbox on the map, on routes and in arrival times
- Navigation with voice, lanes, speed limits, a trip bar coloured by traffic,
  distances to toll gates and rest areas, and a new route right after a missed
  turn. Every two minutes it checks the traffic and offers a faster route if
  there is one. It goes on while the screen is off
- Three views while navigating: 2D, 3D, and 3D+ with road markings,
  bridges, traffic lights and an arrow on the turn
- Eleven vehicles in eight colours to choose from as the icon on the map
- Trips with up to nine stops, which can be changed on the way

The app never sends you to another map app. It doesn't show bus times, reviews
or Street View.

## Mapbox key

The app asks for your own Mapbox key when it first opens. Make a free account
at [mapbox.com](https://www.mapbox.com), open the
[access tokens page](https://console.mapbox.com/account/access-tokens/) and
copy the default public token, which starts with `pk.`. The app keeps it on the
phone. Never put it in this repository.

## Build

Needs [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later
and Android Studio.

    flutter pub get
    flutter test
    flutter run                          # on a connected phone
    flutter build apk --split-per-abi    # installable files

Release builds are signed with `android/key.properties` and
`android/app/release.jks`. Neither is in git. Keep a copy: Android only
installs an update over the old app when both were signed with the same key.

## Services

`lib/config.dart` lists the free public servers the app uses: OpenFreeMap for
the map, Photon for search and Overpass for nearby places. They have fair-use
limits, so use your own servers before giving the app to many people.

Mapbox draws the map and gives live traffic and routes, under its own terms and
with a free amount every month. A trip asks for a route about 30 to 60 times an
hour while driving, and once or twice for each missed turn.

Map data © OpenStreetMap contributors, under the
[Open Database Licence](https://www.openstreetmap.org/copyright).
