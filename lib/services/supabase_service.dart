import 'package:supabase_flutter/supabase_flutter.dart';

/// Singleton service for all Supabase Auth, Database, and Wallet operations.
class SupabaseService {
  SupabaseService._();
  static final SupabaseService instance = SupabaseService._();

  SupabaseClient get client => Supabase.instance.client;

  // ── Auth state ────────────────────────────────────────────────

  /// Stream that emits [AuthState] when auth status changes.
  Stream<AuthState> get authStateChanges => client.auth.onAuthStateChange;

  /// Currently signed-in user, or null.
  User? get currentUser => client.auth.currentUser;

  /// Current user's UUID, or null.
  String? get currentUserId => currentUser?.id;

  // ── Sign Up ───────────────────────────────────────────────────

  /// Creates a new user with [email] and [password], then ensures their
  /// profile (display_name, username, hoopay_balance) is saved in `users`.
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
    required String username,
    String? phoneNumber,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    final cleanDisplay = displayName.trim();
    final cleanUsername = username.trim().toLowerCase();
    final cleanPhone = phoneNumber?.trim() ?? '';

    final response = await client.auth.signUp(
      email: cleanEmail,
      password: password,
      data: {
        'display_name': cleanDisplay,
        'username': cleanUsername,
        'phone_number': cleanPhone,
      },
    );

    // Best-effort profile upsert when a session is active immediately.
    if (response.session != null && response.user != null) {
      try {
        await client.from('users').upsert({
          'id': response.user!.id,
          'display_name': cleanDisplay,
          'username': cleanUsername,
          'email': cleanEmail,
          'phone_number': cleanPhone,
          'profile_picture_url': '',
          'hoopay_balance': 200.0,
        });
      } on PostgrestException {
        // Trigger handle_new_user also creates the profile row.
      }
    }

