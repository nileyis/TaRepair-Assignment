# TARepair verification

## Flutter

Checks ran on Flutter 3.50.2 and Dart 3.14.2 on 9 December 2026.

- `main`: `flutter analyze` reported no issues and the shared theme test passed.
- `feature/admin`: `flutter analyze` reported no issues and all seven tests passed.
- The widget tests cover dashboard navigation, status filtering, debounced search, list refresh after a change, assignment confirmation, resolution confirmation, and refreshed read-only report details. They use an in-memory service and exercise the Flutter screens without making live writes.

## Admin navigation update

- Verified the Overview and Reports tabs at a 393-pixel logical width. The dashboard count opens a filtered report list, and switching tabs preserves the report search and selected status.
- Inspected phone-sized renders of both tabs. The Android APK below is from the earlier build. Run the current branch from Android Studio for the updated interface.

## Android APK

- Gradle completed the signed debug APK for ARM64. The workspace disk filled after Dart compilation, so packaging resumed in temporary RAM using the compiled Flutter assets from commit `d92fe92`.
- Android build tools verified the APK signature, Flutter assets, `arm64-v8a` engine, package `my.edu.tarepair`, launch activity and internet permission. Minimum Android API is 24 and target API is 36.
- APK SHA-256 is `4e5015dc78df982f19e1c5db3100031e400e0e73fa6e5fb581dfb9056570cf52`.
- Gradle reported Kotlin plugin deprecations from upstream Android plugins.

## Live Supabase

- The project contains the six rebuilt application tables and six labeled demo reports. The earlier table rows and schema manifest are restricted to the legacy backup schema. Five existing Auth accounts remain.
- `supabase/tests/admin_workflow.sql` passed after the Realtime migration. It checked student submission, role escalation denial, direct status write denial, dashboard access denial, cross-student reading restrictions, assignment, stale version rejection, assignment editing, reassignment, progress, resolution, one assignment per report, audit history and owner notifications. Changes rolled back. A separate seed dry run verified that the six demo references remain unique.
- A request with the app's publishable key returned HTTP 200 from Auth health. Requests to the report table and admin view without a user session were denied.
- `public.reports` is in the `supabase_realtime` publication. Flutter refresh behavior was tested with a simulated event. Authenticated event delivery on an Android device remains unverified.
- The private media bucket and its RLS policies are deployed. The current demo dataset has one synthetic report owner and no attached images. The administrator confirmed live sign-in and dashboard loading on a Pixel 4a emulator before the navigation update. Camera and gallery picking, signed image rendering, and completion uploads still need an authenticated device session.

## Remaining verification and cleanup

- The Android redesign was verified with Flutter widgets and phone-sized renders. A device run of the redesigned version remains open.
- The single unreferenced legacy image is still in the private bucket. Its storage metadata is recorded in the restricted schema manifest. The image bytes need a verified backup before the approved deletion.
- The privileged `public.rls_auto_enable()` event-trigger helper no longer grants `EXECUTE` to `anon` or `authenticated` (verified on the live project). The two administrator RPC functions remain callable by authenticated users, but perform explicit database-side administrator checks. Supabase Auth leaked-password protection remains disabled and should be enabled in the Supabase dashboard where available. The rollback tests confirmed the assignment RPC rejects students. [Database Advisor checks](https://supabase.com/docs/guides/database/database-linter). [Auth password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

## Independent verification follow-up

- The live `supabase/tests/admin_workflow.sql` rollback test was executed again after the RLS helper permission change and returned success for administrator lifecycle operations, role restrictions, version conflicts, audit entries and notifications.
- A GitHub Actions workflow now checks formatting, runs Flutter static analysis and widget tests, and builds an Android debug APK for pull requests and main. Review actual run results in the repository Actions tab; do not infer APK success from tests alone.
- The missing `20261209062507_admin_workspace_features` migration was recovered from the deployed migration history and committed. The `20261209063449_secure_rls_event_trigger_privileges` migration is also recorded in GitHub.
