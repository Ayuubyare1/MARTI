import 'package:flutter/material.dart';
import '../services/supabase_service.dart';

/// Shared visual helpers and data mapper for event cards across Home & Public Events.
class EventCardHelper {
  static const List<Map<String, dynamic>> categories = [
    {'name': 'All', 'icon': Icons.grid_view_rounded, 'color': Color(0xFF6366F1)},
    {'name': 'Birthdays', 'icon': Icons.cake_rounded, 'color': Color(0xFFFF512F)},
    {'name': 'Wedding', 'icon': Icons.favorite_rounded, 'color': Color(0xFFFC466B)},
    {'name': 'Graduation', 'icon': Icons.school_rounded, 'color': Color(0xFFFDBB2D)},
    {'name': 'Party', 'icon': Icons.celebration_rounded, 'color': Color(0xFFFA709A)},
    {'name': 'Business', 'icon': Icons.rocket_launch_rounded, 'color': Color(0xFF00C9FF)},
    {'name': 'Dinner', 'icon': Icons.local_dining_rounded, 'color': Color(0xFF8E2DE2)},
  ];

  static IconData iconForType(String type) {
    switch (type) {
      case 'Wedding':
        return Icons.favorite_rounded;
      case 'Birthdays':
        return Icons.cake_rounded;
      case 'Graduation':
        return Icons.school_rounded;
      case 'Business':
        return Icons.rocket_launch_rounded;
      case 'Dinner':
        return Icons.local_dining_rounded;
      case 'Party':
        return Icons.celebration_rounded;
      default:
        return Icons.event_rounded;
    }
  }

  static List<Color> colorsForType(String type) {
    switch (type) {
      case 'Wedding':
        return [const Color(0xFFFC466B), const Color(0xFF3F5EFB)];
      case 'Birthdays':
        return [const Color(0xFFFF512F), const Color(0xFFDD2476)];
      case 'Graduation':
        return [const Color(0xFFFDBB2D), const Color(0xFF22C1C3)];
      case 'Business':
        return [const Color(0xFF00C9FF), const Color(0xFF92FE9D)];
      case 'Dinner':
        return [const Color(0xFF8E2DE2), const Color(0xFF4A00E0)];
      case 'Party':
        return [const Color(0xFFFA709A), const Color(0xFFFEE140)];
      default:
        return [const Color(0xFF6366F1), const Color(0xFF06B6D4)];
    }
  }

  static String hostNameFrom(Map<String, dynamic> docData) {
    final raw = (docData['creator_name'] ?? '').toString().trim();
    return raw.isNotEmpty ? raw : 'Event Host';
  }

  static String priceLabelFrom(Map<String, dynamic> docData) {
    final bool isPaid = docData['is_paid'] == true;
    if (!isPaid) return 'FREE';

    final String pricingType = (docData['pricing_type'] ?? 'single').toString();
    String candidate = '';
    if (pricingType == 'custom') {
      final regPub = docData['regular_public'] ?? true;
      final vipPub = docData['vip_public'] == true;
      final prvPub = docData['private_public'] == true;
      if (regPub && (docData['regular_price'] ?? '').toString().trim().isNotEmpty) {
        candidate = docData['regular_price'].toString().trim();
      } else if (vipPub && (docData['vip_price'] ?? '').toString().trim().isNotEmpty) {
        candidate = docData['vip_price'].toString().trim();
      } else if (prvPub && (docData['private_price'] ?? '').toString().trim().isNotEmpty) {
        candidate = docData['private_price'].toString().trim();
      } else {
        for (final key in ['regular_price', 'vip_price', 'private_price', 'general_price', 'price']) {
          final v = (docData[key] ?? '').toString().trim();
          if (v.isNotEmpty && v != '0') {
            candidate = v;
            break;
          }
        }
      }
    } else {
      candidate = (docData['general_price'] ?? docData['price'] ?? '').toString().trim();
    }

    final clean = candidate.replaceAll(RegExp(r'[^0-9.]'), '');
    final numVal = double.tryParse(clean) ?? 0.0;
    if (numVal <= 0) return 'FREE';
    return '\$${numVal % 1 == 0 ? numVal.toInt() : numVal.toStringAsFixed(2)}';
  }

