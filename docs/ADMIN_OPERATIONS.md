# Admin operations upgrade

Home, Reports, Tasks, Teams and Insights are the five navigation destinations. The original five assessed admin screens remain intact. Tasks opens existing report details for assignment and status actions. Teams displays workload from report assignments; it does not edit department availability. Insights filters by submission date and displays current status, categories, locations and daily submission counts. CSV copies aggregate category counts to the clipboard. No new database tables or permissions are required. No student or authentication module was added.

Run dart format lib/admin/operations_views.dart lib/admin/admin_dashboard.dart lib/navigation/admin_workspace.dart, flutter analyze, flutter test and verify the new destinations on Android. Device testing is required.
