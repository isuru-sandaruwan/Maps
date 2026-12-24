# Maps

A personal map app for Android. It has its own map and search, built on
OpenStreetMap data, with turn-by-turn navigation inside the app.

## What it does

- Map with day and night looks, a 2D and 3D switch, and 3D buildings
- Search suggestions while typing, and nearby categories such as food and fuel
- Place details, saved places, Home, Work and recent places, kept on the phone
- Routes by car, motorbike, bicycle and on foot, with alternatives
- Navigation with voice, lanes, speed limits and automatic new routes. It goes
  on while the screen is off
- Buttons that open the same place in Google Maps for live traffic, bus times,
  reviews and Street View

Google's terms don't allow an app like this to show Google's own data, so
those features open the Google Maps app, and
arrival times in this app don't include live traffic. The links are free and need no key.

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
the map, Photon for search, Overpass for nearby places and Valhalla (run by
FOSSGIS) for routes. They have fair-use
limits, so use your own servers before giving the app to many people.

Map data © OpenStreetMap contributors, under the
[Open Database Licence](https://www.openstreetmap.org/copyright).
