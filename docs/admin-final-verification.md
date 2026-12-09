# Admin final verification

## Scope
Home, Reports, Departments and Analytics support the five core admin workflows. Maintenance personnel do not sign in. Assignment is a record of external coordination. Student and authentication modules remain owned by their respective contributors.

## Local checks
Run `flutter pub get`, `dart format lib test`, `flutter analyze`, `flutter test`, and `flutter build apk --debug`.

## Emulator checks
- Verify navigation at small screen sizes and enlarged text.
- Confirm report filters, empty results, pagination and preserved tab state.
- Assign a pending report, edit its assignment, record progress, resolve with and without evidence.
- Check date validation, unsaved changes, double taps, and interrupted connections.
- Check before/after evidence, zoom, missing images and private storage access.
- Check analytics against known records, including missing deadlines and Malaysia date boundaries.
- Verify student and anonymous users cannot access admin records or mutations.
- Verify the student sees the correct status and notifications after integration.
- Check branding, keyboard insets, screen reader labels and contrast.

## Outstanding
Database-side analytics aggregation, safe reconciliation of ambiguous upload timeouts, thumbnail caching, full accessibility and device verification, and shared authentication/profile/notification integration. No live database migration is included in this revision.
