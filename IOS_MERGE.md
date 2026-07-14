# UTS iOS + Android design merge

- Dart UI: local Android design (`lib/main.dart` monolith, version 1.0.13+14)
- iOS native: GitHub `ios/` + push entitlements (`Runner.entitlements`, `UIBackgroundModes`)
- Bundle ID: `uts.cargo.uz` | Team: `4VWB7KUNL3` | API: `https://utsgroup.uz`
- Firebase: `GoogleService-Info.plist` matches `firebase_options.dart` (project uts-cargo-37fb0)
- Codemagic: workflow `ios-testflight` in `codemagic.yaml`

## Mac / Codemagic
```
flutter pub get
cd ios && pod install && cd ..
flutter build ipa --release --dart-define=API_BASE_URL=https://utsgroup.uz
```
