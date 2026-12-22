# 快兔配送 Flutter App

Independent Android/iOS rider app. The existing WeChat mini-program stays in `../front-rider`.

API target is supplied at build time with `API_BASE_URL`. Debug builds do not default to the production API, and the production host is blocked unless `ALLOW_PRODUCTION_API=true` is explicitly passed.

## Current MVP

- SMS login followed by a server-side rider-role check
- Rider delivery list and server-authoritative accept / arrive / pickup / deliver
- Wallet, income history, and withdrawal history
- Rider profile display and logout
- Foreground, one-shot location reporting during an active delivery

Automatic dispatch, push notifications, and continuous background tracking are not implemented. The current backend is in rider-grab mode and rejects auto dispatch. Do not present the local app as online until a server-side presence API exists.

## Build

For isolated rider testing, run the backend with the `test` Spring profile and a separate `fresh_db_test` schema. The test profile binds to localhost, uses the test-only SMS code, forces mock payment, and disables WeChat transfers. Do not use the `dev` or `prod` database for this test profile.

Build a test APK with an explicit test API address:

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:3002
```

For a physical Android device, forward the test API through an SSH tunnel and `adb reverse` before launching the app. Do not pass the production host to a test build.

iOS builds additionally require a complete Xcode installation, accepted Xcode license, and Apple signing configuration. App Store / Play Store distribution also requires the corresponding developer accounts and listing materials.
