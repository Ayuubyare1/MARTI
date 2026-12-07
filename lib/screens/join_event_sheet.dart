import 'dart:ui';
import 'dart:math';
import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../widgets/top_banner.dart';

class JoinEventSheet extends StatefulWidget {
  const JoinEventSheet({super.key});

  @override
  State<JoinEventSheet> createState() => _JoinEventSheetState();
}

class _JoinEventSheetState extends State<JoinEventSheet> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;

  void _submitCode() async {
    final String inputCode = _codeController.text.trim().toUpperCase();
    if (inputCode.isEmpty) {
      TopBanner.show(
        context,
        title: "Code Required",
        message: "Please enter the invitation code.",
        icon: Icons.warning_amber_rounded,
        color: Colors.amber,
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final user = SupabaseService.instance.currentUser;
      final client = SupabaseService.instance.client;
      Map<String, dynamic>? matchedData;

      // 1. Lookup event by access code, UUID, or personal referral sub-code via secure RPC
      //    (works for both Public and Private events regardless of RLS)
      try {
        final rpcRes = await client.rpc('lookup_event_by_code', params: {
          'p_code': inputCode,
        });

        if (rpcRes is Map) {
          final map = Map<String, dynamic>.from(rpcRes);
          final refReq = map['referral_request'];
          final evt = map['event'];

          if (refReq is Map) {
            final referrerData = Map<String, dynamic>.from(refReq);
            final bool reinviteStopped = referrerData['reinvite_stopped'] == true;
            final int reinvited = (referrerData['reinvited'] as num?)?.toInt() ?? 0;
            final int limit = (referrerData['reinvite_limit'] as num?)?.toInt() ?? 2;

            if (reinviteStopped) {
              if (mounted) {
                setState(() { _isLoading = false; });
                TopBanner.show(
                  context,
                  title: "Referral Stopped",
                  message: "Re-invitation for this code has been stopped.",
                  icon: Icons.block,
                  color: Colors.redAccent,
                );
              }
              return;
            }

            if (reinvited >= limit) {
              if (mounted) {
                setState(() { _isLoading = false; });
                TopBanner.show(
                  context,
                  title: "Limit Exceeded",
                  message: "This code has reached its limit of $limit people.",
                  icon: Icons.block,
                  color: Colors.redAccent,
                );
              }
              return;
            }

            if (evt is Map) {
              matchedData = Map<String, dynamic>.from(evt);
              try {
                await client.rpc('increment_reinvited', params: {
                  'p_request_id': referrerData['id'],
                });
              } catch (_) {}
            }
          } else if (evt is Map) {
            matchedData = Map<String, dynamic>.from(evt);
          }
        }
      } catch (_) {}

      // If no event matches the code, stop and show error
      if (matchedData == null) {
        if (mounted) {
          setState(() { _isLoading = false; });
          TopBanner.show(
            context,
            title: "Invalid Code",
            message: "This code is invalid or not attached to any event.",
            icon: Icons.error_outline_rounded,
            color: const Color(0xFFFC466B),
          );
        }
        return;
      }

      // Block joining your own event
      final String eventCreatorId = (matchedData['creator_id'] ?? '').toString();
      if (eventCreatorId.isNotEmpty && eventCreatorId == (user?.id ?? '')) {
        if (mounted) {
          setState(() { _isLoading = false; });
          TopBanner.show(
            context,
            title: "Own Event",
            message: "This is your event — you cannot request to be a guest!",
            icon: Icons.info_outline_rounded,
            color: const Color(0xFFFDBB2D),
          );
        }
        return;
      }

      // Check if user is already joined or sent a request
      final String docId = (matchedData['id'] ?? '').toString();
      final attendeeList = matchedData['attendee_ids'];
      final bool isAlreadyAttendee = user != null && attendeeList is List && attendeeList.contains(user.id);

      bool hasPendingRequest = false;
      bool hasAcceptedRequest = false;

      if (user != null) {
        try {
          final existingReqs = await client
              .from('requests')
              .select('status')
              .eq('event_id', docId)
              .eq('applicant_id', user.id);

          for (var reqDoc in existingReqs) {
            final reqStatus = reqDoc['status'];
            if (reqStatus == 'Pending') hasPendingRequest = true;
            if (reqStatus == 'Accepted') hasAcceptedRequest = true;
          }
        } catch (_) {}
      }

      if (isAlreadyAttendee || hasAcceptedRequest) {
        if (mounted) {
          setState(() { _isLoading = false; });
          TopBanner.show(
            context,
            title: "Already Joined",
            message: "You have already joined this event! You are on the guest list.",
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF92FE9D),
          );
        }
        return;
      }

      if (hasPendingRequest) {
        if (mounted) {
          setState(() { _isLoading = false; });
          TopBanner.show(
            context,
            title: "Previous Request",
            message: "You have already sent a request! Please wait for the host to accept.",
            icon: Icons.pending_actions_rounded,
            color: const Color(0xFFFDBB2D),
          );
        }
        return;
      }

      // 2. Determine event details & host display name
      final String eventTitle = matchedData['title'] ?? 'Event';
      final String category = matchedData['type'] ?? 'Event';
      
      final String rawCreatorName = (matchedData['creator_name'] ?? '').toString().trim();
      String hostName = rawCreatorName.isNotEmpty ? rawCreatorName : 'Event Host';

      final String date = matchedData['date'] ?? '';
      final String time = matchedData['time'] ?? '';
      final String location = matchedData['location'] ?? 'Venue';
      final bool requiresApproval = matchedData['requires_approval'] == true;
      final bool allowRefund = matchedData['allow_refund'] == true;

      // ── Determine pricing & ticket tier ───────────────────────
      final bool isPaidFlag = matchedData['is_paid'] == true;
      final String pricingType = (matchedData['pricing_type'] ?? 'single').toString();
      final String generalPriceStr = (matchedData['general_price'] ?? matchedData['price'] ?? '').toString();
      final String vipPriceStr = (matchedData['vip_price'] ?? generalPriceStr).toString();
      final String regularPriceStr = (matchedData['regular_price'] ?? generalPriceStr).toString();
      final String privatePriceStr = (matchedData['private_price'] ?? generalPriceStr).toString();

      String tierName = 'Regular Ticket';
      String rawPriceStr = regularPriceStr;

      final String vipCode = (matchedData['vip_code'] ?? '').toString().toUpperCase();
      final String regCode = (matchedData['regular_code'] ?? '').toString().toUpperCase();
      final String prvCode = (matchedData['private_code'] ?? '').toString().toUpperCase();

      final bool isVip = inputCode == vipCode && vipCode.isNotEmpty;
      final bool isPrv = (inputCode == prvCode && prvCode.isNotEmpty) || inputCode.startsWith('REF-');
      final bool isReg = !isVip && !isPrv;

      // ── 1. Check if the matched code tier is active ─────────
      final bool vipEnabled = matchedData['vip_enabled'] ?? true;
      final bool regularEnabled = matchedData['regular_enabled'] ?? true;
      final bool privateEnabled = matchedData['private_enabled'] ?? true;

      if (isVip && !vipEnabled) {
        setState(() { _isLoading = false; });
        TopBanner.show(
          context,
          title: "Code Inactive",
          message: "The VIP access code has been turned off by the event host.",
          icon: Icons.vpn_key_off_rounded,
          color: Colors.amber,
        );
        return;
      }

      if (isReg && !regularEnabled) {
        setState(() { _isLoading = false; });
        TopBanner.show(
          context,
          title: "Code Inactive",
          message: "The Regular access code has been turned off by the event host.",
          icon: Icons.vpn_key_off_rounded,
          color: Colors.amber,
        );
        return;
      }

      if (isPrv && !privateEnabled) {
        setState(() { _isLoading = false; });
        TopBanner.show(
          context,
          title: "Code Inactive",
          message: "The Private access code has been turned off by the event host.",
          icon: Icons.vpn_key_off_rounded,
          color: Colors.amber,
        );
        return;
      }

      // ── 2. Check Guest Capacity Limit ───────────────────────
      final bool hasGuestLimit = matchedData['has_guest_limit'] == true;
      final String guestLimitType = (matchedData['guest_limit_type'] ?? 'overall').toString();

      if (hasGuestLimit) {
        final int currentTotalGuests = (matchedData['guests'] as num?)?.toInt() ?? 0;

        if (guestLimitType == 'overall') {
          final int maxGuests = (matchedData['max_guests'] as num?)?.toInt() ?? 0;
          if (maxGuests > 0 && currentTotalGuests >= maxGuests) {
            setState(() { _isLoading = false; });
            TopBanner.show(
              context,
              title: "Guest Limit Reached",
              message: "Sorry, this event has reached its maximum guest capacity of $maxGuests guests.",
              icon: Icons.people_outline_rounded,
              color: Colors.redAccent,
            );
            return;
          }
        } else if (guestLimitType == 'per_code') {
          if (isVip) {
            final int vipLimit = (matchedData['vip_limit'] as num?)?.toInt() ?? 0;
            final int currentVip = (matchedData['vip_guests_count'] as num?)?.toInt() ?? 0;
            if (vipLimit > 0 && currentVip >= vipLimit) {
              setState(() { _isLoading = false; });
              TopBanner.show(
                context,
                title: "VIP Limit Reached",
                message: "Sorry, all $vipLimit VIP spots for this event have been filled.",
                icon: Icons.star_rounded,
                color: Colors.redAccent,
              );
              return;
            }
          } else if (isReg) {
            final int regularLimit = (matchedData['regular_limit'] as num?)?.toInt() ?? 0;
            final int currentReg = (matchedData['regular_guests_count'] as num?)?.toInt() ?? 0;
            if (regularLimit > 0 && currentReg >= regularLimit) {
              setState(() { _isLoading = false; });
              TopBanner.show(
                context,
                title: "Regular Limit Reached",
                message: "Sorry, all $regularLimit Regular spots for this event have been filled.",
                icon: Icons.confirmation_num_rounded,
                color: Colors.redAccent,
              );
              return;
            }
          } else if (isPrv) {
            final int privateLimit = (matchedData['private_limit'] as num?)?.toInt() ?? 0;
            final int currentPrv = (matchedData['private_guests_count'] as num?)?.toInt() ?? 0;
            if (privateLimit > 0 && currentPrv >= privateLimit) {
              setState(() { _isLoading = false; });
              TopBanner.show(
                context,
                title: "Private Limit Reached",
                message: "Sorry, all $privateLimit Private spots for this event have been filled.",
                icon: Icons.lock_rounded,
                color: Colors.redAccent,
              );
              return;
            }
          }
        }
      }

      if (isVip) {
        tierName = 'VIP Ticket';
        rawPriceStr = pricingType == 'custom' ? vipPriceStr : generalPriceStr;
      } else if (isPrv) {
        tierName = 'Private Ticket';
        rawPriceStr = pricingType == 'custom' ? privatePriceStr : generalPriceStr;
      } else {
        tierName = 'Regular Ticket';
        rawPriceStr = pricingType == 'custom' ? regularPriceStr : generalPriceStr;
      }

      final double ticketPrice = double.tryParse(rawPriceStr.replaceAll(RegExp(r'[^0-9.]'), '').trim()) ?? 0.0;
      final bool isPaidEvent = isPaidFlag || ticketPrice > 0.0;

      // ── MARTIWOLLET Payment Flow (Strict: Must pay to join!) ───────
      if (isPaidEvent && ticketPrice > 0.0) {
        setState(() { _isLoading = false; });

        // Get user MARTIWOLLET balance (default $200.0)
        final double userBalance = await SupabaseService.instance.getMartiWalletBalance(user?.id);

        if (userBalance < ticketPrice) {
          if (mounted) {
            TopBanner.show(
              context,
              title: "Insufficient MARTIWOLLET Balance",
              message: "Your MARTIWOLLET balance is \$${userBalance.toStringAsFixed(2)}. This ticket requires \$${ticketPrice.toStringAsFixed(2)}.",
              icon: Icons.account_balance_wallet_outlined,
              color: Colors.redAccent,
            );
          }
          return;
        }

        // Step 1: MARTIWOLLET PIN Dialog ("Enter your MARTIWOLLET PIN")
        final String? enteredPin = await _showMartiWalletPinDialog(
          context: context,
          eventTitle: eventTitle,
          tierName: tierName,
          price: ticketPrice,
          balance: userBalance,
          allowRefund: allowRefund,
        );

        if (enteredPin == null || enteredPin.isEmpty) {
          if (mounted) {
            TopBanner.show(
              context,
              title: "Payment Cancelled",
              message: "You were not added to the event because ticket payment was cancelled.",
              icon: Icons.block_rounded,
              color: Colors.amber,
            );
          }
          return;
        }

        // Step 2: Confirmation Dialog
        final bool confirmed = await _showPaymentConfirmationDialog(
          context: context,
          price: ticketPrice,
          eventTitle: eventTitle,
          allowRefund: allowRefund,
        );

        if (!confirmed) {
          if (mounted) {
            TopBanner.show(
              context,
              title: "Payment Declined",
              message: "Unpaid guests are not permitted to join this event.",
              icon: Icons.cancel_outlined,
              color: Colors.redAccent,
            );
          }
          return;
        }

        // Step 3: Deduct money from MARTIWOLLET
        setState(() { _isLoading = true; });
        final bool deducted = await SupabaseService.instance.deductMartiWalletBalance(ticketPrice, user?.id);
        if (!deducted) {
          if (mounted) {
            setState(() { _isLoading = false; });
            TopBanner.show(
              context,
              title: "Payment Error",
              message: "Failed to deduct funds from your MARTIWOLLET balance.",
              icon: Icons.error_outline_rounded,
              color: Colors.redAccent,
            );
          }
          return;
        }
      }

      // Fetch current applicant display name
      final String applicantDisplayName = await SupabaseService.instance.getDisplayName(user?.id);

      // 3. Always write request/join record to Supabase Real DB
      try {
        final bool allowReferral = matchedData['allow_referral'] == true;
        final String privateCode = (matchedData['private_code'] ?? '').toString().toUpperCase();
        final bool usedPrivateCode = (inputCode == privateCode && privateCode.isNotEmpty);

        final int referralLimit = (matchedData['referral_limit'] as num?)?.toInt() ?? 2;
        final String uidStr = user?.id ?? 'GUEST';
        final String uidPrefix = uidStr.substring(0, uidStr.length >= 4 ? 4 : uidStr.length).toUpperCase();

        final String newPersonalReferralCode = (allowReferral && usedPrivateCode)
            ? 'REF-$uidPrefix-${(1000 + Random().nextInt(9000))}'
            : '';

        final insertedReq = await client.from('requests').insert({
          'event_id': docId,
          'event_title': eventTitle,
          if (user != null) 'applicant_id': user.id,
          'applicant_display_name': applicantDisplayName,
          'code_used': inputCode,
          'personal_referral_code': newPersonalReferralCode,
          'reinvite_limit': referralLimit,
          'reinvited': 0,
          'reinvite_stopped': false,
          'status': requiresApproval ? 'Pending' : 'Accepted',
          'is_paid': isPaidEvent,
          'ticket_price': ticketPrice,
          'payment_method': isPaidEvent ? 'MARTIWOLLET' : 'Free',
          'tier_name': tierName,
        }).select('id').single();

        final String tierKey = isVip ? 'vip' : (isPrv ? 'private' : 'regular');

        if (!requiresApproval && user != null) {
          await client.rpc('add_event_attendee', params: {
            'p_event_id': docId,
            'p_user_id': user.id,
            'p_tier': tierKey,
            'p_revenue_delta': (isPaidEvent && ticketPrice > 0) ? ticketPrice : 0,
          });
        } else if (isPaidEvent && ticketPrice > 0) {
          await client.rpc('add_event_revenue', params: {
            'p_event_id': docId,
            'p_revenue_delta': ticketPrice,
          });
        }

        // Send real notification to event creator
        if (eventCreatorId.isNotEmpty) {
          final String payNote = isPaidEvent ? " (Paid \$${ticketPrice.toStringAsFixed(ticketPrice % 1 == 0 ? 0 : 2)} via MARTIWOLLET)" : "";
          await SupabaseService.instance.sendNotification(
            recipientId: eventCreatorId,
            title: requiresApproval ? "New Join Request" : "New Guest Joined",
            message: requiresApproval
                ? "$applicantDisplayName requested to join your event '$eventTitle'$payNote."
                : "$applicantDisplayName joined your event '$eventTitle'$payNote.",
            type: requiresApproval ? "request" : "event",
            eventId: docId,
            eventTitle: eventTitle,
            requestId: insertedReq['id']?.toString(),
            senderDisplayName: applicantDisplayName,
          );
        }
      } catch (_) {}

      if (!mounted) return;
      final navContext = context;
      Navigator.pop(navContext);

      // Show payment banner if paid
      if (isPaidEvent) {
        TopBanner.show(
          navContext,
          title: "Payment Successful",
          message: "You paid \$${ticketPrice.toStringAsFixed(ticketPrice % 1 == 0 ? 0 : 2)} via MARTIWOLLET. Welcome to the event!",
          icon: Icons.check_circle_rounded,
          color: const Color(0xFF10B981),
        );
      }

      // 4. Show Advanced Event Card Confirmation Overlay
      _showAdvancedConfirmationDialog(
        context: navContext,
        title: eventTitle,
        category: category,
        hostName: hostName,
        date: date,
        time: time,
        location: location,
        requiresApproval: requiresApproval,
        allowRefund: allowRefund,
        isPaidEvent: isPaidEvent,
      );

    } catch (e) {
      if (mounted) {
        TopBanner.show(
          context,
          title: "Error",
          message: "Error joining event: $e",
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
      }
    } finally {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  Future<String?> _showMartiWalletPinDialog({
    required BuildContext context,
    required String eventTitle,
    required String tierName,
    required double price,
    required double balance,
    required bool allowRefund,
  }) async {
    final TextEditingController pinController = TextEditingController();
    String? errorMessage;
    final String formattedPrice = price % 1 == 0 ? price.toInt().toString() : price.toStringAsFixed(2);
    final String formattedBalance = balance % 1 == 0 ? balance.toInt().toString() : balance.toStringAsFixed(2);
    final double remaining = balance - price;
    final String formattedRemaining = remaining % 1 == 0 ? remaining.toInt().toString() : remaining.toStringAsFixed(2);

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16161D).withOpacity(0.97),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: const Color(0xFF10B981).withOpacity(0.4), width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withOpacity(0.2),
                        blurRadius: 30,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // MARTIWOLLET Badge Header
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFF10B981).withOpacity(0.4)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.account_balance_wallet_rounded, color: Color(0xFF10B981), size: 20),
                            SizedBox(width: 8),
                            Text(
                              "MARTIWOLLET Payment",
                              style: TextStyle(
                                color: Color(0xFF10B981),
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        eventTitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "This is a paid event",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Price and Balance Breakdown
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.04),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withOpacity(0.08)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("Ticket ($tierName):", style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 13)),
                                Text("\$$formattedPrice", style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.w900, fontSize: 16)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Divider(color: Colors.white.withOpacity(0.08), height: 1),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("MARTIWOLLET Balance:", style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12)),
                                Text("\$$formattedBalance", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text("Remaining Balance:", style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 11)),
                                Text("\$$formattedRemaining", style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Divider(color: Colors.white.withOpacity(0.08), height: 1),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  allowRefund ? Icons.currency_exchange_rounded : Icons.money_off_rounded,
                                  color: allowRefund ? const Color(0xFF10B981) : Colors.amber,
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    allowRefund
                                        ? "Refundable if you leave the event"
                                        : "No self-refund if you leave voluntarily",
                                    style: TextStyle(
                                      color: allowRefund ? const Color(0xFF10B981) : Colors.amber,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          "Enter your MARTIWOLLET PIN:",
                          style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // PIN Input Field
                      TextField(
                        controller: pinController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          letterSpacing: 6,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          counterText: "",
                          hintText: "••••",
                          hintStyle: TextStyle(color: Colors.white.withOpacity(0.2), letterSpacing: 6),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.06),
                          prefixIcon: const Icon(Icons.lock_rounded, color: Color(0xFF10B981)),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Color(0xFF10B981), width: 1.5)),
                        ),
                      ),

                      if (errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          errorMessage!,
                          style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ],

                      const SizedBox(height: 22),

                      // Buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(ctx, null),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: Colors.white.withOpacity(0.2)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: const Text("Cancel", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                final pin = pinController.text.trim();
                                if (pin.length < 4) {
                                  setDialogState(() {
                                    errorMessage = "Please enter at least 4 digits PIN";
                                  });
                                  return;
                                }
                                Navigator.pop(ctx, pin);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                elevation: 6,
                              ),
                              child: const Text("OK", style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<bool> _showPaymentConfirmationDialog({
    required BuildContext context,
    required double price,
    required String eventTitle,
    required bool allowRefund,
  }) async {
    final String formattedPrice = price % 1 == 0 ? price.toInt().toString() : price.toStringAsFixed(2);

    final bool? result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF16161D).withOpacity(0.97),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.4), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00C9FF).withOpacity(0.2),
                    blurRadius: 30,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00C9FF).withOpacity(0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.help_outline_rounded, color: Color(0xFF00C9FF), size: 36),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Payment Confirmation",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    "Are you sure you want to pay \$$formattedPrice from your MARTIWOLLET to join '$eventTitle'?",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: (allowRefund ? const Color(0xFF10B981) : Colors.amber).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (allowRefund ? const Color(0xFF10B981) : Colors.amber).withOpacity(0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          allowRefund ? Icons.currency_exchange_rounded : Icons.info_outline_rounded,
                          color: allowRefund ? const Color(0xFF10B981) : Colors.amber,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            allowRefund
                                ? "Refund Policy: Refund Allowed — you get a full refund to MARTIWOLLET if you leave."
                                : "Refund Policy: No Self-Refund — leaving voluntarily is non-refundable (host removal always refunds).",
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.85),
                              fontSize: 11.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      // Cancel
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.white.withOpacity(0.3)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text(
                            "Cancel",
                            style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // YES
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            elevation: 6,
                          ),
                          child: const Text(
                            "Confirm & Pay",
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    return result == true;
  }

  void _showAdvancedConfirmationDialog({
    required BuildContext context,
    required String title,
    required String category,
    required String hostName,
    required String date,
    required String time,
    required String location,
    required bool requiresApproval,
    required bool allowRefund,
    required bool isPaidEvent,
  }) {
    IconData icon = Icons.event;
    Color color = const Color(0xFF00C9FF);

    if (category == 'Wedding') {
      icon = Icons.favorite;
      color = const Color(0xFFFC466B);
    } else if (category == 'Birthdays') {
      icon = Icons.cake_rounded;
      color = const Color(0xFFFF512F);
    } else if (category == 'Graduation') {
      icon = Icons.school;
      color = const Color(0xFFFDBB2D);
    } else if (category == 'Business') {
      icon = Icons.rocket_launch;
      color = const Color(0xFF00C9FF);
    } else if (category == 'Dinner') {
      icon = Icons.local_dining;
      color = const Color(0xFF8E2DE2);
    } else if (category == 'Party') {
      icon = Icons.celebration;
      color = const Color(0xFFFA709A);
    }

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF16161D).withOpacity(0.96),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: color.withOpacity(0.4), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: color.withOpacity(0.25),
                    blurRadius: 30,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Category Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: color.withOpacity(0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: color, size: 16),
                        const SizedBox(width: 6),
                        Text(
                          category.toUpperCase(),
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Event Title
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Host Display Name Message
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.person_pin_rounded, color: Color(0xFF00C9FF), size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            "Hosted by $hostName",
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.9),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Details Box (Date, Time, Location)
                  if (date.isNotEmpty || location.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.04),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.08)),
                      ),
                      child: Column(
                        children: [
                          if (date.isNotEmpty || time.isNotEmpty)
                            Row(
                              children: [
                                Icon(Icons.calendar_month, color: color, size: 18),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    "$date  ${time.isNotEmpty ? '•  $time' : ''}",
                                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          if (location.isNotEmpty) ...[
                            if (date.isNotEmpty) const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(Icons.location_on, color: color, size: 18),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    location,
                                    style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 13),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),

                  // Status Message Banner
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: requiresApproval 
                          ? const Color(0xFFFDBB2D).withOpacity(0.15) 
                          : const Color(0xFF92FE9D).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: requiresApproval 
                            ? const Color(0xFFFDBB2D).withOpacity(0.4) 
                            : const Color(0xFF92FE9D).withOpacity(0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          requiresApproval ? Icons.pending_actions_rounded : Icons.check_circle_rounded,
                          color: requiresApproval ? const Color(0xFFFDBB2D) : const Color(0xFF92FE9D),
                          size: 26,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                requiresApproval ? "Request Sent!" : "Event Joined!",
                                style: TextStyle(
                                  color: requiresApproval ? const Color(0xFFFDBB2D) : const Color(0xFF92FE9D),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                requiresApproval
                                    ? "Your request was delivered to $hostName. Waiting for host approval."
                                    : "You are officially on the guest list for $title!",
                                style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Refund Policy Message Banner
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (allowRefund ? const Color(0xFF10B981) : Colors.amber).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: (allowRefund ? const Color(0xFF10B981) : Colors.amber).withOpacity(0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          allowRefund ? Icons.currency_exchange_rounded : Icons.money_off_rounded,
                          color: allowRefund ? const Color(0xFF10B981) : Colors.amber,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                allowRefund ? "Refund Policy: Refund Allowed" : "Refund Policy: No Self-Refund",
                                style: TextStyle(
                                  color: allowRefund ? const Color(0xFF10B981) : Colors.amber,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                allowRefund
                                    ? (isPaidEvent
                                        ? "If you leave or are removed by the host, your ticket will be refunded to MARTIWOLLET."
                                        : "This event allows refunds to MARTIWOLLET for paid tickets.")
                                    : "Leaving voluntarily is non-refundable. If removed or declined by host, you still get a full refund to MARTIWOLLET.",
                                style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11.5, height: 1.3),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: Colors.white,
                        elevation: 6,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      ),
                      child: const Text("Got It", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.55,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.95),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 50,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 30),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF00C9FF).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.login_rounded, size: 40, color: Color(0xFF00C9FF)),
            ),
            const SizedBox(height: 20),
            const Text(
              "Join an Event",
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Enter your invitation code.",
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withOpacity(0.6),
              ),
            ),
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32.0),
              child: TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  color: Colors.white, 
                  fontSize: 22, 
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  hintText: "ENTER CODE HERE",
                  hintStyle: TextStyle(
                    color: Colors.white.withOpacity(0.2),
                    letterSpacing: 1.5,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: Color(0xFF00C9FF), width: 2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32.0),
              child: SizedBox(
                width: double.infinity,
                height: 60,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submitCode,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00C9FF),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    elevation: 10,
                    shadowColor: const Color(0xFF00C9FF).withOpacity(0.5),
                  ),
                  child: _isLoading 
                    ? const SizedBox(
                        height: 24, width: 24, 
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)
                      )
                    : const Text(
                        "Join Now",
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

