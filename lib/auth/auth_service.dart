import 'package:supabase_flutter/supabase_flutter.dart';

// All Supabase calls for login and user management live here
class AuthService {
  SupabaseClient get client => Supabase.instance.client;
  static const timeout = Duration(seconds: 25);

  static bool isValidStudentId(String value) =>
      RegExp(r'^[0-9]{7}$').hasMatch(value);

  Future<Map<String, dynamic>?> currentProfile() async {
    final user = client.auth.currentUser;
    if (user == null) return null;
    return client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle()
        .timeout(timeout);
  }

  Future<bool> usernameAvailable(String username) async {
    final result = await client
        .rpc('username_available', params: {'p_username': username})
        .timeout(timeout);
    return result == true;
  }

  // The person can type a username or an email
  Future<String> emailFor(String identifier) async {
    final id = identifier.trim();
    if (id.contains('@')) return id;
    final email = await client
        .rpc('email_for_username', params: {'p_username': id})
        .timeout(timeout);
    if (email == null) throw AuthException('Invalid login credentials');
    return email as String;
  }

  Future<void> signIn(String identifier, String password) async {
    final email = await emailFor(identifier);
    await client.auth
        .signInWithPassword(email: email, password: password)
        .timeout(timeout);
    final profile = await currentProfile();
    if (profile == null || profile['is_active'] == false) {
      await client.auth.signOut();
      throw AuthException('This account is deactivated. Contact an admin.');
    }
    try {
      await client.from('login_history').insert({'user_id': profile['id']});
    } catch (_) {} // a history failure must never block login
  }

  Future<AuthResponse> signUp({
    required String fullName,
    required String username,
    required String email,
    required String password,
    required String studentId,
  }) {
    if (!isValidStudentId(studentId.trim())) {
      throw AuthException('Student ID must be exactly 7 digits.');
    }

    return client.auth
        .signUp(
          email: email.trim(),
          password: password,
          data: {
            'full_name': fullName.trim(),
            'username': username.trim().toLowerCase(),
            'student_id': studentId.trim(),
          },
        )
        .timeout(timeout);
  }

  Future<void> verifySignupCode(String email, String code) => client.auth
      .verifyOTP(type: OtpType.signup, email: email, token: code.trim())
      .timeout(timeout);

  Future<void> resendSignupCode(String email) =>
      client.auth.resend(type: OtpType.signup, email: email).timeout(timeout);

  // Forgot password: a code is emailed, then the new password is set
  Future<void> sendResetCode(String email) => client.auth
      .signInWithOtp(email: email.trim(), shouldCreateUser: false)
      .timeout(timeout);

  Future<void> verifyResetCode(String email, String code) => client.auth
      .verifyOTP(type: OtpType.email, email: email.trim(), token: code.trim())
      .timeout(timeout);

  Future<void> setPassword(String password) => client.auth
      .updateUser(UserAttributes(password: password))
      .timeout(timeout);

  Future<void> signOut() => client.auth.signOut();
}
