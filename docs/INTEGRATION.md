# TARepair team integration

## Shared backend

The database has six application tables. The three report states are Pending, In Progress and Resolved. The server creates the reference and initial timestamps. Report deadlines use the Asia/Kuala_Lumpur calendar.

- Use Supabase Auth and read your role from your own row in `public.profiles`. The database creates a student profile for each new Auth user. An authorized project operator assigns the administrator role from the database.
- To submit a report, insert `reporter_id`, `title`, `description`, `location`, `category` and optionally `image_path`. Use the authenticated user's ID as `reporter_id`.
- The student's report, activity, assignments and notifications queries are scoped to the authenticated user by row-level security. Students can update their own `full_name`, `student_id` and `faculty` and mark their own notifications as read.
- Use `assign_maintenance` and `update_report_status` for administrative writes. Both operations take the report's current `updated_at` version. Refresh the report after a version conflict. PostgreSQL updates the report, activity and notification in one transaction.

## Admin navigation and refresh

After Supabase initializes and your authentication module creates a session, navigate to `AdminGate` on `feature/admin`. The gate verifies the profile and mounts a navigator for the five admin screens. It removes those routes if the session is lost or the user fails the administrator check. Release builds require an authorized session from the authentication module.

The dashboard, reports list and report details use one shared Realtime subscription to `public.reports`. Changes are coalesced and refresh the visible screen. The screens also refresh on resume, after returning from another admin screen, and on pull-to-refresh. The backend changes the report row in the same transaction as assignments and progress updates, so one publication covers those workflows.

## Private report evidence

Upload report images to `tarepair-media` at `v2/reports/<student-uid>/<unique-file>` before inserting the report. The admin app uploads completion images to `v2/completion/<admin-uid>/<report-id>/<unique-file>`. Use JPEG, PNG or WebP files up to 5 MiB. Use signed URLs to view private images. The app requests URLs valid for ten minutes.

The app preserves an upload if the final database request times out and the result is unknown. Review whether that path is attached to a report before removing an unreferenced file.

## Database setup and verification

The deployed migration versions are tracked under `supabase/migrations`. On a fresh local Supabase stack, run `supabase init` once and then `supabase start` from the repository root. Apply the tracked migrations through the CLI. The legacy snapshot migration skips missing legacy tables on blank installs. Existing project backups remain restricted and must not be published to GitHub. The linked development project has applied migrations through `20261209063449`, including the admin workspace upgrade and privileged-helper permissions fix. Keep migration files in GitHub synchronized with the deployed database.

Use Supabase Auth administration to create synthetic development accounts in reserved domains such as `example.com`. Once a development administrator and the synthetic students exist, run `supabase/seed_demo.sql` to create six labeled reports. The seed distributes new demo reports among available synthetic accounts and skips existing demo references. Use three distinct synthetic student accounts for a three-owner demonstration.

Run `supabase/tests/admin_workflow.sql` in the development SQL editor to verify the report lifecycle and access rules. The workflow uses synthetic report content, simulates Auth claims with the authenticated database role and rolls back its writes.
