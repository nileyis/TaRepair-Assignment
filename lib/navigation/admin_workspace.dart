import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tarepair/auth/auth_service.dart';
import 'package:tarepair/auth/profile.dart';

import '../admin/admin_dashboard.dart';
import '../admin/operations_views.dart';
import '../admin/reports_list.dart';
import '../models/report.dart';
import '../services/admin_local_store.dart';
import '../services/admin_service.dart';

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
  final _auth = AuthService();

  StreamSubscription<String?>? _cacheSession;
  String? _cacheAccount;
  bool profileOpened = false;

  @override
  void initState() {
    super.initState();

    final account = widget.service.currentAccountId;
    if (account == null || widget.profile['id'] != account) return;

    _cacheAccount = account;

    _cacheSession = widget.service.accountChanges.listen((_) {
      if (widget.service.currentAccountId != account) {
        unawaited(
          AdminLocalStore.instance.clear(account).catchError((Object _) {}),
        );
      }
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    final account = _cacheAccount;
    unawaited(_cacheSession?.cancel());

    if (account != null && widget.service.currentAccountId != account) {
      unawaited(
        AdminLocalStore.instance.clear(account).catchError((Object _) {}),
      );
    }

    super.dispose();
  }

  void selectTab(int index) {
    if (selectedTab == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      selectedTab = index;
      if (index == 1) reportsOpened = true;
      if (index == 4) profileOpened = true;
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
          for (var index = 2; index < 4; index++)
            TickerMode(
              enabled: selectedTab == index,
              child: OperationsView(
                service: widget.service,
                mode: index,
                active: selectedTab == index,
              ),
            ),
          if (profileOpened)
            TickerMode(
              enabled: selectedTab == 4,
              child: ProfilePage(auth: _auth),
            )
          else
            const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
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
              icon: Icon(Icons.business_outlined),
              label: 'Departments',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded),
              label: 'Analytics',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    ),
  );
}