  static Map<String, dynamic> toItemMap(Map<String, dynamic> docData, String? currentUserId) {
    final String docId = (docData['id'] ?? '').toString();
    final String type = (docData['type'] ?? 'Other').toString();
    final List<Color> colors = colorsForType(type);
    final IconData icon = iconForType(type);
    final String hostId = (docData['creator_id'] ?? '').toString();
    final bool isMine = currentUserId != null && hostId == currentUserId;
    final bool isPublic = docData['is_public'] == true;
    final bool vipPublic = isPublic && (docData['vip_public'] == true);
    final bool regularPublic = isPublic && (docData['regular_public'] ?? false);
    final bool privatePublic = isPublic && (docData['private_public'] == true);

    return {
      'id': docId,
      'title': docData['title'] ?? 'Untitled Event',
      'type': type,
      'date': docData['date'] ?? '',
      'time': docData['time'] ?? '',
      'location': docData['location'] ?? '',
      'description': docData['description'] ?? '',
      'status': (docData['status'] ?? 'Active').toString(),
      'guests': (docData['guests'] as num?)?.toInt() ?? 0,
      'isMine': isMine,
      'isPublic': isPublic,
      'vipPublic': vipPublic,
      'regularPublic': regularPublic,
      'privatePublic': privatePublic,
      'requiresApproval': docData['requires_approval'] ?? false,
      'vipRequiresApproval': docData['vip_requires_approval'] ?? (docData['requires_approval'] ?? false),
      'regularRequiresApproval': docData['regular_requires_approval'] ?? (docData['requires_approval'] ?? false),
      'privateRequiresApproval': docData['private_requires_approval'] ?? (docData['requires_approval'] ?? false),
      'icon': icon,
      'color': colors[0],
      'vipCode': (isMine || (isPublic && vipPublic)) ? (docData['vip_code'] ?? '') : '',
      'regularCode': (isMine || (isPublic && regularPublic)) ? (docData['regular_code'] ?? '') : '',
      'privateCode': (isMine || (isPublic && privatePublic)) ? (docData['private_code'] ?? '') : '',
      'allowReferral': docData['allow_referral'] ?? false,
      'allowRefund': docData['allow_refund'] ?? false,
      'referralLimit': docData['referral_limit'] ?? 0,
      'hostName': hostNameFrom(docData),
      'creatorId': hostId,
      'totalRevenue': (docData['total_revenue'] as num?)?.toDouble() ?? 0.0,
      'withdrawnAmount': (docData['withdrawn_amount'] as num?)?.toDouble() ?? 0.0,
      'isPaid': docData['is_paid'] ?? false,
      'pricingType': docData['pricing_type'] ?? 'single',
      'price': docData['price'] ?? '0',
      'generalPrice': docData['general_price'] ?? '',
      'vipPrice': docData['vip_price'] ?? '',
      'regularPrice': docData['regular_price'] ?? '',
      'privatePrice': docData['private_price'] ?? '',
      'hasGuestLimit': docData['has_guest_limit'] ?? false,
      'guestLimitType': docData['guest_limit_type'] ?? 'overall',
      'maxGuests': docData['max_guests'],
      'vipLimit': docData['vip_limit'],
      'regularLimit': docData['regular_limit'],
      'privateLimit': docData['private_limit'],
      'vipEnabled': docData['vip_enabled'] ?? true,
      'regularEnabled': docData['regular_enabled'] ?? true,
      'privateEnabled': docData['private_enabled'] ?? true,
      'vipAccessMode': docData['vip_access_mode'] ?? 'who_get',
      'regularAccessMode': docData['regular_access_mode'] ?? 'who_get',
      'privateAccessMode': docData['private_access_mode'] ?? 'who_get',
    };
  }
}

/// Sleek compact card for displaying a Public Event in feed/search lists.
class PublicEventCard extends StatelessWidget {
  final Map<String, dynamic> docData;
  final VoidCallback onTap;

  const PublicEventCard({
    super.key,
    required this.docData,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final String type = (docData['type'] ?? 'Other').toString();
    final List<Color> colors = EventCardHelper.colorsForType(type);
    final IconData icon = EventCardHelper.iconForType(type);
    final String title = (docData['title'] ?? 'Untitled Event').toString();
    final String date = (docData['date'] ?? '').toString();
    final String time = (docData['time'] ?? '').toString();
    final String location = (docData['location'] ?? '').toString();
    final String hostName = EventCardHelper.hostNameFrom(docData);
    final String priceLabel = EventCardHelper.priceLabelFrom(docData);
    final bool isFree = priceLabel == 'FREE';
    final bool isPaused = (docData['status'] ?? 'Active').toString().toLowerCase() == 'paused';
    final bool allowRefund = docData['allow_refund'] == true;
    final int guestCount = (docData['guests'] as num?)?.toInt() ?? 0;
    final String? uid = SupabaseService.instance.currentUserId;
    final bool isMine = uid != null && (docData['creator_id'] ?? '').toString() == uid;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.045),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withOpacity(0.09)),
          boxShadow: [
            BoxShadow(
              color: colors[0].withOpacity(0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Gradient Category Icon Tile
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: colors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: colors[0].withOpacity(0.32),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 14),

            // Event Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Badges Row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors[0].withOpacity(0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          type.toUpperCase(),
                          style: TextStyle(
                            color: colors[0],
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: (isFree ? const Color(0xFF00C9FF) : const Color(0xFF10B981)).withOpacity(0.16),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          priceLabel,
                          style: TextStyle(
                            color: isFree ? const Color(0xFF00C9FF) : const Color(0xFF10B981),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      if (allowRefund) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Refund Allowed',
                          child: Icon(
                            Icons.currency_exchange_rounded,
                            color: const Color(0xFF10B981).withOpacity(0.9),
                            size: 13,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isPaused ? Colors.orange : const Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isPaused ? 'PAUSED' : 'LIVE',
                        style: TextStyle(
                          color: isPaused ? Colors.orange : const Color(0xFF10B981),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),

                  // Title
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),

                  // Date & Location
                  if (date.isNotEmpty || location.isNotEmpty)
                    Row(
                      children: [
                        if (date.isNotEmpty) ...[
                          Icon(Icons.calendar_today_rounded, size: 11.5, color: Colors.white.withOpacity(0.55)),
                          const SizedBox(width: 4),
                          Text(
                            time.isNotEmpty ? '$date • $time' : date,
                            style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11.5),
                          ),
                        ],
                        if (date.isNotEmpty && location.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text('•', style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 11)),
                          ),
                        if (location.isNotEmpty) ...[
                          Icon(Icons.location_on_rounded, size: 12, color: Colors.white.withOpacity(0.55)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              location,
                              style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ],
                    ),

                  const SizedBox(height: 8),

                  // Bottom Row: Host & Going count
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.person_rounded, size: 13, color: Colors.white.withOpacity(0.5)),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                hostName,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.75),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          if (isMine) ...[
                            Icon(Icons.people_alt_rounded, size: 13, color: Colors.white.withOpacity(0.55)),
                            const SizedBox(width: 4),
                            Text(
                              '$guestCount Going',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.75),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Icon(Icons.arrow_forward_ios_rounded, size: 11, color: colors[0]),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
