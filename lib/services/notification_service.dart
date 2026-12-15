import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../widgets/top_banner.dart';
import 'supabase_service.dart';

class _AlertPayload {
  final String key;
  final int notifId;
  final String title;
  final String message;
  final IconData icon;
  final Color color;
  final DateTime? createdAt;

  const _AlertPayload({
    required this.key,
    required this.notifId,
    required this.title,
    required this.message,
    required this.icon,
    required this.color,
    this.createdAt,
  });
}

/// Handles real-time & offline catch-up alerts (OS notifications, in-app banners,
/// unread badge counter) and automatic 12-hour pre-event reminders.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _localPlugin =
      FlutterLocalNotificationsPlugin();
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Unread alerts + pending invitations + pending host requests count.
  final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  /// Triggered when the user taps an OS notification to open the Alerts tab.
  VoidCallback? onOpenNotificationsTab;

  bool _initialized = false;
  bool _pluginReady = false;
  String? _activeUid;
  bool _hasDeliveredCacheFile = false;
  bool _syncInFlight = false;

  Timer? _syncTimer;
  StreamSubscription<List<Map<String, dynamic>>>? _notifSub;
  StreamSubscription<List<Map<String, dynamic>>>? _invSub;
  StreamSubscription<List<Map<String, dynamic>>>? _eventsSub;
  StreamSubscription<List<Map<String, dynamic>>>? _reqSub;

  /// Persisted keys of alerts already delivered to this device (`notif_<id>`, etc.).
  final LinkedHashSet<String> _deliveredKeys = LinkedHashSet<String>();
  final Set<int> _scheduledReminderIds = {};

  int _unreadNotifCount = 0;
  int _pendingInvCount = 0;
  int _pendingHostReqCount = 0;
  Set<String> _myEventIds = {};
  Set<String> _myEventTitles = {};
  List<Map<String, dynamic>> _latestPendingReqs = [];

  static const String _channelId = 'marti_alerts_v1';
  static const String _channelName = 'Marti Event Alerts';
  static const String _channelDesc =
      'Event reminders, invitations, approvals, and host updates';

  bool get _supportsLocalNotifications =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Initializes timezone database and native notification plugin.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      tzdata.initializeTimeZones();
      _configureLocalTimeZone();
    } catch (_) {}

    if (!_supportsLocalNotifications) return;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      );

      await _localPlugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (_) {
          onOpenNotificationsTab?.call();
        },
      );
      _pluginReady = true;

      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidImpl = _localPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDesc,
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidImpl?.requestNotificationsPermission();
      }
    } catch (_) {
      _pluginReady = false;
    }
  }

  /// Requests OS notification permission once a live UI Activity is mounted
  /// (required on Android 13+ so background/minimized banners are allowed).
  Future<void> ensureNotificationPermission() async {
    if (!_pluginReady) await init();
    if (!_pluginReady || !_supportsLocalNotifications) return;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidImpl = _localPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();
      }
    } catch (_) {}
  }

  void _configureLocalTimeZone() {
    final targetOffset = DateTime.now().timeZoneOffset;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == targetOffset) {
        tz.setLocalLocation(loc);
        return;
      }
    }
  }

  NotificationDetails _buildNotificationDetails(String body) {
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.max,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(body),
      color: const Color(0xFF00C9FF),
      enableVibration: true,
      playSound: true,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      presentBanner: true,
      presentList: true,
    );
    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );
  }

  /// Displays an immediate real OS notification banner with sound.
  Future<void> showSystemNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_pluginReady) await init();
    if (!_pluginReady) return;
    try {
      await _localPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _buildNotificationDetails(body),
        payload: payload,
      );
    } catch (_) {}
  }

  /// Parses stored event `date` (e.g. 'Dec 17, 2026') and `time` (e.g. '15:02' or '3:02 PM')
  /// into a local [DateTime].
  static DateTime? parseEventDateTime(String rawDate, String rawTime) {
    final dateStr = rawDate.replaceAll(RegExp(r'[\u00A0\u202F]'), ' ').trim();
    if (dateStr.isEmpty) return null;

    DateTime? datePart;
    for (final fmt in ['MMM dd, yyyy', 'MMM d, yyyy', 'yyyy-MM-dd', 'dd/MM/yyyy', 'd/M/yyyy']) {
      try {
        datePart = DateFormat(fmt, 'en_US').parseLoose(dateStr);
        break;
      } catch (_) {}
    }
    datePart ??= DateTime.tryParse(dateStr);
    if (datePart == null) return null;

    int hour = 9;
    int minute = 0;
    final timeStr = rawTime.replaceAll(RegExp(r'[\u00A0\u202F]'), ' ').trim();
    if (timeStr.isNotEmpty) {
      final m = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$', caseSensitive: false)
          .firstMatch(timeStr);
      if (m != null) {
        hour = int.tryParse(m.group(1)!) ?? 9;
        minute = int.tryParse(m.group(2)!) ?? 0;
        final ampm = m.group(3)?.toUpperCase();
        if (ampm == 'PM' && hour < 12) {
          hour += 12;
        } else if (ampm == 'AM' && hour == 12) {
          hour = 0;
        }
      }
    }

    return DateTime(datePart.year, datePart.month, datePart.day, hour, minute);
  }

  static String _formatRemaining(Duration remaining) {
    if (remaining >= const Duration(hours: 11, minutes: 30)) {
      return '12 hours';
    }
    final hours = remaining.inHours;
    final mins = remaining.inMinutes % 60;
    if (hours > 0 && mins > 0) return '${hours}h ${mins}m';
    if (hours > 0) return '$hours ${hours == 1 ? 'hour' : 'hours'}';
    final totalMins = remaining.inMinutes.clamp(1, 59);
    return '$totalMins ${totalMins == 1 ? 'minute' : 'minutes'}';
  }

  int _reminderNotificationId(String eventId) =>
      (eventId.hashCode & 0x3FFFFFFF) + 10000;

  // ── Persistent Delivered Cache (enables offline -> online catch-up) ──

  Future<File?> _deliveredCacheFile(String uid) async {
    if (kIsWeb || uid.isEmpty) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}${Platform.pathSeparator}marti_delivered_$uid.json');
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadDeliveredKeys(String uid) async {
    _deliveredKeys.clear();
    _hasDeliveredCacheFile = false;
    final file = await _deliveredCacheFile(uid);
    if (file == null) return;
    try {
      if (await file.exists()) {
        _hasDeliveredCacheFile = true;
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            final key = item.toString();
            if (key.isNotEmpty) _deliveredKeys.add(key);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _saveDeliveredKeys(String uid) async {
    while (_deliveredKeys.length > 500) {
      _deliveredKeys.remove(_deliveredKeys.first);
    }
    final file = await _deliveredCacheFile(uid);
    if (file == null) return;
    try {
      await file.writeAsString(jsonEncode(_deliveredKeys.toList()), flush: true);
      _hasDeliveredCacheFile = true;
    } catch (_) {}
  }

  /// Starts real-time + offline catch-up alert monitoring and 12h reminder sync.
  Future<void> startRealtimeMonitoring(String uid) async {
    if (uid.isEmpty) return;
    if (_activeUid == uid) return;

    await stopRealtimeMonitoring();
    await init();

    _activeUid = uid;
    await _loadDeliveredKeys(uid);

    final client = Supabase.instance.client;

    // 1. User notifications stream
    _notifSub = client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', uid)
        .listen((rows) {
      final unread = rows.where((r) => r['read'] != true).toList();
      _unreadNotifCount = unread.length;
      _publishUnreadCount();
      _deliverAlerts(_notificationsToPayloads(unread));
    }, onError: (_) {});

    // 2. Direct invitations stream
    _invSub = client
        .from('invitations')
        .stream(primaryKey: ['id'])
        .eq('recipient_id', uid)
        .listen((rows) {
      final pending =
          rows.where((r) => (r['status'] ?? 'Pending') == 'Pending').toList();
      _pendingInvCount = pending.length;
      _publishUnreadCount();
      _deliverAlerts(_invitationsToPayloads(pending));
    }, onError: (_) {});

    // 3. Host's events + incoming join requests stream
    _eventsSub = client
        .from('events')
        .stream(primaryKey: ['id'])
        .eq('creator_id', uid)
        .listen((events) {
      _myEventIds = events.map((e) => (e['id'] ?? '').toString()).toSet();
      _myEventTitles =
          events.map((e) => (e['title'] ?? '').toString().toLowerCase()).toSet();
      _evaluateHostRequests();
    }, onError: (_) {});

    _reqSub = client
        .from('requests')
        .stream(primaryKey: ['id'])
        .eq('status', 'Pending')
        .listen((rows) {
      _latestPendingReqs = rows;
      _evaluateHostRequests();
    }, onError: (_) {});

    // 4. Immediately catch up any alerts missed while offline & schedule 12h reminders.
    await syncMissedAlertsAndReminders(uid);

    // 5. Periodically re-check over REST so offline->online transitions while open
    //    always catch missed notifications & trigger 12h reminders promptly.
    _syncTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) => syncMissedAlertsAndReminders(uid),
    );
  }

  /// Fetches unread alerts, pending invites, and pending host requests over REST
  /// so any notification received while offline or disconnected fires immediately
  /// upon coming back online, then syncs 12h event reminders.
  Future<void> syncMissedAlertsAndReminders([String? uidOverride]) async {
    final uid = uidOverride ?? _activeUid ?? SupabaseService.instance.currentUserId;
    if (uid == null || uid.isEmpty || _syncInFlight) return;
    _syncInFlight = true;

    try {
      await syncEventRemindersAndSchedule(uid);

      final client = Supabase.instance.client;
      final List<_AlertPayload> pendingDeliveries = [];

      // Unread notifications
      final unreadNotifs = await client
          .from('notifications')
          .select()
          .eq('recipient_id', uid)
          .eq('read', false)
          .order('created_at', ascending: false);
      _unreadNotifCount = unreadNotifs.length;
      pendingDeliveries.addAll(_notificationsToPayloads(unreadNotifs));

      // Pending direct invitations
      final pendingInvs = await client
          .from('invitations')
          .select()
          .eq('recipient_id', uid)
          .eq('status', 'Pending')
          .order('created_at', ascending: false);
      _pendingInvCount = pendingInvs.length;
      pendingDeliveries.addAll(_invitationsToPayloads(pendingInvs));

      // Pending join requests for user's own events
      final hostedEvents = await client
          .from('events')
          .select('id, title')
          .eq('creator_id', uid);
      _myEventIds = hostedEvents.map((e) => (e['id'] ?? '').toString()).toSet();
      _myEventTitles = hostedEvents
          .map((e) => (e['title'] ?? '').toString().toLowerCase())
          .toSet();

      if (_myEventIds.isNotEmpty) {
        final pendingReqs = await client
            .from('requests')
            .select()
            .eq('status', 'Pending')
            .order('created_at', ascending: false);
        _latestPendingReqs = List<Map<String, dynamic>>.from(pendingReqs);
        final myReqs = _filterMyPending(_latestPendingReqs);
        _pendingHostReqCount = myReqs.length;
        pendingDeliveries.addAll(_requestsToPayloads(myReqs));
      } else {
        _pendingHostReqCount = 0;
      }

      _publishUnreadCount();
      await _deliverAlerts(pendingDeliveries);
    } catch (_) {
    } finally {
      _syncInFlight = false;
    }
  }

  List<_AlertPayload> _notificationsToPayloads(List<Map<String, dynamic>> rows) {
    final List<_AlertPayload> out = [];
    for (final r in rows) {
      final id = (r['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final nType = (r['type'] ?? 'system').toString();
      // Invitations arrive with richer context via invitations query/stream.
      if (nType == 'invitation') continue;

      out.add(_AlertPayload(
        key: 'notif_$id',
        notifId: id.hashCode & 0x7FFFFFFF,
        title: (r['title'] ?? 'Notification').toString(),
        message: (r['message'] ?? '').toString(),
        icon: _iconForType(nType),
        color: _colorForType(nType),
        createdAt: SupabaseService.parseTimestamp(r['created_at']),
      ));
    }
    return out;
  }

  List<_AlertPayload> _invitationsToPayloads(List<Map<String, dynamic>> rows) {
    final List<_AlertPayload> out = [];
    for (final r in rows) {
      final id = (r['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final hostName = (r['host_name'] ?? 'Someone').toString();
      final eventTitle = (r['event_title'] ?? 'an event').toString();
      final tier = (r['code_type'] ?? 'regular').toString().toUpperCase();

      out.add(_AlertPayload(
        key: 'inv_$id',
        notifId: ('inv_$id').hashCode & 0x7FFFFFFF,
        title: 'Event Invitation',
        message: "$hostName invited you to '$eventTitle' ($tier).",
        icon: Icons.mail_outline_rounded,
        color: const Color(0xFF00C9FF),
        createdAt: SupabaseService.parseTimestamp(r['created_at']),
      ));
    }
    return out;
  }

  List<_AlertPayload> _requestsToPayloads(List<Map<String, dynamic>> rows) {
    final List<_AlertPayload> out = [];
    for (final r in rows) {
      final id = (r['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final name = (r['applicant_display_name'] ?? 'Guest').toString().trim();
      final evtTitle = (r['event_title'] ?? 'your event').toString();

      out.add(_AlertPayload(
        key: 'req_$id',
        notifId: ('req_$id').hashCode & 0x7FFFFFFF,
        title: 'Join Request',
        message: "${name.isNotEmpty ? name : 'Someone'} requested to join '$evtTitle'.",
        icon: Icons.person_add_rounded,
        color: const Color(0xFFFDBB2D),
        createdAt: SupabaseService.parseTimestamp(r['created_at']),
      ));
    }
    return out;
  }

  List<Map<String, dynamic>> _filterMyPending(List<Map<String, dynamic>> rows) {
    return rows.where((r) {
      final evtId = (r['event_id'] ?? '').toString();
      final evtTitle = (r['event_title'] ?? '').toString().toLowerCase();
      return _myEventIds.contains(evtId) ||
          (evtTitle.isNotEmpty && _myEventTitles.contains(evtTitle));
    }).toList();
  }

  void _evaluateHostRequests() {
    final mine = _filterMyPending(_latestPendingReqs);
    _pendingHostReqCount = mine.length;
    _publishUnreadCount();
    _deliverAlerts(_requestsToPayloads(mine));
  }

  void _publishUnreadCount() {
    unreadCountNotifier.value =
        _unreadNotifCount + _pendingInvCount + _pendingHostReqCount;
  }

  Future<void> _deliverAlerts(List<_AlertPayload> payloads) async {
    final uid = _activeUid;
    if (uid == null || uid.isEmpty || payloads.isEmpty) return;

    final now = DateTime.now();
    final List<_AlertPayload> freshAlerts = [];
    bool cacheChanged = false;

    for (final item in payloads) {
      if (_deliveredKeys.contains(item.key)) continue;

      _deliveredKeys.add(item.key);
      cacheChanged = true;

      // On the very first install before any local cache existed, avoid
      // flooding weeks-old unread items, while STILL delivering any recent ones (<24h).
      if (!_hasDeliveredCacheFile && item.createdAt != null) {
        final age = now.difference(item.createdAt!);
        if (age > const Duration(hours: 24)) continue;
      }

      freshAlerts.add(item);
    }

    if (cacheChanged) {
      await _saveDeliveredKeys(uid);
    }

    if (freshAlerts.isEmpty) return;

    // Show OS notification(s) for up to 5 latest missed alerts
    for (final alert in freshAlerts.take(5)) {
      await showSystemNotification(
        id: alert.notifId,
        title: alert.title,
        body: alert.message,
      );
    }

    // Show one crisp in-app head-up banner via Navigator's Overlay
    final overlay = navigatorKey.currentState?.overlay;
    if (overlay != null && overlay.mounted) {
      final primary = freshAlerts.first;
      final String bannerTitle = freshAlerts.length > 1
          ? '${freshAlerts.length} New Notifications'
          : primary.title;
      final String bannerMessage = freshAlerts.length > 1
          ? '${primary.title}: ${primary.message}'
          : primary.message;

      TopBanner.showOnOverlay(
        overlay,
        title: bannerTitle,
        message: bannerMessage,
        icon: primary.icon,
        color: primary.color,
      );
    }
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'reminder_12h':
        return Icons.alarm_on_rounded;
      case 'host_update':
        return Icons.campaign_rounded;
      case 'approval':
        return Icons.check_circle_rounded;
      case 'rejection':
      case 'removal':
        return Icons.cancel_rounded;
      case 'event':
        return Icons.event_rounded;
      default:
        return Icons.notifications_active_rounded;
    }
  }

  Color _colorForType(String type) {
    switch (type) {
      case 'reminder_12h':
        return const Color(0xFFF59E0B);
      case 'host_update':
        return const Color(0xFF00C9FF);
      case 'approval':
        return const Color(0xFF10B981);
      case 'rejection':
      case 'removal':
        return const Color(0xFFFC466B);
      case 'event':
        return const Color(0xFF00C9FF);
      default:
        return const Color(0xFF6366F1);
    }
  }

  /// Checks all events the user hosts or attends:
  /// - Dispatches persistent 12h reminder notifications via Supabase if `0 < remaining <= 12h`.
  /// - Schedules an OS local notification at `eventStart - 12h` if `remaining > 12h`.
  Future<void> syncEventRemindersAndSchedule([String? uidOverride]) async {
    final uid = uidOverride ?? SupabaseService.instance.currentUserId;
    if (uid == null || uid.isEmpty) return;

    try {
      final client = Supabase.instance.client;
      final Map<String, Map<String, dynamic>> eventsById = {};

      final hostedRows = await client.from('events').select().eq('creator_id', uid);
      for (final row in hostedRows) {
        eventsById[(row['id'] ?? '').toString()] = row;
      }

      final attendingRows = await client
          .from('events')
          .select()
          .contains('attendee_ids', [uid]);
      for (final row in attendingRows) {
        eventsById[(row['id'] ?? '').toString()] = row;
      }

      if (_pluginReady) {
        for (final prevId in _scheduledReminderIds) {
          try {
            await _localPlugin.cancel(id: prevId);
          } catch (_) {}
        }
      }
      _scheduledReminderIds.clear();

      final now = DateTime.now();

      for (final evt in eventsById.values) {
        final evtId = (evt['id'] ?? '').toString();
        if (evtId.isEmpty) continue;

        final status = (evt['status'] ?? 'Active').toString().toLowerCase();
        if (status == 'paused') continue;

        final startDt = parseEventDateTime(
          (evt['date'] ?? '').toString(),
          (evt['time'] ?? '').toString(),
        );
        if (startDt == null) continue;

        final remaining = startDt.difference(now);
        if (remaining <= Duration.zero) continue;

        final title = (evt['title'] ?? 'Event').toString().trim();
        final timeStr = (evt['time'] ?? '').toString().trim();

        if (remaining <= const Duration(hours: 12)) {
          final leftLabel = _formatRemaining(remaining);
          final notifTitle = "'$title' starts soon";
          final notifBody =
              "Only $leftLabel left${timeStr.isNotEmpty ? ' • $timeStr' : ''}.";

          try {
            await client.rpc('dispatch_event_12h_reminder', params: {
              'p_event_id': evtId,
              'p_event_title': title,
              'p_title': notifTitle,
              'p_message': notifBody,
            });
          } catch (_) {}
        } else if (_pluginReady) {
          final triggerAt = startDt.subtract(const Duration(hours: 12));
          if (triggerAt.isAfter(now)) {
            final alarmId = _reminderNotificationId(evtId);
            final notifTitle = "'$title' starts in 12h";
            final notifBody =
                "12 hours remaining${timeStr.isNotEmpty ? ' • $timeStr' : ''}.";
            final tzScheduled = tz.TZDateTime.from(triggerAt, tz.local);
            final details = _buildNotificationDetails(notifBody);

            try {
              await _localPlugin.zonedSchedule(
                id: alarmId,
                title: notifTitle,
                body: notifBody,
                scheduledDate: tzScheduled,
                notificationDetails: details,
                androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
                payload: evtId,
              );
              _scheduledReminderIds.add(alarmId);
            } catch (_) {
              try {
                await _localPlugin.zonedSchedule(
                  id: alarmId,
                  title: notifTitle,
                  body: notifBody,
                  scheduledDate: tzScheduled,
                  notificationDetails: details,
                  androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
                  payload: evtId,
                );
                _scheduledReminderIds.add(alarmId);
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}
  }

  /// Marks a single notification row as read.
  Future<void> markAsRead(String notificationId) async {
    if (notificationId.isEmpty) return;
    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'read': true})
          .eq('id', notificationId);
    } catch (_) {}
  }

  /// Marks all notifications for [uid] as read.
  Future<void> markAllAsRead(String uid) async {
    if (uid.isEmpty) return;
    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'read': true})
          .eq('recipient_id', uid)
          .eq('read', false);
    } catch (_) {}
  }

  /// Stops listeners & background polling when signing out or disposing.
  Future<void> stopRealtimeMonitoring() async {
    _activeUid = null;
    _syncTimer?.cancel();
    _syncTimer = null;
    await _notifSub?.cancel();
    await _invSub?.cancel();
    await _eventsSub?.cancel();
    await _reqSub?.cancel();
    _notifSub = null;
    _invSub = null;
    _eventsSub = null;
    _reqSub = null;
    unreadCountNotifier.value = 0;
  }
}
