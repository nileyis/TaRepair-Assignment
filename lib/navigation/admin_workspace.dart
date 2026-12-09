import 'package:material_ui/material_ui.dart';

import '../admin/admin_dashboard.dart';
import '../admin/operations_views.dart';
import '../admin/reports_list.dart';
import '../models/report.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';

class AdminWorkspace extends StatefulWidget {
  const AdminWorkspace({
    super.key,
    required this.service,
    required this.profile,
  });

  final AdminService service;
  final Data profile;

  @override
  State<AdminWorkspace> createState() => _AdminWorkspaceState();
}

class _AdminWorkspaceState extends State<AdminWorkspace> {
  int selectedTab = 0;
  bool reportsOpened = false;
  String reportStatus = 'All';
  int filterRequest = 0;

  void selectTab(int index) {
    if (selectedTab == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      selectedTab = index;
      if (index == 1) reportsOpened = true;
    });
  }

  void openReports(String status) {
    setState(() {
      selectedTab = 1;
      reportsOpened = true;
      reportStatus = status;
      filterRequest++;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: selectedTab == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && selectedTab != 0) selectTab(0);
    },
    child: Scaffold(
      body: IndexedStack(
        index: selectedTab,
        children: [
          TickerMode(
            enabled: selectedTab == 0,
            child: AdminDashboard(
              service: widget.service,
              profile: widget.profile,
              active: selectedTab == 0,
              onOpenReports: openReports,
              onOpenTab: selectTab,
            ),
          ),
          if (reportsOpened)
            TickerMode(
              enabled: selectedTab == 1,
              child: ReportsList(
                service: widget.service,
                active: selectedTab == 1,
                initialStatus: reportStatus,
                filterRequest: filterRequest,
              ),
            )
          else
            const SizedBox.shrink(),
          for (var index = 2; index < 5; index++)
            if (selectedTab == index)
              OperationsView(service: widget.service, mode: index)
            else
              const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.border)),
        ),
        child: NavigationBar(
          selectedIndex: selectedTab,
          onDestinationSelected: selectTab,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(Icons.assignment_rounded),
              label: 'Reports',
            ),
            NavigationDestination(
              icon: Icon(Icons.checklist_rounded),
              label: 'Tasks',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              label: 'Teams',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded),
              label: 'Insights',
            ),
          ],
        ),
      ),
    ),
  );
}
