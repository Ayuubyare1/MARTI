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
        title: "Request Approved",
        message: "You're approved for '$eventTitle'.",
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
          ? " (\$${refundedAmount.toStringAsFixed(refundedAmount % 1 == 0 ? 0 : 2)} refunded)"
          : "";
      await sendNotification(
        recipientId: applicantId,
        title: "Request Declined",
        message: "Your request for '$eventTitle' was declined$refundNote.",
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
          ? " (\$${refundedAmount.toStringAsFixed(refundedAmount % 1 == 0 ? 0 : 2)} refunded)"
          : "";
      await sendNotification(
        recipientId: applicantId,
        title: "Removed from Event",
        message: "You were removed from '$eventTitle'$refundNote.",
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

  // ── Direct Event Invitations ───────────────────────────────────

  /// Sends a direct invitation from an event host to a user, with chosen tier & free/paid option.
  /// Returns null on success or a friendly error message if already invited/joined.
  Future<String?> sendEventInvitation({
    required Map<String, dynamic> event,
    required String recipientId,
    required String recipientName,
    required String codeType,
    required String codeUsed,
    required bool isFreeInvite,
    required double ticketPrice,
    String personalMessage = '',
  }) async {
    final hostId = currentUserId;
    if (hostId == null || recipientId.isEmpty) return 'Not authenticated.';
    final eventId = (event['id'] ?? '').toString();
    if (eventId.isEmpty) return 'Invalid event.';

    // Check if recipient is already a guest or has a pending request
    final existingReq = await client
        .from('requests')
        .select('status')
        .eq('event_id', eventId)
        .eq('applicant_id', recipientId);
    for (final row in existingReq) {
      final st = (row['status'] ?? '').toString();
      if (st == 'Accepted') return '$recipientName has already joined this event.';
      if (st == 'Pending') return '$recipientName already has a pending join request.';
    }

    // Check if an active Pending invitation already exists
    final existingInv = await client
        .from('invitations')
        .select('id, status')
        .eq('event_id', eventId)
        .eq('recipient_id', recipientId)
        .eq('status', 'Pending');
    if (existingInv.isNotEmpty) {
      return '$recipientName already has a pending invitation for this event.';
    }

    final hostName = await getDisplayName(hostId);
    final eventTitle = (event['title'] ?? 'Event').toString();
    final eventDate = (event['date'] ?? '').toString();
    final eventTime = (event['time'] ?? '').toString();
    final eventLocation = (event['location'] ?? '').toString();
    final bool allowRefund = event['allowRefund'] == true;

    final inserted = await client.from('invitations').insert({
      'event_id': eventId,
      'event_title': eventTitle,
      'event_date': eventDate,
      'event_time': eventTime,
      'event_location': eventLocation,
      'host_id': hostId,
      'host_name': hostName,
      'recipient_id': recipientId,
      'recipient_name': recipientName,
      'code_type': codeType.toLowerCase(),
      'code_used': codeUsed,
      'is_free_invite': isFreeInvite || ticketPrice <= 0,
      'ticket_price': (isFreeInvite || ticketPrice <= 0) ? 0 : ticketPrice,
      'allow_refund': allowRefund,
      'personal_message': personalMessage,
      'status': 'Pending',
    }).select('id').single();

    final tierLabel = codeType.toUpperCase();
    await sendNotification(
      recipientId: recipientId,
      title: "Event Invitation",
      message: "$hostName invited you to '$eventTitle' ($tierLabel).",
      type: "invitation",
      eventId: eventId,
      eventTitle: eventTitle,
      requestId: inserted['id']?.toString(),
      senderDisplayName: hostName,
    );
    return null;
  }

  /// Sends a host update notification to every accepted guest in [eventId].
  Future<int> notifyEventGuests({
    required String eventId,
    required String eventTitle,
    required String message,
  }) async {
    final res = await client.rpc('notify_event_guests', params: {
      'p_event_id': eventId,
      'p_title': eventTitle,
      'p_message': message.trim(),
    });
    return (res is num) ? res.toInt() : int.tryParse(res?.toString() ?? '') ?? 0;
  }

  /// Accepts an invitation via atomic RPC and notifies the host.
  Future<Map<String, dynamic>> acceptEventInvitation(String invitationId) async {
    final res = await client.rpc('accept_event_invitation', params: {
      'p_invitation_id': invitationId,
    });
    final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{'ok': false, 'error': 'Unexpected response.'};
    if (map['ok'] == true) {
      final hostId = (map['host_id'] ?? '').toString();
      final eventId = (map['event_id'] ?? '').toString();
      final eventTitle = (map['event_title'] ?? 'Event').toString();
      final guestName = (map['guest_name'] ?? 'Guest').toString();
      if (hostId.isNotEmpty) {
        await sendNotification(
          recipientId: hostId,
          title: "Invitation Accepted",
          message: "$guestName joined '$eventTitle'.",
          type: "event",
          eventId: eventId,
          eventTitle: eventTitle,
          senderDisplayName: guestName,
        );
      }
    }
    return map;
  }

  /// Declines a direct invitation via atomic RPC and notifies the host.
  Future<bool> declineEventInvitation({
    required String invitationId,
    String? hostId,
    String? eventId,
    required String eventTitle,
  }) async {
    final res = await client.rpc('decline_event_invitation', params: {
      'p_invitation_id': invitationId,
    });
    if (res == true && hostId != null && hostId.isNotEmpty) {
      final guestName = await getDisplayName(currentUserId);
      await sendNotification(
        recipientId: hostId,
        title: "Invitation Declined",
        message: "$guestName declined '$eventTitle'.",
        type: "rejection",
        eventId: eventId,
        eventTitle: eventTitle,
        senderDisplayName: guestName,
      );
    }
    return res == true;
  }

  /// Resolves a guest's access tier ('VIP', 'Private', or 'Regular') from
  /// the event's tier codes, stored `tier_name`, or referral/legacy prefixes.
  static String resolveCodeTier({
    String? codeUsed,
    String? tierName,
    String? vipCode,
    String? regularCode,
    String? privateCode,
  }) {
    final codeUp = (codeUsed ?? '').trim().toUpperCase();
    final vipUp = (vipCode ?? '').trim().toUpperCase();
    final prvUp = (privateCode ?? '').trim().toUpperCase();
    final regUp = (regularCode ?? '').trim().toUpperCase();

    if (codeUp.isNotEmpty) {
      if (vipUp.isNotEmpty && codeUp == vipUp) return 'VIP';
      if (prvUp.isNotEmpty && codeUp == prvUp) return 'Private';
      if (regUp.isNotEmpty && codeUp == regUp) return 'Regular';
    }

    final tierUp = (tierName ?? '').trim().toUpperCase();
    if (tierUp.contains('VIP')) return 'VIP';
    if (tierUp.contains('PRIVATE')) return 'Private';
    if (tierUp.contains('REGULAR')) return 'Regular';

    if (codeUp.startsWith('REF-') || codeUp.contains('PRV')) return 'Private';
    if (codeUp.contains('VIP')) return 'VIP';
    return 'Regular';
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
    if (msg.contains('expired') || msg.contains('otp')) {
      return 'Your verification link or session has expired. Please try again.';
    }
    return 'Authentication failed. Please check your details and try again.';
  }

  static String friendlyDbError(PostgrestException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('paused by the host')) {
      return 'This event is currently paused by the host. No one can join right now.';
    }
    if (msg.contains('restricted to invited guests only')) {
      return 'This access code is restricted to invited guests only.';
    }
    if (msg.contains('only the event owner')) {
      return 'Only the event owner can perform this action.';
    }
    if (e.code == '23505') {
      return 'This record already exists.';
    }
    if (e.code == '42501') {
      return 'You do not have permission to perform this action.';
    }
    if (e.code == '23503') {
      return 'The selected item is no longer available.';
    }
    return 'Unable to complete this request. Please try again.';
  }

  /// Converts any exception into a safe, user-friendly message without exposing
  /// internal database details, URLs, file paths, or stack traces.
  static String safeUserError(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is AuthException) {
      return friendlyError(error);
    }
    if (error is PostgrestException) {
      return friendlyDbError(error);
    }
    if (error is FormatException) {
      return 'Invalid input format. Please check your details.';
    }
    final raw = error.toString().toLowerCase();
    if (raw.contains('socketexception') ||
        raw.contains('clientexception') ||
        raw.contains('failed host lookup') ||
        raw.contains('connection refused') ||
        raw.contains('connection reset') ||
        raw.contains('timed out') ||
        raw.contains('timeoutexception') ||
        raw.contains('network is unreachable')) {
      return 'Network error. Please check your internet connection and try again.';
    }
    return fallback;
  }
}
