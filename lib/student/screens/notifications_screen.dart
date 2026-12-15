// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:material_ui/material_ui.dart' as app;
import 'package:supabase_flutter/supabase_flutter.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.onNotificationsRead});

  final VoidCallback? onNotificationsRead;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late Future<List<Map<String, dynamic>>> _notifications;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _notifications = _loadAndMarkNotificationsRead();
  }

  Future<List<Map<String, dynamic>>> _loadAndMarkNotificationsRead() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Sign in to view notifications.');
    }

    final rows = await _client
        .from('notifications')
        .select('id,title,message,is_read,created_at,report_id')
        .eq('recipient_id', userId)
        .order('created_at', ascending: false)
        .limit(100);
    final notifications = List<Map<String, dynamic>>.from(rows);
    final unreadRows = await _client
        .from('notifications')
        .select('id')
        .eq('recipient_id', userId)
        .eq('is_read', false);
    final unreadIds = unreadRows
        .map((notification) => notification['id'])
        .toList();

    if (unreadIds.isNotEmpty) {
      await _client
          .from('notifications')
          .update({'is_read': true})
          .inFilter('id', unreadIds)
          .eq('recipient_id', userId);
      for (final notification in notifications) {
        notification['is_read'] = true;
      }
      if (mounted) widget.onNotificationsRead?.call();
    }
    return notifications;
  }

  void _reload() {
    if (!mounted) return;
    final request = _loadAndMarkNotificationsRead();
    setState(() {
      _notifications = request;
    });
  }

  Future<void> _refresh() async {
    final request = _loadAndMarkNotificationsRead();
    setState(() {
      _notifications = request;
    });
    await request;
  }

  Future<void> _markRead(Map<String, dynamic> notification) async {
    if (notification['is_read'] == true) return;
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _client
          .from('notifications')
          .update({'is_read': true})
          .eq('id', notification['id'])
          .eq('recipient_id', userId);
      if (mounted) _reload();
    } catch (error) {
      if (!mounted) return;
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Could not update notification: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final parent = app.Theme.of(context);
    final dark = parent.brightness == Brightness.dark;

    final colors =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF2456CC),
          brightness: parent.brightness,
        ).copyWith(
          primary: parent.colorScheme.primary,
          surface: parent.colorScheme.surface,
          onSurface: parent.colorScheme.onSurface,
          onSurfaceVariant: parent.colorScheme.onSurfaceVariant,
        );

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: colors,
        scaffoldBackgroundColor: parent.scaffoldBackgroundColor,
        appBarTheme: AppBarTheme(
          backgroundColor: dark ? const Color(0xFF1B2638) : Colors.white,
          foregroundColor: colors.onSurface,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      child: Localizations.override(
        context: context,
        delegates: const [DefaultMaterialLocalizations.delegate],
        child: ScaffoldMessenger(key: _messengerKey, child: _buildPage()),
      ),
    );
  }

  Widget _buildPage() => Scaffold(
    appBar: AppBar(
      title: const Text('Notifications'),
      actions: [
        IconButton(
          tooltip: 'Refresh notifications',
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _notifications,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load notifications.'),
                TextButton(onPressed: _reload, child: const Text('Retry')),
              ],
            ),
          );
        }

        final notifications = snapshot.data ?? [];
        if (notifications.isEmpty) {
          return const Center(child: Text('You have no notifications yet.'));
        }

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: notifications.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final notification = notifications[index];
              final isRead = notification['is_read'] == true;
              return ListTile(
                leading: Icon(
                  isRead
                      ? Icons.notifications_none
                      : Icons.notifications_active_outlined,
                ),
                title: Text(
                  '${notification['title'] ?? 'Notification'}',
                  style: TextStyle(
                    fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                  ),
                ),
                subtitle: Text('${notification['message'] ?? ''}'),
                trailing: isRead
                    ? null
                    : const Icon(Icons.circle, size: 10, color: Colors.blue),
                onTap: () => _markRead(notification),
              );
            },
          ),
        );
      },
    ),
  );
}
