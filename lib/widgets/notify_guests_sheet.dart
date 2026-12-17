import 'dart:ui';
import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import 'top_banner.dart';

/// Sleek modal sheet allowing an event creator to send an instant real
/// notification to all accepted guests in their event.
class NotifyGuestsSheet extends StatefulWidget {
  final String eventId;
  final String eventTitle;

  const NotifyGuestsSheet({
    super.key,
    required this.eventId,
    required this.eventTitle,
  });

  static Future<void> show(
    BuildContext context, {
    required String eventId,
    required String eventTitle,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NotifyGuestsSheet(
        eventId: eventId,
        eventTitle: eventTitle,
      ),
    );
  }

  @override
  State<NotifyGuestsSheet> createState() => _NotifyGuestsSheetState();
}

class _NotifyGuestsSheetState extends State<NotifyGuestsSheet> {
  final TextEditingController _messageController = TextEditingController();
  bool _sending = false;

  static const List<String> _presets = [
    'Event is starting soon. Get ready!',
    'Doors are now open.',
    'Please arrive on time.',
    'Check event details for a quick update.',
  ];

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final msg = _messageController.text.trim();
    if (msg.isEmpty) {
      TopBanner.show(
        context,
        title: "Message Required",
        message: "Write a short update or pick a quick message.",
        icon: Icons.edit_note_rounded,
        color: Colors.amber,
      );
      return;
    }

    setState(() => _sending = true);
    try {
      final count = await SupabaseService.instance.notifyEventGuests(
        eventId: widget.eventId,
        eventTitle: widget.eventTitle,
        message: msg,
      );
      if (!mounted) return;
      Navigator.pop(context);
      TopBanner.show(
        context,
        title: count > 0 ? "Guests Notified" : "No Guests Yet",
        message: count > 0
            ? "Sent to $count ${count == 1 ? 'guest' : 'guests'}."
            : "No accepted guests in '${widget.eventTitle}' yet.",
        icon: count > 0 ? Icons.notifications_active_rounded : Icons.info_outline_rounded,
        color: count > 0 ? const Color(0xFF10B981) : Colors.amber,
      );
    } catch (e) {
      if (mounted) {
        TopBanner.show(
          context,
          title: "Error",
          message: SupabaseService.safeUserError(
            e,
            fallback: "Could not send notification. Please try again.",
          ),
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF00C9FF);

    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
          decoration: BoxDecoration(
            color: const Color(0xFF16161D).withOpacity(0.97),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 46,
                  height: 5,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.28),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: accent.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.campaign_rounded, color: accent, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Notify Guests",
                          style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          widget.eventTitle,
                          style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                "Quick updates",
                style: TextStyle(
                  color: Colors.white.withOpacity(0.65),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  return GestureDetector(
                    onTap: () => setState(() => _messageController.text = preset),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white.withOpacity(0.12)),
                      ),
                      child: Text(
                        preset,
                        style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _messageController,
                maxLines: 3,
                maxLength: 140,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: "Write a short message for all guests...",
                  hintStyle: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 13.5),
                  counterStyle: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 11),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                  label: Text(
                    _sending ? "Sending..." : "Send Notification",
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
