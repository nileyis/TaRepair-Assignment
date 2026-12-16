import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_theme.dart';
import '../theme/appearance.dart';
import 'auth_service.dart';
import 'auth_widgets.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String _date(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
String _dateTime(DateTime d) => '${_date(d)} ${_two(d.hour)}:${_two(d.minute)}';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.auth, this.embedded = false});

  final AuthService auth;
  final bool embedded;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late Future<Map<String, dynamic>?> profile = widget.auth.currentProfile();
  late Future<List<Map<String, dynamic>>> history = loadHistory();

  Future<List<Map<String, dynamic>>> loadHistory() async {
    final rows = await widget.auth.client
        .from('login_history')
        .select('logged_in_at')
        .order('logged_in_at', ascending: false)
        .limit(5);
    return List<Map<String, dynamic>>.from(rows);
  }

  void reload() => setState(() {
    profile = widget.auth.currentProfile();
    history = loadHistory();
  });

  Future<void> edit(Map<String, dynamic> p) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileEditPage(auth: widget.auth, profile: p),
      ),
    );
    if (saved == true) reload();
  }

  Future<void> signOut() async {
    final navigator = Navigator.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await widget.auth.signOut();
    navigator.popUntil((route) => route.isFirst);
  }

  Future<void> deleteAccount() async {
    final client = widget.auth.client;
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;
    final deleted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeleteAccountDialog(client: client),
    );
    if (deleted != true || client.auth.currentUser?.id != userId) return;
    await client.auth.signOut(scope: SignOutScope.local);
  }

  Widget tile(IconData icon, String label, String? value) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: Icon(icon, color: AppTheme.blue),
      title: Text(label, style: const TextStyle()),
      subtitle: Text(
        (value == null || value.isEmpty) ? '—' : value,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.embedded
        ? null
        : AppBar(
            title: const Text('Profile'),
            actions: [
              IconButton(
                tooltip: 'Sign out',
                onPressed: signOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
    body: SafeArea(
      child: FutureBuilder<Map<String, dynamic>?>(
        future: profile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final p = snapshot.data;
          if (p == null) {
            return Center(
              child: TextButton(
                onPressed: reload,
                child: const Text('Could not load your profile. Retry'),
              ),
            );
          }
          final photo = (p['photo_url'] ?? '') as String;
          final verified =
              widget.auth.client.auth.currentUser?.emailConfirmedAt != null;
          final birthday = DateTime.tryParse('${p['birthday'] ?? ''}');
          final isAdmin = p['role'] == 'admin';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppTheme.navy, Color(0xFF2456CC)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 48,
                      backgroundColor: Colors.white,
                      backgroundImage: photo.isEmpty
                          ? null
                          : NetworkImage(photo),
                      child: photo.isEmpty
                          ? const Icon(
                              Icons.person,
                              size: 48,
                              color: AppTheme.navy,
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${p['full_name'] ?? ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      isAdmin ? 'Administrator' : 'Student',
                      style: const TextStyle(color: Color(0xFFDFE8FF)),
                    ),
                  ],
                ),
              ),
              CompletionCard(p),
              tile(Icons.alternate_email, 'Username', p['username'] as String?),
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(
                    Icons.email_outlined,
                    color: AppTheme.blue,
                  ),
                  title: const Text('Email', style: TextStyle()),
                  subtitle: Text(
                    '${p['email'] ?? widget.auth.client.auth.currentUser?.email ?? '—'}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  trailing: Icon(
                    verified ? Icons.verified : Icons.warning_amber_rounded,
                    color: verified ? Colors.green : Colors.orange,
                  ),
                ),
              ),
              tile(
                Icons.badge_outlined,
                isAdmin ? 'Staff ID' : 'Student ID',
                p['student_id'] as String?,
              ),
              tile(Icons.school_outlined, 'Faculty', p['faculty'] as String?),
              tile(Icons.phone_outlined, 'Phone', p['phone'] as String?),
              tile(
                Icons.cake_outlined,
                'Date of birth',
                birthday == null ? null : _date(birthday),
              ),
              tile(Icons.home_outlined, 'Address', p['address'] as String?),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => edit(p),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit profile'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChangePasswordPage(auth: widget.auth),
                  ),
                ),
                icon: const Icon(Icons.lock_reset),
                label: const Text('Change password'),
              ),
              const SizedBox(height: 16),
              SecurityCard(auth: widget.auth, profile: p, verified: verified),
              if (!isAdmin) PreferencesCard(auth: widget.auth),
              const AppearanceCard(),
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.history, color: AppTheme.blue),
                  title: const Text('Recent logins'),
                  children: [
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: history,
                      builder: (context, s) {
                        if (!s.hasData) {
                          return const ListTile(title: Text('Loading...'));
                        }
                        if (s.data!.isEmpty) {
                          return const ListTile(title: Text('No logins yet'));
                        }
                        return Column(
                          children: [
                            for (final row in s.data!)
                              ListTile(
                                leading: const Icon(Icons.login),
                                title: Text(
                                  _dateTime(
                                    DateTime.parse(
                                      row['logged_in_at'] as String,
                                    ).toLocal(),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (widget.embedded)
                TextButton.icon(
                  onPressed: signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Sign out'),
                ),
              if (p['role'] == 'student' && p['is_active'] == true)
                TextButton.icon(
                  onPressed: deleteAccount,
                  icon: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  label: Text(
                    'Delete account',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.client});

  final SupabaseClient client;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final password = TextEditingController();
  final confirmation = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  bool get ready =>
      password.text.isNotEmpty && confirmation.text.trim() == 'DELETE';

  Future<void> submit() async {
    if (busy || !ready) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.client.functions.invoke(
        'delete-student-account',
        body: {
          'password': password.text,
          'confirmation': confirmation.text.trim(),
        },
      );
      if (!mounted) return;
      if (result.status == 200) {
        password.clear();
        Navigator.pop(context, true);
        return;
      }
      setState(() => error = 'Account deletion could not finish. Try again.');
    } on FunctionException catch (e) {
      if (!mounted) return;
      final details = e.details;
      setState(() {
        error = details is Map && details['message'] is String
            ? details['message'] as String
            : 'Account deletion could not finish. Try again.';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Unable to complete deletion. Check your connection.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: const Text('Permanently delete account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently removes your account, profile, and personal '
                'account data. Maintenance reports and their evidence are '
                'retained without your account identity. This cannot be undone.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: password,
                obscureText: true,
                enabled: !busy,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Current password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmation,
                enabled: !busy,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Type DELETE'),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: TextStyle(color: colors.error)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: busy || !ready ? null : submit,
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            child: Text(busy ? 'Deleting...' : 'Delete account'),
          ),
        ],
      ),
    );
  }
}

class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key, required this.auth, required this.profile});

  final AuthService auth;
  final Map<String, dynamic> profile;

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  static const faculties = [
    'Faculty of Computing',
    'Faculty of Engineering',
    'Faculty of Business',
    'Faculty of Applied Sciences',
    'Other',
  ];

  final form = GlobalKey<FormState>();
  late final fullName = TextEditingController(
    text: '${widget.profile['full_name'] ?? ''}',
  );
  late final username = TextEditingController(
    text: '${widget.profile['username'] ?? ''}',
  );
  late final studentId = TextEditingController(
    text: '${widget.profile['student_id'] ?? ''}',
  );
  late final phone = TextEditingController(
    text: '${widget.profile['phone'] ?? ''}',
  );
  late final address = TextEditingController(
    text: '${widget.profile['address'] ?? ''}',
  );
  late String faculty = '${widget.profile['faculty'] ?? ''}';
  late DateTime? birthday = DateTime.tryParse(
    '${widget.profile['birthday'] ?? ''}',
  );
  late String photoUrl = '${widget.profile['photo_url'] ?? ''}';
  XFile? newPhoto;
  Uint8List? newPhotoBytes;
  bool busy = false;

  @override
  void dispose() {
    for (final c in [fullName, username, studentId, phone, address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pickPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 80,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      newPhoto = file;
      newPhotoBytes = bytes;
    });
  }

  Future<void> pickBirthday() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: birthday ?? DateTime(2004),
      firstDate: DateTime(1950),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => birthday = picked);
  }

  Future<String> uploadPhoto() async {
    final bytes = newPhotoBytes!;
    final extension = newPhoto!.name.split('.').last.toLowerCase();
    final mime = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => null,
    };
    if (mime == null || bytes.length > 2 * 1024 * 1024) {
      throw StateError('Choose a JPEG, PNG or WebP image under 2 MB.');
    }
    final uid = widget.auth.client.auth.currentUser!.id;
    final path = '$uid/avatar.$extension';
    final storage = widget.auth.client.storage.from('avatars');
    await storage.uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: mime, upsert: true),
    );
    return '${storage.getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      final name = username.text.trim().toLowerCase();
      final oldName = '${widget.profile['username'] ?? ''}';
      if (name != oldName && !await widget.auth.usernameAvailable(name)) {
        throw AuthException('That username is taken.');
      }
      if (newPhoto != null) photoUrl = await uploadPhoto();
      await widget.auth.client
          .from('profiles')
          .update({
            'full_name': fullName.text.trim(),
            'username': name,
            'student_id': studentId.text.trim().isEmpty
                ? null
                : studentId.text.trim(),
            'faculty': faculty,
            'phone': phone.text.trim(),
            'address': address.text.trim(),
            'birthday': birthday == null
                ? null
                : '${birthday!.year}-${_two(birthday!.month)}-${_two(birthday!.day)}',
            'photo_url': photoUrl.isEmpty ? null : photoUrl,
          })
          .eq('id', widget.auth.client.auth.currentUser!.id)
          .timeout(AuthService.timeout);
      if (!mounted) return;
      snack(context, 'Profile saved.');
      Navigator.pop(context, true);
    } on PostgrestException catch (e) {
      if (mounted) {
        snack(
          context,
          e.code == '23505'
              ? 'That username or student ID is already used.'
              : friendlyAuthError(e),
        );
      }
    } catch (e) {
      if (mounted)
        snack(context, e is StateError ? e.message : friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String label,
    IconData icon,
    TextEditingController controller,
    String? Function(String) check, {
    TextInputType? type,
    int maxLines = 1,
    int? maxLength,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextFormField(
      controller: controller,
      keyboardType: type,
      maxLines: maxLines,
      maxLength: maxLength,
      validator: (v) => check(v?.trim() ?? ''),
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.profile['role'] == 'admin';
    final options = {...faculties, if (faculty.isNotEmpty) faculty}.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: SafeArea(
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 56,
                  backgroundColor: AppTheme.border,
                  backgroundImage: newPhotoBytes != null
                      ? MemoryImage(newPhotoBytes!)
                      : photoUrl.isEmpty
                      ? null
                      : NetworkImage(photoUrl) as ImageProvider,
                  child: newPhotoBytes == null && photoUrl.isEmpty
                      ? const Icon(Icons.person, size: 56)
                      : null,
                ),
              ),
              TextButton.icon(
                onPressed: busy ? null : pickPhoto,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(
                  newPhotoBytes == null && photoUrl.isEmpty
                      ? 'Upload photo'
                      : 'Change photo',
                ),
              ),
              field(
                'Full name',
                Icons.badge_outlined,
                fullName,
                (v) => v.isEmpty ? 'Enter your name' : null,
              ),
              field(
                'Username',
                Icons.alternate_email,
                username,
                (v) => RegExp(r'^[a-zA-Z0-9_.]{3,30}$').hasMatch(v)
                    ? null
                    : '3-30 letters, numbers, _ or .',
              ),
              field(
                isAdmin ? 'Staff ID (7 digits)' : 'Student ID (7 digits)',
                Icons.numbers,
                studentId,
                (v) => v.isEmpty || RegExp(r'^[0-9]{7}$').hasMatch(v)
                    ? null
                    : 'ID must be 7 digits',
                type: TextInputType.number,
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<String>(
                  initialValue: faculty.isEmpty ? null : faculty,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Faculty',
                    prefixIcon: Icon(Icons.school_outlined),
                  ),
                  items: [
                    for (final f in options)
                      DropdownMenuItem(value: f, child: Text(f)),
                  ],
                  onChanged: (v) => faculty = v ?? '',
                ),
              ),
              field(
                'Phone',
                Icons.phone_outlined,
                phone,
                (v) => v.isEmpty || RegExp(r'^\+?[0-9 -]{8,15}$').hasMatch(v)
                    ? null
                    : 'Enter 8-15 digits',
                type: TextInputType.phone,
              ),
              OutlinedButton.icon(
                onPressed: pickBirthday,
                icon: const Icon(Icons.cake_outlined),
                label: Text(
                  birthday == null ? 'Select date of birth' : _date(birthday!),
                ),
              ),
              const SizedBox(height: 10),
              field(
                'Address',
                Icons.home_outlined,
                address,
                (v) => null,
                maxLines: 3,
                maxLength: 300,
              ),
              FilledButton(
                onPressed: busy ? null : save,
                child: Text(busy ? 'Saving...' : 'Save profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key, required this.auth});

  final AuthService auth;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final form = GlobalKey<FormState>();
  final password = TextEditingController();
  final confirm = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await widget.auth.setPassword(password.text);
      try {
        await widget.auth.client.rpc('record_password_change');
      } catch (_) {}
      if (!mounted) return;
      snack(context, 'Password changed.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) snack(context, friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Change password')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: password,
              obscureText: true,
              validator: (v) =>
                  (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
              decoration: const InputDecoration(
                labelText: 'New password',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: confirm,
              obscureText: true,
              validator: (v) =>
                  v != password.text ? 'Passwords do not match' : null,
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
                prefixIcon: Icon(Icons.lock_reset),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(busy ? 'Saving...' : 'Change password'),
            ),
          ],
        ),
      ),
    ),
  );
}

