# Android setup

Clone the repository. The admin implementation belongs on feature/admin. Open a PowerShell terminal in the cloned directory and run:

    powershell -ExecutionPolicy Bypass -File scripts/setup_android.ps1
    dart format lib test
    flutter analyze
    flutter test
    flutter run

The setup script generates the Android platform and Gradle wrapper using your installed Flutter SDK. This is required because the authoring environment has no Flutter SDK. The Supabase project URL and publishable client key are configured; no secret keys or passwords are committed.

Use your existing authorized administrator account in the debug entry point on feature/admin. Release builds require a real authenticated admin session supplied by the future authentication module. The main branch intentionally contains only shared infrastructure.

The live database migration has already been applied. Do not rerun the destructive rebuild SQL on a database with new reports.
