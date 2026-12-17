import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'create_invitation_sheet.dart';
import 'join_event_sheet.dart';
import 'guests_sheet.dart';
import 'event_detail_sheet.dart';
import 'global_requests_sheet.dart';
import '../services/supabase_service.dart';

class MartiScreen extends StatefulWidget {
  const MartiScreen({super.key});

  @override
  State<MartiScreen> createState() => _MartiScreenState();
}

class _MartiScreenState extends State<MartiScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  int _selectedTab = 0;
  
  List<Map<String, dynamic>> get _myInvitations => [
    {
      "title": "Ahmed's Wedding",
      "type": "Wedding",
      "date": "Oct 24, 2026",
      "time": "18:00 - 23:00",
      "location": "Mogadishu Grand Hotel",
      "status": "Upcoming",
      "guests": 250,
      "isMine": true,
      "myContact": {"phone": "+252 61 1234567", "email": "me@marti.app"},
      "icon": Icons.favorite,
      "color": const Color(0xFFFC466B),
      "description": "Join us to celebrate the beautiful union of Ahmed and his bride. Dinner will be served after the main ceremony."
    },
    {
      "title": "Graduation Gala",
      "type": "Graduation",
      "date": "Dec 15, 2026",
      "time": "14:00 - 18:00",
      "location": "Banadir City Hall",
      "status": "Planning",
      "guests": 100,
      "isMine": true,
      "myContact": {"phone": "+252 61 1234567", "email": "me@marti.app"},
      "icon": Icons.school,
      "color": const Color(0xFFFDBB2D),
      "description": "Celebrating the graduation ceremony. We invite all friends and family to join this monumental achievement."
    },
  ];

  List<Map<String, dynamic>> get _attendingInvitations => [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showEventDetails(BuildContext context, Map<String, dynamic> item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      transitionAnimationController: AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 500),
      )..forward(),
      builder: (context) => EventDetailSheet(item: item),
    );
  }

  Widget _buildBottomSheet(BuildContext context, Map<String, dynamic> item) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.85,
        decoration: BoxDecoration(
          color: const Color(0xFF16161D).withOpacity(0.95),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(40),
            topRight: Radius.circular(40),
          ),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Stack(
          children: [
            // Top ambient glow based on item color
            Positioned(
              top: -50,
              left: 50,
              right: 50,
              child: Container(
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: item['color'].withOpacity(0.3),
                ),
              ),
            ),
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 50, sigmaY: 50),
                child: Container(color: Colors.transparent),
              ),
            ),
            
            // Content
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
                
                // Header Image/Gradient Block
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Container(
                    height: 180,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      gradient: LinearGradient(
                        colors: [item['color'].withOpacity(0.8), item['color']],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: item['color'].withOpacity(0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -20,
                          top: -20,
                          child: Icon(item['icon'], size: 150, color: Colors.white.withOpacity(0.2)),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.3),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  item['type'],
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                item['title'],
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 30),
                
                // Details
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDetailRow(Icons.calendar_today, "Date & Time", "${item['date']}\n${item['time']}", item['color']),
                        const SizedBox(height: 24),
                        _buildDetailRow(Icons.location_on, "Location", item['location'], item['color']),
                        const SizedBox(height: 24),
                        
                        // Conditional UI based on "isMine"
                        if (item['isMine'] == true) ...[
                          _buildDetailRow(Icons.people, "Guests", "${item['guests']} Invited", item['color']),
                          const SizedBox(height: 24),
                          // QR Code UI for Created By Me
                          Center(
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: item['color'].withOpacity(0.2),
                                        blurRadius: 15,
                                        spreadRadius: 5,
                                      ),
                                    ]
                                  ),
                                  child: Icon(Icons.qr_code_2, size: 100, color: item['color']),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  "Scan to Check-in Guests",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        
                        const SizedBox(height: 32),
                        const Text(
                          "About Event",
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          item['description'],
                          style: TextStyle(
                            fontSize: 15,
                            color: Colors.white.withOpacity(0.7),
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 100), // Space for button
                      ],
                    ),
                  ),
                ),
              ],
            ),
            
            // Bottom Action Button
            Positioned(
              bottom: 30,
              left: 24,
              right: 24,
              child: Container(
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: item['color'].withOpacity(0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: item['color'],
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  child: const Text(
                    "Close Details",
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

  Widget _buildDetailRow(IconData icon, String title, String subtitle, Color iconColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.15),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: iconColor, size: 24),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withOpacity(0.5),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0C),
      floatingActionButton: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
        child: _selectedTab == 0
            ? FloatingActionButton.extended(
                key: const ValueKey('create'),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const CreateInvitationSheet(),
                  );
                },
                backgroundColor: const Color(0xFF6366F1),
                icon: const Icon(Icons.add, color: Colors.white),
                label: const Text("New Event", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              )
            : FloatingActionButton.extended(
                key: const ValueKey('join'),
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.transparent,
                    builder: (context) => const JoinEventSheet(),
                  );
                },
                backgroundColor: const Color(0xFF00C9FF),
                icon: const Icon(Icons.login, color: Colors.white),
                label: const Text("Join Event", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 10),
            // Header & Search
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "Invitations",
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 20),
                        Icon(Icons.search, color: Colors.white.withOpacity(0.5)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            "Search invitations...",
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 15,
                            ),
                          ),
                        ),
                        Container(
                          height: 40,
                          width: 40,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.filter_list, color: Colors.white, size: 20),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            
            // Custom Tab Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(25),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    borderRadius: BorderRadius.circular(25),
                    color: const Color(0xFF6366F1),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF6366F1).withOpacity(0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white.withOpacity(0.5),
                  labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  tabs: [
                    Tab(text: "Created by me"),
                    Tab(text: "Attending"),
                  ],
                  onTap: (index) {
                    setState(() {
                      _selectedTab = index;
                    });
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            
            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildMyEventsStream(),
                  _buildAttendingEventsStream(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyEventsStream() {
    final user = SupabaseService.instance.currentUser;
    if (user == null) {
      return const Center(child: Text("Please log in to see your events", style: TextStyle(color: Colors.white)));
    }

    return FutureBuilder<Map<String, dynamic>?>(
      future: SupabaseService.instance.getUserProfile(),
      builder: (context, profileSnapshot) {
        if (profileSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFF6366F1)));
        }

        final userProfile = profileSnapshot.data;
        final userPhone = userProfile?['phone_number'] ?? user.phone ?? "No Phone";
        final userEmail = userProfile?['email'] ?? user.email ?? "No Email";

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: Supabase.instance.client.from('requests').stream(primaryKey: ['id']),
          builder: (context, requestsSnap) {
            final Map<String, int> eventRequestsCountMap = {};
            if (requestsSnap.hasData) {
              for (var data in requestsSnap.data!) {
                final String eventId = (data['event_id'] ?? '').toString();
                final String eventTitle = (data['event_title'] ?? '').toString().toLowerCase();
                final String status = (data['status'] ?? '').toString();

                if (status != 'Rejected' && status != 'Left') {
                  if (eventId.isNotEmpty) {
                    eventRequestsCountMap[eventId] = (eventRequestsCountMap[eventId] ?? 0) + 1;
                  }
                  if (eventTitle.isNotEmpty) {
                    eventRequestsCountMap['title_$eventTitle'] = (eventRequestsCountMap['title_$eventTitle'] ?? 0) + 1;
                  }
                }
              }
            }

            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('events')
                  .stream(primaryKey: ['id'])
                  .eq('creator_id', user.id),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Could not load your events: ${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF6366F1)));
                }

                final docs = (snapshot.data ?? []).toList();
                if (docs.isEmpty) {
                  return const Center(child: Text('No events created yet.', style: TextStyle(color: Colors.white54)));
                }

                docs.sort((a, b) {
                  final aTime = SupabaseService.parseTimestamp(a['created_at']);
                  final bTime = SupabaseService.parseTimestamp(b['created_at']);
                  if (aTime == null || bTime == null) return 0;
                  return bTime.compareTo(aTime);
                });

                final items = docs.map((data) {
                  final docId = (data['id'] ?? '').toString();
                  final title = (data['title'] ?? '').toString().toLowerCase();

                  IconData icon = Icons.event;
                  Color color = const Color(0xFFFC466B);

                  final type = data['type'] ?? 'Other';
                  if (type == 'Wedding') {
                    icon = Icons.favorite;
                    color = const Color(0xFFFC466B);
                  } else if (type == 'Birthdays') {
                    icon = Icons.cake_rounded;
                    color = const Color(0xFFFF512F);
                  } else if (type == 'Graduation') {
                    icon = Icons.school;
                    color = const Color(0xFFFDBB2D);
                  } else if (type == 'Business') {
                    icon = Icons.rocket_launch;
                    color = const Color(0xFF00C9FF);
                  } else if (type == 'Dinner') {
                    icon = Icons.local_dining;
                    color = const Color(0xFF8E2DE2);
                  } else if (type == 'Party') {
                    icon = Icons.celebration;
                    color = const Color(0xFFFA709A);
                  }

                  int guestCount = (data['guests'] as num?)?.toInt() ?? 0;
                  final attendeeList = data['attendee_ids'];
                  if (attendeeList is List && attendeeList.length > guestCount) {
                    guestCount = attendeeList.length;
                  }

                  final reqCount = eventRequestsCountMap[docId] ?? eventRequestsCountMap['title_$title'] ?? 0;
                  if (reqCount > guestCount) {
                    guestCount = reqCount;
                  }

                  final String rawCreatorName = (data['creator_name'] ?? '').toString().trim();
                  String hostName = rawCreatorName.isNotEmpty ? rawCreatorName : 'Event Host';

                  return {
                    "id": docId,
                    "title": data['title'] ?? "Untitled",
                    "type": type,
                    "date": data['date'] ?? "",
                    "time": data['time'] ?? "",
                    "location": data['location'] ?? "",
                    "status": data['status'] ?? "Upcoming",
                    "guests": guestCount,
                    "isMine": true,
                    "isPublic": data['is_public'] ?? false,
                    "vipPublic": (data['is_public'] == true) && (data['vip_public'] == true),
                    "regularPublic": (data['is_public'] == true) && (data['regular_public'] ?? false),
                    "privatePublic": (data['is_public'] == true) && (data['private_public'] == true),
                    "myContact": {"phone": userPhone, "email": userEmail},
                    "icon": icon,
                    "color": color,
                    "description": data['description'] ?? "",
                    "hostName": hostName,
                    "creatorId": data['creator_id'] ?? user.id,
                    "totalRevenue": (data['total_revenue'] as num?)?.toDouble() ?? 0.0,
                    "withdrawnAmount": (data['withdrawn_amount'] as num?)?.toDouble() ?? 0.0,
                    "vipCode": data['vip_code'] ?? "MRT-VIP-${docId.length >= 4 ? docId.substring(0, 4) : '9090'}",
                    "regularCode": data['regular_code'] ?? "MRT-REG-${docId.length >= 4 ? docId.substring(0, 4) : '1010'}",
                    "privateCode": data['private_code'] ?? "MRT-PRV-${docId.length >= 4 ? docId.substring(0, 4) : '7777'}",
                    "requiresApproval": data['requires_approval'] ?? false,
                    "vipRequiresApproval": data['vip_requires_approval'] ?? (data['requires_approval'] ?? false),
                    "regularRequiresApproval": data['regular_requires_approval'] ?? (data['requires_approval'] ?? false),
                    "privateRequiresApproval": data['private_requires_approval'] ?? (data['requires_approval'] ?? false),
                    "allowReferral": data['allow_referral'] ?? false,
                    "allowRefund": data['allow_refund'] ?? false,
                    "referralLimit": data['referral_limit'] ?? 0,
                    "isPaid": data['is_paid'] ?? false,
                    "pricingType": data['pricing_type'] ?? 'single',
                    "price": data['price'] ?? '0',
                    "generalPrice": data['general_price'] ?? '',
                    "vipPrice": data['vip_price'] ?? '',
                    "regularPrice": data['regular_price'] ?? '',
                    "privatePrice": data['private_price'] ?? '',
                    "hasGuestLimit": data['has_guest_limit'] ?? false,
                    "guestLimitType": data['guest_limit_type'] ?? 'overall',
                    "maxGuests": data['max_guests'],
                    "vipLimit": data['vip_limit'],
                    "regularLimit": data['regular_limit'],
                    "privateLimit": data['private_limit'],
                    "vipEnabled": data['vip_enabled'] ?? true,
                    "regularEnabled": data['regular_enabled'] ?? true,
                    "privateEnabled": data['private_enabled'] ?? true,
                    "vipAccessMode": data['vip_access_mode'] ?? 'who_get',
                    "regularAccessMode": data['regular_access_mode'] ?? 'who_get',
                    "privateAccessMode": data['private_access_mode'] ?? 'who_get',
                    "vipGuestsCount": data['vip_guests_count'] ?? 0,
                    "regularGuestsCount": data['regular_guests_count'] ?? 0,
                    "privateGuestsCount": data['private_guests_count'] ?? 0,
                  };
                }).toList();

                return _buildInvitationList(items);
              },
            );
          },
        );
      }
    );
  }

  Widget _buildAttendingEventsStream() {
    final user = SupabaseService.instance.currentUser;
    if (user == null) {
      return const Center(child: Text("Please log in to see attending events", style: TextStyle(color: Colors.white)));
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client.from('requests').stream(primaryKey: ['id']),
      builder: (context, requestsSnap) {
        final joinedEventIds = <String, String>{};
        if (requestsSnap.hasData) {
          for (var data in requestsSnap.data!) {
            final String status = (data['status'] ?? '').toString();
            final String applicantId = (data['applicant_id'] ?? '').toString();
            final String eventId = (data['event_id'] ?? '').toString().trim();

            final bool isCurrentUser = user.id.isNotEmpty && user.id == applicantId;

            if ((status == 'Accepted' || status == 'Pending') && isCurrentUser && eventId.isNotEmpty) {
              if (!joinedEventIds.containsKey(eventId) || status == 'Accepted') {
                joinedEventIds[eventId] = status;
              }
            }
          }
        }

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: Supabase.instance.client.from('events').stream(primaryKey: ['id']),
          builder: (context, eventsSnap) {
            if (eventsSnap.hasError) {
              return Center(child: Text('Error: ${eventsSnap.error}', style: const TextStyle(color: Colors.white)));
            }
            if (eventsSnap.connectionState == ConnectionState.waiting &&
                !eventsSnap.hasData) {
              return const Center(child: CircularProgressIndicator(color: Color(0xFF6366F1)));
            }

            final allDocs = eventsSnap.data ?? [];
            final attendingDocs = allDocs.where((data) {
              final docId = (data['id'] ?? '').toString();
              final attendeeIds = data['attendee_ids'];
              final bool inAttendeeArray = attendeeIds is List && attendeeIds.contains(user.id);
              final bool inJoinedRequests = joinedEventIds.containsKey(docId);
              final bool isNotMine = data['creator_id'] != user.id;

              return (inAttendeeArray || inJoinedRequests) && isNotMine;
            }).toList();

            if (attendingDocs.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00C9FF).withOpacity(0.12),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF00C9FF).withOpacity(0.3)),
                        ),
                        child: const Icon(Icons.event_seat_rounded, size: 48, color: Color(0xFF00C9FF)),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        "No Attending Events",
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "You haven't joined any events yet. Tap '+' and enter an invitation code to join!",
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13, height: 1.5),
                      ),
                    ],
                  ),
                ),
              );
            }

            final items = attendingDocs.map((data) {
              final docId = (data['id'] ?? '').toString();
              IconData icon = Icons.event;
              Color color = const Color(0xFF00C9FF);

              final type = data['type'] ?? 'Other';
              if (type == 'Wedding') {
                icon = Icons.favorite;
                color = const Color(0xFFFC466B);
              } else if (type == 'Birthdays') {
                icon = Icons.cake_rounded;
                color = const Color(0xFFFF512F);
              } else if (type == 'Graduation') {
                icon = Icons.school;
                color = const Color(0xFFFDBB2D);
              } else if (type == 'Business') {
                icon = Icons.rocket_launch;
                color = const Color(0xFF00C9FF);
              } else if (type == 'Dinner') {
                icon = Icons.local_dining;
                color = const Color(0xFF8E2DE2);
              } else if (type == 'Party') {
                icon = Icons.celebration;
                color = const Color(0xFFFA709A);
              }

              int guestCount = (data['guests'] as num?)?.toInt() ?? 0;
              final attendeeList = data['attendee_ids'];
              if (attendeeList is List && attendeeList.length > guestCount) {
                guestCount = attendeeList.length;
              }

              final String reqStatus = joinedEventIds[docId] ?? 'Pending';
              final String displayStatus = reqStatus == 'Accepted' ? 'Joined' : 'Pending Approval';

              final String rawCreatorName = (data['creator_name'] ?? '').toString().trim();
              String hostName = rawCreatorName.isNotEmpty ? rawCreatorName : 'Event Host';

              return {
                "id": docId,
                "title": data['title'] ?? "Untitled Event",
                "type": type,
                "date": data['date'] ?? "",
                "time": data['time'] ?? "",
                "location": data['location'] ?? "",
                "status": displayStatus,
                "guests": guestCount,
                "isMine": false,
                "isPublic": data['is_public'] ?? false,
                "vipPublic": (data['is_public'] == true) && (data['vip_public'] == true),
                "regularPublic": (data['is_public'] == true) && (data['regular_public'] ?? false),
                "privatePublic": (data['is_public'] == true) && (data['private_public'] == true),
                "requiresApproval": data['requires_approval'] ?? false,
                "vipRequiresApproval": data['vip_requires_approval'] ?? (data['requires_approval'] ?? false),
                "regularRequiresApproval": data['regular_requires_approval'] ?? (data['requires_approval'] ?? false),
                "privateRequiresApproval": data['private_requires_approval'] ?? (data['requires_approval'] ?? false),
                "icon": icon,
                "color": color,
                "description": data['description'] ?? "",
                "hostName": hostName,
                "vipCode": data['vip_code'] ?? '',
                "regularCode": data['regular_code'] ?? '',
                "privateCode": data['private_code'] ?? '',
                "allowReferral": data['allow_referral'] ?? false,
                "allowRefund": data['allow_refund'] ?? false,
                "referralLimit": data['referral_limit'] ?? 0,
                "vipAccessMode": data['vip_access_mode'] ?? 'who_get',
                "regularAccessMode": data['regular_access_mode'] ?? 'who_get',
                "privateAccessMode": data['private_access_mode'] ?? 'who_get',
              };
            }).toList();

            return _buildInvitationList(items);
          },
        );
      },
    );
  }

  Widget _buildSwipeBackground(bool isEdit) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: isEdit ? const Color(0xFF00C9FF).withOpacity(0.9) : const Color(0xFFFC466B).withOpacity(0.9),
        borderRadius: BorderRadius.circular(24),
      ),
      alignment: isEdit ? Alignment.centerLeft : Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(isEdit ? Icons.edit : Icons.delete_outline, color: Colors.white, size: 32),
          const SizedBox(height: 8),
          Text(isEdit ? "Edit" : "Delete", style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildLeaveSwipeBackground() {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFFC466B).withOpacity(0.9),
        borderRadius: BorderRadius.circular(24),
      ),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 30),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.exit_to_app_rounded, color: Colors.white, size: 32),
          SizedBox(height: 8),
          Text("Leave Event", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildInvitationList(List<Map<String, dynamic>> items) {
    return ListView.builder(
      padding: const EdgeInsets.only(top: 10, bottom: 40, left: 24, right: 24),
      physics: const BouncingScrollPhysics(),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final childNode = GestureDetector(
          onTap: () => _showEventDetails(context, item),
          child: Container(
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.03),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Row(
              children: [
                Container(
                  width: 100,
                  height: 120,
                  decoration: BoxDecoration(
                    color: item['color'].withOpacity(0.2),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(24),
                      bottomLeft: Radius.circular(24),
                    ),
                  ),
                  child: Center(
                    child: Icon(item['icon'], color: item['color'], size: 40),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              item['date'],
                              style: TextStyle(
                                color: item['color'],
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            Builder(builder: (context) {
                              final status = item['status'] as String? ?? '';
                              final isPending = status == 'Pending Approval';
                              final isJoined = status == 'Joined';
                              final badgeBg = isPending
                                  ? const Color(0xFFFDBB2D).withOpacity(0.18)
                                  : isJoined
                                      ? Colors.green.withOpacity(0.18)
                                      : Colors.white.withOpacity(0.08);
                              final badgeBorder = isPending
                                  ? const Color(0xFFFDBB2D).withOpacity(0.5)
                                  : isJoined
                                      ? Colors.green.withOpacity(0.4)
                                      : Colors.white.withOpacity(0.1);
                              final badgeTextColor = isPending
                                  ? const Color(0xFFFDBB2D)
                                  : isJoined
                                      ? Colors.greenAccent
                                      : Colors.white70;
                              final badgeLabel = isPending
                                  ? '⏳ Pending'
                                  : isJoined
                                      ? '✓ Joined'
                                      : (item['type'] ?? 'Event');
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: badgeBorder),
                                ),
                                child: Text(
                                  badgeLabel,
                                  style: TextStyle(
                                    color: badgeTextColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item['title'],
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(Icons.location_on, color: Colors.white.withOpacity(0.5), size: 14),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                item['location'],
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.5),
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (item['isMine'] == true) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (item['color'] as Color).withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: (item['color'] as Color).withOpacity(0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.people_alt_rounded, color: item['color'] as Color, size: 12),
                                    const SizedBox(width: 4),
                                    Text(
                                      "${item['guests']} Guests",
                                      style: TextStyle(color: item['color'] as Color, fontSize: 11, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.07),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.white.withOpacity(0.12)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.person_outline_rounded, color: Colors.white.withOpacity(0.5), size: 12),
                                    const SizedBox(width: 4),
                                    Text(
                                      item['hostName'] ?? 'Host',
                                      style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        
        if (item['isMine'] == true && item['id'] != null) {
          return Dismissible(
            key: Key(item['id']),
            direction: DismissDirection.horizontal,
            background: _buildSwipeBackground(true), // Left to right -> Edit
            secondaryBackground: _buildSwipeBackground(false), // Right to left -> Delete
            confirmDismiss: (direction) async {
              if (direction == DismissDirection.endToStart) {
                // Delete confirmation
                return await showDialog(
                  context: context,
                  builder: (context) => AlertDialog(
                    backgroundColor: const Color(0xFF16161D),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    title: const Text("Delete Event", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    content: const Text("Are you sure you want to delete this event? This action cannot be undone.", style: TextStyle(color: Colors.white70)),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text("Cancel", style: TextStyle(color: Colors.white54))),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                        onPressed: () => Navigator.of(context).pop(true), 
                        child: const Text("Delete", style: TextStyle(color: Colors.white))
                      ),
                    ],
                  ),
                );
              } else if (direction == DismissDirection.startToEnd) {
                // Edit action
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => CreateInvitationSheet(eventData: item),
                );
                return false;
              }
              return false;
            },
            onDismissed: (direction) async {
              if (direction == DismissDirection.endToStart) {
                try {
                  await SupabaseService.instance.client
                      .from('events')
                      .delete()
                      .eq('id', item['id']);
                } catch (_) {}
              }
            },
            child: childNode,
          );
        } else if (item['isMine'] == false && item['id'] != null) {
          // Attending event swipe -> Leave event!
          return Dismissible(
            key: Key(item['id']),
            direction: DismissDirection.endToStart,
            background: _buildLeaveSwipeBackground(),
            confirmDismiss: (direction) async {
              final bool allowRefund = item['allowRefund'] == true;
              return await showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: const Color(0xFF16161D),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  title: const Text("Leave Event?", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  content: Text(
                    allowRefund
                        ? "Are you sure you want to leave '${item['title']}'? If you paid for a ticket, it will be refunded to your MARTIWOLLET."
                        : "Are you sure you want to leave '${item['title']}'? This event does not allow self-refunds if you paid for a ticket.",
                    style: const TextStyle(color: Colors.white70),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text("Cancel", style: TextStyle(color: Colors.white54))),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFC466B), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      onPressed: () => Navigator.of(context).pop(true), 
                      child: const Text("Leave Event", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))
                    ),
                  ],
                ),
              );
            },
            onDismissed: (direction) async {
              final user = SupabaseService.instance.currentUser;
              double refunded = 0.0;
              if (user != null) {
                try {
                  refunded = await SupabaseService.instance.leaveEvent(
                    eventId: item['id'].toString(),
                    userId: user.id,
                  );
                } catch (_) {}
              }
              if (mounted) {
                final String refundMsg = refunded > 0
                    ? " \$${refunded.toStringAsFixed(refunded % 1 == 0 ? 0 : 2)} refunded to MARTIWOLLET."
                    : "";
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("You left '${item['title']}'.$refundMsg"),
                    backgroundColor: refunded > 0 ? const Color(0xFF10B981) : const Color(0xFFFC466B),
                  ),
                );
              }
            },
            child: childNode,
          );
        }
        
        return childNode;
      },
    );
  }
}
