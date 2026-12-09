# Android setup

Use Flutter 3.50.2, Java 17 or later, Android SDK Platform 36, Build Tools 36.0.0 and NDK 28.2.13676358. Run the commands from the repository root.

```sh
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter run
```

The Android project and Gradle wrapper are committed. To launch the admin demo, check out `feature/admin` and open a debug build. Sign in with the designated project administrator using the temporary development form. On `main`, teammates can integrate their authentication and student routes into the shared foundation.

For an APK to install on a development device, run `flutter build apk --debug`. The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`. Distribution requires your own Android signing configuration. The debug sign-in form is compiled out of profile and release builds.

The project URL and publishable key default to TARepair's development project. To use a different Supabase project, pass `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_KEY=...`. Use a publishable client key. Keep private keys, passwords and database exports out of the repository.
