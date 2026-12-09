# Verification report

Live database verification on 2026-12-09:
- Migration applied successfully; six application tables rebuilt, RLS enabled on all six, private media bucket retained, five teams seeded.
- Existing auth users and administrator role retained; old report records remain in restricted backup only.
- SQL rollback test passed using simulated authenticated JWT claims and the authenticated database role: student submission, automatic activity creation, denial of role escalation, denial of student assignment, denial of direct report status changes, cross-student report isolation, admin assignment, reassignment, progress update, resolution, single assignment constraint, activity and notification counts.
- The first test script failed because its local variable was ambiguous; the corrected test passed. All its test data was rolled back and zero live reports remained before demo seeding.
- Security advisor warnings: intentional deny-all legacy backup policies (informational), admin-gated SECURITY DEFINER RPCs, the pre-existing RLS event trigger helper, and disabled leaked-password protection. No full security certification is claimed.
- Demo seed uses only an existing reserved-domain student account and the retained admin as actor. Demo rows are explicitly labeled; no real incident is implied. No synthetic images or new Auth users were created.
- Flutter analysis, unit tests, dependency resolution, APK build, real Auth login, image upload and Android emulator checks remain unexecuted. The authoring environment does not have Flutter/Dart/Android SDK. Run the documented setup script and local checks.
- Automatic refresh occurs after returning from admin actions; no external realtime refresh implemented. Activity list is capped at 500 rows. Dashboard highlights a limited selection of reports. Actual image storage and network failure recovery need device testing.