class CompletionCard extends StatelessWidget {
  const CompletionCard(this.p, {super.key});

  final Map<String, dynamic> p;

  @override
  Widget build(BuildContext context) {
    final fields = [
      p['full_name'],
      p['username'],
      p['student_id'],
      p['faculty'],
      p['phone'],
      p['birthday'],
      p['address'],
      p['photo_url'],
    ];
    final done = fields
        .where((v) => v != null && v.toString().isNotEmpty)
        .length;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.task_alt, color: AppTheme.blue),
        title: Text('Profile ${done * 100 ~/ fields.length}% complete'),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: LinearProgressIndicator(value: done / fields.length),
        ),
      ),
    );
  }
}

class SecurityCard extends StatelessWidget {
  const SecurityCard({
    super.key,
    required this.auth,
    required this.profile,
    required this.verified,
  });

  final AuthService auth;
  final Map<String, dynamic> profile;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final created = DateTime.tryParse('${profile['created_at'] ?? ''}');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: FutureBuilder<Map<String, dynamic>?>(
        future: auth.client
            .from('account_security')
            .select('last_password_change')
            .eq('user_id', auth.client.auth.currentUser!.id)
            .maybeSingle(),
        builder: (context, snapshot) {
          final changed = DateTime.tryParse(
            '${snapshot.data?['last_password_change'] ?? ''}',
          );
          return Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.shield_outlined,
                  color: AppTheme.blue,
                ),
                title: const Text('Account security'),
                subtitle: Text(
                  verified ? 'Email verified' : 'Email not verified yet',
                ),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.event_outlined),
                title: const Text('Member since'),
                trailing: Text(
                  created == null ? '—' : _date(created.toLocal()),
                ),
              ),
              ListTile(
                dense: true,
                leading: const Icon(Icons.password_outlined),
                title: const Text('Last password change'),
                trailing: Text(
                  changed == null ? '—' : _date(changed.toLocal()),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class PreferencesCard extends StatefulWidget {
  const PreferencesCard({super.key, required this.auth});

  final AuthService auth;

  @override
  State<PreferencesCard> createState() => _PreferencesCardState();
}

class _PreferencesCardState extends State<PreferencesCard> {
  final values = <String, bool>{
    'notify_report_updates': true,
    'notify_announcements': true,
    'email_notifications': true,
  };
  bool loaded = false;

  String get uid => widget.auth.client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final row = await widget.auth.client
          .from('user_preferences')
          .select()
          .eq('user_id', uid)
          .maybeSingle();
      if (row != null) {
        for (final key in values.keys.toList()) {
          values[key] = row[key] != false;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => loaded = true);
  }

  Future<void> change(String key, bool value) async {
    final old = values[key]!;
    setState(() => values[key] = value);
    try {
      await widget.auth.client.from('user_preferences').upsert({
        'user_id': uid,
        key: value,
      }, onConflict: 'user_id');
    } catch (e) {
      if (!mounted) return;
      setState(() => values[key] = old);
      snack(context, friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: Column(
      children: [
        const ListTile(
          leading: Icon(Icons.tune, color: AppTheme.blue),
          title: Text('Notification settings'),
        ),
        for (final (key, label) in [
          ('notify_report_updates', 'Report updates'),
          ('notify_announcements', 'Campus announcements'),
          ('email_notifications', 'Email notifications'),
        ])
          SwitchListTile(
            dense: true,
            title: Text(label),
            value: values[key]!,
            onChanged: loaded ? (v) => change(key, v) : null,
          ),
      ],
    ),
  );
}