    return response;
  }

  /// Saves or repairs the signed-in user's profile row in `users`.
  Future<void> ensureUserProfile({
    required String displayName,
    required String username,
    String? phoneNumber,
  }) async {
    final user = currentUser;
    if (user == null) throw StateError('No signed-in user.');

    final existing = await client
        .from('users')
        .select('id')
        .eq('id', user.id)
        .maybeSingle();

    final metaName = (user.userMetadata?['display_name'] ?? '').toString();
    final resolvedName =
        displayName.trim().isNotEmpty ? displayName.trim() : metaName;

    if (existing == null) {
      await client.from('users').insert({
        'id': user.id,
        'display_name': resolvedName,
        'username': username.trim().toLowerCase(),
        'email': (user.email ?? '').trim().toLowerCase(),
        'phone_number': phoneNumber?.trim() ?? '',
        'profile_picture_url': '',
        'hoopay_balance': 200.0,
      });
    } else {
      await client.from('users').update({
        if (resolvedName.isNotEmpty) 'display_name': resolvedName,
        'email': (user.email ?? '').trim().toLowerCase(),
        if (phoneNumber != null && phoneNumber.trim().isNotEmpty)
          'phone_number': phoneNumber.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', user.id);
    }
  }

  // ── Login ─────────────────────────────────────────────────────

  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    return await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  // ── Logout ────────────────────────────────────────────────────

  Future<void> logout() async {
    await client.auth.signOut();
  }

  // ── Reset Password ────────────────────────────────────────────

  Future<void> resetPassword({required String email}) async {
    await client.auth.resetPasswordForEmail(email.trim());
  }

  // ── User Profile ──────────────────────────────────────────────

  /// Fetches the `users` profile row for the current user.
  Future<Map<String, dynamic>?> getUserProfile() async {
    final uid = currentUserId;
    if (uid == null) return null;
    try {
      return await client.from('users').select().eq('id', uid).maybeSingle();
    } on PostgrestException {
      return null;
    }
  }

  /// Gets the display name of a user by [uid], fallback to metadata or 'Guest User'.
  Future<String> getDisplayName([String? uid]) async {
    final targetUid = uid ?? currentUserId;
    if (targetUid == null) return 'Guest User';

    try {
      final data = await client
          .from('users')
          .select('display_name')
          .eq('id', targetUid)
          .maybeSingle();
      final name = (data?['display_name'] ?? '').toString().trim();
      if (name.isNotEmpty) return name;
    } catch (_) {}

    if (targetUid == currentUserId) {
      final metaName =
          (currentUser?.userMetadata?['display_name'] ?? '').toString().trim();
      if (metaName.isNotEmpty) return metaName;
    }
    return 'Guest User';
  }

  // ── MARTIWOLLET ───────────────────────────────────────────────

  /// Fetches the user's MARTIWOLLET balance (default $200.0).
  Future<double> getMartiWalletBalance([String? uid]) async {
    final targetUid = uid ?? currentUserId;
    if (targetUid == null) return 200.0;
    try {
      final data = await client
          .from('users')
          .select('hoopay_balance')
          .eq('id', targetUid)
          .maybeSingle();
      if (data != null && data['hoopay_balance'] != null) {
        return (data['hoopay_balance'] as num).toDouble();
      }
      return 200.0;
    } catch (_) {
      return 200.0;
    }
  }

  /// Atomically deducts [amount] from user's MARTIWOLLET balance if sufficient.
  Future<bool> deductMartiWalletBalance(double amount, [String? uid]) async {
    final targetUid = uid ?? currentUserId;
    if (targetUid == null) return false;
    try {
      final res = await client.rpc('adjust_hoopay_balance', params: {
        'p_user_id': targetUid,
        'p_delta': -amount,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  /// Atomically adds [amount] to user's MARTIWOLLET balance.
  Future<bool> addMartiWalletBalance(double amount, [String? uid]) async {
    final targetUid = uid ?? currentUserId;
    if (targetUid == null) return false;
    try {
      final res = await client.rpc('adjust_hoopay_balance', params: {
        'p_user_id': targetUid,
        'p_delta': amount,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  // ── Shared Event / Request / Notification Helpers ─────────────

  /// Inserts a notification row into `notifications`.
  Future<void> sendNotification({
    required String recipientId,
    required String title,
    required String message,
    required String type,
    String? eventId,
    String? eventTitle,
    String? requestId,
    String? senderDisplayName,
  }) async {
    if (recipientId.isEmpty) return;
    try {
      await client.from('notifications').insert({
        'recipient_id': recipientId,
        'title': title,
        'message': message,
        'type': type,
        if (eventId != null && eventId.isNotEmpty) 'event_id': eventId,
        'event_title': eventTitle ?? '',
        if (requestId != null && requestId.isNotEmpty) 'request_id': requestId,
        'sender_display_name': senderDisplayName ?? '',
        'read': false,
      });
    } catch (_) {}
  }

  /// Accepts a pending join request, updates event guest counts, and notifies applicant.
  Future<void> acceptRequest({
    required String requestId,
    String? eventId,
    String? applicantId,
    required String eventTitle,
    String tier = '',
  }) async {
    await client
        .from('requests')
        .update({'status': 'Accepted'}).eq('id', requestId);

    if (eventId != null &&
        eventId.isNotEmpty &&
        applicantId != null &&
        applicantId.isNotEmpty) {
      await client.rpc('add_event_attendee', params: {
        'p_event_id': eventId,
        'p_user_id': applicantId,
        'p_tier': tier,
        'p_revenue_delta': 0,
      });
    }

    if (applicantId != null && applicantId.isNotEmpty) {
      await sendNotification(
        recipientId: applicantId,
        title: "Request Approved 🎉",
        message: "Your request for '$eventTitle' has been approved!",
        type: "approval",
        eventId: eventId,
        eventTitle: eventTitle,
        requestId: requestId,
      );
    }
  }

  /// Declines a join request (always refunds any paid ticket) and notifies applicant.
  Future<double> declineRequest({
    required String requestId,
    String? applicantId,
    String? eventId,
    required String eventTitle,
  }) async {
    final res = await client.rpc('owner_remove_guest_with_refund', params: {
      'p_request_id': requestId,
    });
    final double refundedAmount = (res is num) ? res.toDouble() : double.tryParse(res?.toString() ?? '') ?? 0.0;

    if (applicantId != null && applicantId.isNotEmpty) {
      final refundNote = refundedAmount > 0
          ? " \$${refundedAmount.toStringAsFixed(refundedAmount % 1 == 0 ? 0 : 2)} has been refunded to your MARTIWOLLET."
          : "";
      await sendNotification(
        recipientId: applicantId,
        title: "Request Declined",
        message: "Your request for '$eventTitle' was not accepted.$refundNote",
        type: "rejection",
        eventId: eventId,
        eventTitle: eventTitle,
        requestId: requestId,
      );
    }
    return refundedAmount;
  }

  /// Host removes an existing guest (ALWAYS refunds paid ticket even if allow_refund is false).
  Future<double> removeGuest({
    required String requestId,
    String? applicantId,
    String? eventId,
    required String eventTitle,
  }) async {
    final res = await client.rpc('owner_remove_guest_with_refund', params: {
      'p_request_id': requestId,
    });
    final double refundedAmount = (res is num) ? res.toDouble() : double.tryParse(res?.toString() ?? '') ?? 0.0;

    if (applicantId != null && applicantId.isNotEmpty) {
      final refundNote = refundedAmount > 0
          ? " \$${refundedAmount.toStringAsFixed(refundedAmount % 1 == 0 ? 0 : 2)} has been refunded to your MARTIWOLLET."
          : "";
      await sendNotification(
        recipientId: applicantId,
        title: "Removed from Event",
        message: "You have been removed from the guest list for '$eventTitle'.$refundNote",
        type: "removal",
        eventId: eventId,
        eventTitle: eventTitle,
        requestId: requestId,
      );
    }
    return refundedAmount;
  }

  /// Guest voluntarily leaves an event; refunds to MARTIWOLLET if event.allow_refund is true.
  Future<double> leaveEvent({
    required String eventId,
    String? userId,
  }) async {
    final targetUid = userId ?? currentUserId;
    if (targetUid == null || eventId.isEmpty) return 0.0;

    final res = await client.rpc('leave_event_with_refund', params: {
      'p_event_id': eventId,
      'p_user_id': targetUid,
    });
    return (res is num) ? res.toDouble() : double.tryParse(res?.toString() ?? '') ?? 0.0;
  }

  /// Parses an ISO-8601 timestamp string or DateTime into local DateTime.
  static DateTime? parseTimestamp(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value.toLocal();
    return DateTime.tryParse(value.toString())?.toLocal();
  }

  // ── Error Helpers ─────────────────────────────────────────────

  static String friendlyError(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'Invalid email or password.';
    }
    if (msg.contains('user already registered') ||
        msg.contains('already exists')) {
      return 'An account already exists with this email.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Please confirm your email address before logging in.';
    }
    if (msg.contains('password') && msg.contains('6')) {
      return 'Password is too weak. Use at least 6 characters.';
    }
    if (msg.contains('invalid email')) {
      return 'Please enter a valid email address.';
    }
    if (msg.contains('rate limit') || msg.contains('too many')) {
      return 'Too many failed attempts. Please try again later.';
    }
    return e.message;
  }

  static String friendlyDbError(PostgrestException e) {
    if (e.code == '23505') {
      return 'This username or record is already in use.';
    }
    if (e.code == '42501') {
      return 'Permission denied while saving your profile.';
    }
    return e.message;
  }
}
