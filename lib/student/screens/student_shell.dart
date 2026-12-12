import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/auth_service.dart';
import '../../auth/profile.dart';
import 'my_reports_screen.dart';
import 'notifications_screen.dart';
import 'report_issue_screen.dart';
import 'settings_screen.dart';
import 'student_dashboard_screen.dart';

class StudentShell extends StatefulWidget {
  const StudentShell({super.key});

  @override
  State<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends State<StudentShell> {
  int _index = 0;
  int _unreadNotifications = 0;
  final _openedTabs = <int>{};
  final _auth = AuthService();
  RealtimeChannel? _notificationChannel;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _watchNotifications();
  }

  void _watchNotifications() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    _refreshUnreadNotifications();
    _notificationChannel = _client
        .channel('student-notifications-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: userId,
          ),
          callback: (_) => _refreshUnreadNotifications(),
        )
        .subscribe();
  }

  Future<void> _refreshUnreadNotifications() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final rows = await _client
          .from('notifications')
          .select('id')
          .eq('recipient_id', userId)
          .eq('is_read', false);
      if (mounted) setState(() => _unreadNotifications = rows.length);
    } catch (error) {
      debugPrint('Could not load unread notification count: $error');
    }
  }

  @override
  void dispose() {
    final channel = _notificationChannel;
    if (channel != null) unawaited(_removeNotificationChannel(channel));
    super.dispose();
  }

  Future<void> _removeNotificationChannel(RealtimeChannel channel) async {
    await _client.removeChannel(channel);
  }

  void _goTo(int index) => setState(() {
    _index = index;
    _openedTabs.add(index);
  });

  @override
  Widget build(BuildContext context) {
    final pages = [
      StudentDashboardScreen(
        onReportIssue: () => _goTo(2),
        onViewAll: () => _goTo(1),
      ),
      const MyReportsScreen(),
      ReportIssueScreen(onSubmitted: () => _goTo(1)),
      _openedTabs.contains(3)
          ? ProfilePage(auth: _auth, embedded: true)
          : const SizedBox.shrink(),
      _openedTabs.contains(4)
          ? NotificationsScreen(
              onNotificationsRead: () {
                if (mounted) setState(() => _unreadNotifications = 0);
              },
            )
          : const SizedBox.shrink(),
      _openedTabs.contains(5)
          ? const StudentSettingsScreen()
          : const SizedBox.shrink(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _goTo,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.description_outlined),
            selectedIcon: Icon(Icons.description),
            label: 'My Reports',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_box_outlined),
            selectedIcon: Icon(Icons.add_box),
            label: 'Report',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unreadNotifications > 0,
              label: Text(
                _unreadNotifications > 99
                    ? '99+'
                    : '$_unreadNotifications',
              ),
              child: Icon(Icons.notifications_none),
            ),
            selectedIcon: Badge(
              isLabelVisible: _unreadNotifications > 0,
              label: Text(
                _unreadNotifications > 99
                    ? '99+'
                    : '$_unreadNotifications',
              ),
              child: Icon(Icons.notifications),
            ),
            label: 'Notifications',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
