import 'dart:ui';
import 'package:flutter/material.dart';

/// Shared MARTIWOLLET PIN & payment confirmation dialogs used across join and invite flows.
class MartiWalletDialogs {
  static Future<String?> showPinDialog({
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
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "This is a paid ticket",
                        style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 13),
                      ),
                      const SizedBox(height: 16),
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
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Color(0xFF10B981), width: 1.5),
                          ),
                        ),
                      ),
                      if (errorMessage != null) ...[
                        const SizedBox(height: 8),
                        Text(errorMessage!, style: const TextStyle(color: Colors.redAccent, fontSize: 12), textAlign: TextAlign.center),
                      ],
                      const SizedBox(height: 22),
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

  static Future<bool> showPaymentConfirmationDialog({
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
                    style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    "Are you sure you want to pay \$$formattedPrice from your MARTIWOLLET to join '$eventTitle'?",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 14, height: 1.5),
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
                            style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 11.5, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.white.withOpacity(0.3)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text("Cancel", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 14)),
                        ),
                      ),
                      const SizedBox(width: 12),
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
                          child: const Text("Confirm & Pay", style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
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
}
