# TARepair

Campus maintenance management for BMIT2073 at TAR UMT.

The shared foundation is on main; this branch includes the five administrative screens. It connects to the real TARepair Supabase project using a publishable client key and RLS. Student and final authentication frontends are intentionally excluded.

## Run on Windows

    git clone --branch feature/admin https://github.com/nileyis/TaRepair-Assignment.git
    cd TaRepair-Assignment
    powershell -ExecutionPolicy Bypass -File scripts/setup_android.ps1
    flutter analyze
    flutter test
    flutter run

Use the existing administrator's credentials in debug mode. The release build requires an authenticated administrator session. The Android scaffold and dependency lockfile are generated locally by the setup script. Do not rerun the destructive database migration against live data.

See docs/INTEGRATION.md, docs/SETUP.md and docs/VERIFICATION.md for contracts, setup and actual test status. The implementation has not been built or tested on a Flutter device yet.
