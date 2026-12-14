# Admin enhancement verification guide

## Scope

This branch extends the administrator workspace without changing student or
authentication screens. Supabase remains authoritative. No production schema
migration is required for the new decision-support features.

## Decision centre

Open the insights icon or the Maintenance decision centre card on the admin
dashboard. The centre examines up to 600 newest reports from the previous 90
campus calendar days. It does not represent a complete historic backlog.

The advisory score adds 40 for reported safety risk, 20 for blocked room use, 15
for deterioration, two per confirmation (maximum 15), two per unresolved day
(maximum 10), and 10 for an overdue assigned target, capped at 100. Safety flags
always trigger urgent review. Otherwise 75, 50 and 25 are the respective
Urgent, High and Medium thresholds. These are proposed project rules, not
official campus safety or service standards.

Department suggestions first require a case-insensitive category match and then
minimize open assignments plus twice the overdue count. The administrator must
review and apply the suggestion. Suggested target days are 0, 1, 3 and 7 for
Urgent, High, Medium and Low respectively; they are not official deadlines.

The GPS display is a relative north-up coordinate plot, not a basemap. It groups
positions on approximately 55 m cells near the equator; GPS accuracy and
overlapping markers limit interpretation. Repeated issue groups use normalized
recorded location and category, not proof of identical faults. The aggregate
CSV is copied to the device clipboard, not automatically shared or uploaded.

## Local data

The SQLite database stores category totals and aggregate metrics for up to one
day, and assignment selections (department, priority, target and expected
report version) for up to seven days. It does not save student names, report
text, photos, precise coordinates, passwords, tokens or assignment remarks.
Entries are scoped to the authenticated administrator. The application attempts
to clear entries when the account session ends. Drafts are explicitly saved and
restored, not automatically submitted. The existing version-checked remote
assignment RPC remains responsible for authorizing and committing changes.

The decision centre can display aggregate cache data if its network request
fails while an existing admin workspace session is available. It does not
bypass online login or role verification at startup.

## Verification checklist

- Run flutter analyze, flutter test, and the repository formatting check.
- Confirm the original administrator dashboard, reports, department, analytics,
  profile and logout still work.
- Create test reports as a student and verify safety flags, confirmations and
  assigned target changes are reflected after refresh.
- Compare recommendations for low risk, hazard, overdue, and zero-confirmation
  reports. Check the explanation and administrator override.
- Check selection restoration after navigating away or restarting, and rejection
  of drafts after a report version change.
- With an active admin session and a saved aggregate snapshot, disconnect the
  network, open the decision centre, and verify that only aggregates appear.
  Reconnect and refresh. Check that cached account data is not visible to a
  different account.
- Exercise GPS missing-data, permission-denied and comparison flows. Proximity
  is advisory and never proof of repair. No device coordinates are stored.
- Complete a test report using the two completion checks and optional evidence.
  Confirm that existing server status transitions and student notifications work.
- Verify student accounts cannot access admin-only report data or hints. Review
  RLS and private evidence access with authorized test accounts.
- Review all new code and explain the scoring, local/remote data design, and
  trade-offs in the presentation. Identify AI-assisted work accurately under
  the assignment's academic integrity rules.

## Limitations

Native map tiles, PDF export, native share sheet, background write queues,
bulk assignment, and durable free-text or photo drafts are not implemented by
this branch. The original report management and evidence functions remain
available. Do not treat the new features as production-ready until device,
authorization and automated checks have passed.
