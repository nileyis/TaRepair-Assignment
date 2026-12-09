# TARepair shared integration contract

Use Supabase Auth and the configured Supabase client. Never send role in user-editable profile metadata. A newly authenticated user receives a student profile via the auth trigger. The administrator role is set only through a privileged database operation.

Student report creation: insert reporter_id, title, description, location, category and optional image_path into public.reports. reporter_id must equal the authenticated user's UUID. Reference, status and timestamps are server-generated. Upload original evidence to tarepair-media at v2/reports/<uid>/<unique-file> before insertion.

Students read only their own reports, assignment records, activity and notifications. They may update only their own full_name, student_id and faculty fields and notification is_read. Administrator operations use assign_maintenance and update_report_status RPCs, not direct report updates. Both require the report's exact updated_at value for optimistic concurrency.

Admin entry: AdminGate verifies the signed-in user's profile before showing AdminDashboard. A temporary sign-in form is available only in debug builds; it is not the team's final login screen.

Lifecycle: Pending -> In Progress -> Resolved. Resolved is read-only. Urgency and overdue are indicators. All deadlines use campus time (Asia/Kuala_Lumpur). The v2 storage namespace isolates old files. Signed image URLs expire after ten minutes.

No teammate frontend is included. Tests and Android generation must be run on a local Flutter installation. Existing auth accounts were preserved for compatibility, and no real reports were copied into the rebuilt application. The legacy backup is restricted and must never be committed.

Limitations: dashboard attention shows a capped selection, the activity detail query is capped at 500 records, no realtime subscription is used; refresh occurs on returning from actions and pull-to-refresh. Uncertain network outcomes can leave unattached evidence uploads; reconcile these before removing. Live authentication, emulator and APK tests have not been run.
