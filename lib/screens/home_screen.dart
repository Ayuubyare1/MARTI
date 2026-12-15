import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';
import '../widgets/public_event_card.dart';
import 'event_detail_sheet.dart';
import 'public_events_screen.dart';
import 'scanner_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback? onSeeAllPublicEvents;

  const HomeScreen({super.key, this.onSeeAllPublicEvents});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.78);
  int _currentPage = 0;
  String _selectedCategoryFilter = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> get _filterCategories => EventCardHelper.categories;

  @override
  void dispose() {
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = SupabaseService.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0C),
      body: Stack(
        children: [
          // Ambient Background Glows
          Positioned(
            top: -100,
            left: -100,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF6366F1).withOpacity(0.14),
              ),
            ),
          ),
          Positioned(
            top: 250,
            right: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFFF512F).withOpacity(0.12),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: Container(color: Colors.transparent),
            ),
          ),

          // Main Content
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),

                  // Header with User Display Name
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _greetingText(),
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withOpacity(0.6),
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user != null
                                  ? "Welcome, ${_firstName(user)} 👋"
                                  : "Welcome Back 👋",
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFFFF512F)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6366F1).withOpacity(0.4),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 22,
                            backgroundColor: const Color(0xFF1E1E24),
                            child: (user?.userMetadata?['avatar_url']?.toString().isNotEmpty ?? false)
                                ? ClipOval(
                                    child: Image.network(user!.userMetadata!['avatar_url'].toString(), fit: BoxFit.cover),
                                  )
                                : const Icon(Icons.person, color: Colors.white, size: 24),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Interactive Search Bar & Scanner Button
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 56,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withOpacity(0.12)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.25),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                )
                              ],
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 18),
                                Icon(Icons.search_rounded, color: Colors.white.withOpacity(0.5), size: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                                    decoration: InputDecoration(
                                      hintText: "Search public & featured events...",
                                      hintStyle: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 14),
                                      border: InputBorder.none,
                                    ),
                                    onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                                  ),
                                ),
                                if (_searchQuery.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.clear, color: Colors.white70, size: 18),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const ScannerScreen(scanAttempts: 0)),
                            );
                          },
                          child: Container(
                            height: 56,
                            width: 56,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF6366F1), Color(0xFF00C9FF)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF00C9FF).withOpacity(0.4),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Category Filter Bar (Replaces old Explore Category)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Categories",
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          "Filter Events",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withOpacity(0.5),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Horizontal Category Pills
                  SizedBox(
                    height: 44,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      itemCount: _filterCategories.length,
                      itemBuilder: (context, index) {
                        final cat = _filterCategories[index];
                        final String name = cat['name'];
                        final IconData catIcon = cat['icon'];
                        final Color catColor = cat['color'];
                        final bool isSelected = _selectedCategoryFilter == name;

                        return GestureDetector(
                          onTap: () => setState(() => _selectedCategoryFilter = name),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            margin: const EdgeInsets.only(right: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelected ? catColor.withOpacity(0.25) : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected ? catColor : Colors.white.withOpacity(0.1),
                                width: isSelected ? 1.5 : 1.0,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(color: catColor.withOpacity(0.3), blurRadius: 10, spreadRadius: 1),
                                    ]
                                  : [],
                            ),
                            child: Row(
                              children: [
                                Icon(catIcon, color: isSelected ? catColor : Colors.white.withOpacity(0.7), size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  name,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : Colors.white.withOpacity(0.7),
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Section Title: Featured & Upcoming Events
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Text(
                              "Featured Events",
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF6366F1).withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                "LIVE",
                                style: TextStyle(color: Color(0xFF00C9FF), fontSize: 10, fontWeight: FontWeight.w900),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          "Swipe to view →",
                          style: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ── Real Supabase Carousel with Smooth Horizontal Scroll ──
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: user != null
                        ? Supabase.instance.client
                            .from('requests')
                            .stream(primaryKey: ['id'])
                            .eq('applicant_id', user.id)
                        : const Stream.empty(),
                    builder: (context, myReqSnap) {
                      final myJoinedEventIds = <String>{};
                      for (final req in (myReqSnap.data ?? [])) {
                        final st = (req['status'] ?? '').toString();
                        final eid = (req['event_id'] ?? '').toString();
                        if (st != 'Rejected' && st != 'Left' && eid.isNotEmpty) {
                          myJoinedEventIds.add(eid);
                        }
                      }

                      return StreamBuilder<List<Map<String, dynamic>>>(
                        stream: Supabase.instance.client
                            .from('events')
                            .stream(primaryKey: ['id']),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState == ConnectionState.waiting &&
                              !snapshot.hasData) {
                            return const SizedBox(
                              height: 320,
                              child: Center(child: CircularProgressIndicator(color: Color(0xFF6366F1))),
                            );
                          }

                          final rows = snapshot.data ?? [];

                          // Enforce visibility + category & search filter
                          final filteredRows = rows.where((data) {
                            final docId = (data['id'] ?? '').toString();
                            final creatorId = (data['creator_id'] ?? '').toString();
                            final attendeeIds = data['attendee_ids'];
                            final bool isPublic = data['is_public'] == true;
                            final bool isOwner = user != null && creatorId == user.id;
                            final bool isAttendee = user != null && attendeeIds is List && attendeeIds.contains(user.id);
                            final bool hasRequest = myJoinedEventIds.contains(docId);

                            if (!isPublic && !isOwner && !isAttendee && !hasRequest) {
                              return false;
                            }

                            final type = (data['type'] ?? 'Other').toString();
                            final title = (data['title'] ?? '').toString().toLowerCase();
                            final loc = (data['location'] ?? '').toString().toLowerCase();
                            final host = (data['creator_name'] ?? '').toString().toLowerCase();
                            final desc = (data['description'] ?? '').toString().toLowerCase();

                            bool matchesCategory = _selectedCategoryFilter == 'All' || type.toLowerCase() == _selectedCategoryFilter.toLowerCase();
                            bool matchesSearch = _searchQuery.isEmpty ||
                                title.contains(_searchQuery) ||
                                loc.contains(_searchQuery) ||
                                host.contains(_searchQuery) ||
                                type.toLowerCase().contains(_searchQuery) ||
                                desc.contains(_searchQuery);

                            return matchesCategory && matchesSearch;
                          }).toList();

                      // Sort locally by created_at descending
                      filteredRows.sort((a, b) {
                        final aT = SupabaseService.parseTimestamp(a['created_at']);
                        final bT = SupabaseService.parseTimestamp(b['created_at']);
                        if (aT == null || bT == null) return 0;
                        return bT.compareTo(aT);
                      });

                      final publicRows = filteredRows.where((d) => d['is_public'] == true).toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (filteredRows.isEmpty)
                            SizedBox(
                              height: 220,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.event_busy_rounded, size: 46, color: Colors.white.withOpacity(0.2)),
                                    const SizedBox(height: 12),
                                    Text(
                                      _selectedCategoryFilter == 'All'
                                          ? "No upcoming events found."
                                          : "No events under '$_selectedCategoryFilter'.",
                                      style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 14, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else ...[
                            NotificationListener<ScrollNotification>(
                              onNotification: (notification) => true,
                              child: SizedBox(
                                height: 255,
                                child: PageView.builder(
                                  controller: _pageController,
                                  physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
                                  onPageChanged: (index) => setState(() => _currentPage = index),
                                  itemCount: filteredRows.length,
                                  itemBuilder: (context, index) {
                                    final docData = filteredRows[index];
                                    final isFocused = _currentPage == index;
                                    final type = (docData['type'] ?? 'Other').toString();
                                    final colors = EventCardHelper.colorsForType(type);
                                    final icon = EventCardHelper.iconForType(type);
                                    final title = docData['title'] ?? 'Untitled Event';
                                    final date = (docData['date'] ?? '').toString();
                                    final location = (docData['location'] ?? '').toString();
                                    final statusStr = (docData['status'] ?? 'Active').toString();
                                    final bool isPaused = statusStr.toLowerCase() == 'paused';
                                    final bool isPublic = docData['is_public'] == true;
                                    final int guestCount = (docData['guests'] as num?)?.toInt() ?? 0;
                                    final String hostDisplay = EventCardHelper.hostNameFrom(docData);
                                    final String priceLabel = EventCardHelper.priceLabelFrom(docData);
                                    final itemMap = EventCardHelper.toItemMap(docData, user?.id);

                                    return AnimatedContainer(
                                      duration: const Duration(milliseconds: 380),
                                      curve: Curves.easeOutCubic,
                                      margin: EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: isFocused ? 4 : 14,
                                      ),
                                      child: GestureDetector(
                                        onTap: () {
                                          showModalBottomSheet(
                                            context: context,
                                            isScrollControlled: true,
                                            useSafeArea: true,
                                            backgroundColor: Colors.transparent,
                                            builder: (_) => EventDetailSheet(item: itemMap),
                                          );
                                        },
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(28),
                                            gradient: LinearGradient(
                                              colors: [colors[0], colors[1]],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withOpacity(isFocused ? 0.32 : 0.14),
                                              width: 1.4,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: colors[0].withOpacity(isFocused ? 0.36 : 0.14),
                                                blurRadius: isFocused ? 22 : 10,
                                                offset: const Offset(0, 10),
                                              ),
                                            ],
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(28),
                                            child: Stack(
                                              children: [
                                                // Subtle orbs
                                                Positioned(
                                                  right: -28,
                                                  top: -28,
                                                  child: Container(
                                                    width: 120,
                                                    height: 120,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: Colors.white.withOpacity(0.12),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  left: -30,
                                                  bottom: -30,
                                                  child: Container(
                                                    width: 95,
                                                    height: 95,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: Colors.white.withOpacity(0.08),
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  right: 16,
                                                  top: 66,
                                                  child: Opacity(
                                                    opacity: 0.12,
                                                    child: Icon(icon, size: 74, color: Colors.white),
                                                  ),
                                                ),

                                                // Frosted bottom gradient
                                                Positioned(
                                                  bottom: 0,
                                                  left: 0,
                                                  right: 0,
                                                  child: Container(
                                                    height: 115,
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        begin: Alignment.bottomCenter,
                                                        end: Alignment.topCenter,
                                                        colors: [
                                                          Colors.black.withOpacity(0.62),
                                                          Colors.transparent,
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),

                                                Padding(
                                                  padding: const EdgeInsets.all(18.0),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      // Top Row: Category + Price + Status
                                                      Row(
                                                        children: [
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                                            decoration: BoxDecoration(
                                                              color: Colors.black.withOpacity(0.28),
                                                              borderRadius: BorderRadius.circular(14),
                                                              border: Border.all(color: Colors.white.withOpacity(0.2)),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize: MainAxisSize.min,
                                                              children: [
                                                                Icon(icon, color: Colors.white, size: 12),
                                                                const SizedBox(width: 5),
                                                                Text(
                                                                  type.toUpperCase(),
                                                                  style: const TextStyle(
                                                                    color: Colors.white,
                                                                    fontSize: 10,
                                                                    fontWeight: FontWeight.w800,
                                                                    letterSpacing: 0.8,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                          const SizedBox(width: 6),
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                                            decoration: BoxDecoration(
                                                              color: Colors.black.withOpacity(0.32),
                                                              borderRadius: BorderRadius.circular(14),
                                                              border: Border.all(color: Colors.white.withOpacity(0.18)),
                                                            ),
                                                            child: Text(
                                                              priceLabel,
                                                              style: const TextStyle(
                                                                color: Colors.white,
                                                                fontSize: 10,
                                                                fontWeight: FontWeight.w900,
                                                              ),
                                                            ),
                                                          ),
                                                          const Spacer(),
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                                            decoration: BoxDecoration(
                                                              color: Colors.black.withOpacity(0.32),
                                                              borderRadius: BorderRadius.circular(14),
                                                            ),
                                                            child: Icon(
                                                              isPublic ? Icons.public_rounded : Icons.lock_rounded,
                                                              color: Colors.white,
                                                              size: 12,
                                                            ),
                                                          ),
                                                          const SizedBox(width: 5),
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                                                            decoration: BoxDecoration(
                                                              color: isPaused
                                                                  ? Colors.orange.withOpacity(0.9)
                                                                  : Colors.green.shade600.withOpacity(0.92),
                                                              borderRadius: BorderRadius.circular(14),
                                                            ),
                                                            child: Row(
                                                              mainAxisSize: MainAxisSize.min,
                                                              children: [
                                                                Container(
                                                                  width: 5,
                                                                  height: 5,
                                                                  decoration: const BoxDecoration(
                                                                    color: Colors.white,
                                                                    shape: BoxShape.circle,
                                                                  ),
                                                                ),
                                                                const SizedBox(width: 4),
                                                                Text(
                                                                  isPaused ? "PAUSED" : "LIVE",
                                                                  style: const TextStyle(
                                                                    color: Colors.white,
                                                                    fontWeight: FontWeight.w900,
                                                                    fontSize: 9.5,
                                                                    letterSpacing: 0.6,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ],
                                                      ),

                                                      const Spacer(),

                                                      // Title
                                                      Text(
                                                        title,
                                                        style: const TextStyle(
                                                          fontSize: 20,
                                                          fontWeight: FontWeight.w900,
                                                          color: Colors.white,
                                                          height: 1.15,
                                                          letterSpacing: -0.4,
                                                          shadows: [
                                                            Shadow(color: Colors.black45, blurRadius: 6),
                                                          ],
                                                        ),
                                                        maxLines: 2,
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                      const SizedBox(height: 8),

                                                      // Date & Location
                                                      Row(
                                                        children: [
                                                          if (date.isNotEmpty) ...[
                                                            const Icon(Icons.calendar_month_rounded, size: 12, color: Colors.white70),
                                                            const SizedBox(width: 4),
                                                            Text(
                                                              date,
                                                              style: const TextStyle(
                                                                color: Colors.white70,
                                                                fontSize: 11.5,
                                                                fontWeight: FontWeight.w600,
                                                              ),
                                                            ),
                                                          ],
                                                          if (date.isNotEmpty && location.isNotEmpty)
                                                            Padding(
                                                              padding: const EdgeInsets.symmetric(horizontal: 6),
                                                              child: Container(
                                                                width: 3.5,
                                                                height: 3.5,
                                                                decoration: BoxDecoration(
                                                                  color: Colors.white.withOpacity(0.45),
                                                                  shape: BoxShape.circle,
                                                                ),
                                                              ),
                                                            ),
                                                          if (location.isNotEmpty) ...[
                                                            const Icon(Icons.location_on_rounded, size: 12, color: Colors.white70),
                                                            const SizedBox(width: 3),
                                                            Expanded(
                                                              child: Text(
                                                                location,
                                                                style: const TextStyle(
                                                                  color: Colors.white70,
                                                                  fontSize: 11.5,
                                                                  fontWeight: FontWeight.w600,
                                                                ),
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                      const SizedBox(height: 10),

                                                      // Host & Guest Count
                                                      Row(
                                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                        children: [
                                                          Flexible(
                                                            child: Row(
                                                              mainAxisSize: MainAxisSize.min,
                                                              children: [
                                                                const Icon(Icons.verified_rounded, color: Colors.amberAccent, size: 13),
                                                                const SizedBox(width: 5),
                                                                Flexible(
                                                                  child: Text(
                                                                    hostDisplay,
                                                                    style: TextStyle(
                                                                      color: Colors.white.withOpacity(0.92),
                                                                      fontSize: 11.5,
                                                                      fontWeight: FontWeight.w700,
                                                                    ),
                                                                    maxLines: 1,
                                                                    overflow: TextOverflow.ellipsis,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                          if (itemMap['isMine'] == true)
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                                              decoration: BoxDecoration(
                                                                color: Colors.black.withOpacity(0.32),
                                                                borderRadius: BorderRadius.circular(12),
                                                                border: Border.all(color: Colors.white.withOpacity(0.18)),
                                                              ),
                                                              child: Row(
                                                                children: [
                                                                  const Icon(Icons.people_alt_rounded, color: Colors.white, size: 12),
                                                                  const SizedBox(width: 4),
                                                                  Text(
                                                                    "$guestCount Going",
                                                                    style: const TextStyle(
                                                                      color: Colors.white,
                                                                      fontWeight: FontWeight.bold,
                                                                      fontSize: 10.5,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),

                            const SizedBox(height: 12),

                            // Indicator dots
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(filteredRows.length, (dotIndex) {
                                final isCurrent = _currentPage == dotIndex;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  width: isCurrent ? 24 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    gradient: isCurrent
                                        ? const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF00C9FF)])
                                        : null,
                                    color: isCurrent ? null : Colors.white.withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: isCurrent
                                        ? [BoxShadow(color: const Color(0xFF6366F1).withOpacity(0.6), blurRadius: 8)]
                                        : [],
                                  ),
                                );
                              }),
                            ),
                          ],

                          const SizedBox(height: 28),

                          // ── Public Events Discovery Section ─────────────────────
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.public_rounded, color: Color(0xFF00C9FF), size: 22),
                                    const SizedBox(width: 8),
                                    const Text(
                                      "Public Events",
                                      style: TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF00C9FF).withOpacity(0.16),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        "${publicRows.length}",
                                        style: const TextStyle(
                                          color: Color(0xFF00C9FF),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                GestureDetector(
                                  onTap: () {
                                    if (widget.onSeeAllPublicEvents != null) {
                                      widget.onSeeAllPublicEvents!();
                                    } else {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const PublicEventsScreen(showBackButton: true),
                                        ),
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.06),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          "See All",
                                          style: TextStyle(
                                            color: Color(0xFF00C9FF),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        SizedBox(width: 4),
                                        Icon(Icons.arrow_forward_rounded, color: Color(0xFF00C9FF), size: 14),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          if (publicRows.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24.0),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.03),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                                ),
                                child: Column(
                                  children: [
                                    Icon(Icons.public_off_rounded, color: Colors.white.withOpacity(0.25), size: 36),
                                    const SizedBox(height: 10),
                                    Text(
                                      _searchQuery.isNotEmpty
                                          ? "No public events matched '$_searchQuery'."
                                          : "No public events available right now.",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 13.5),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(horizontal: 24.0),
                              itemCount: publicRows.length,
                              itemBuilder: (context, idx) {
                                final pubData = publicRows[idx];
                                return PublicEventCard(
                                  docData: pubData,
                                  onTap: () {
                                    final itemMap = EventCardHelper.toItemMap(pubData, user?.id);
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      useSafeArea: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => EventDetailSheet(item: itemMap),
                                    );
                                  },
                                );
                              },
                            ),
                        ],
                      );
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 50),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _greetingText() {
    final hour = DateTime.now().hour;
    if (hour < 12) return "Good Morning,";
    if (hour < 17) return "Good Afternoon,";
    return "Good Evening,";
  }

  String _firstName(User user) {
    final metaName = (user.userMetadata?['display_name'] ?? '').toString().trim();
    if (metaName.isNotEmpty) {
      return metaName.split(' ').first;
    }
    if (user.email != null && user.email!.contains('@')) {
      return user.email!.split('@').first;
    }
    return "User";
  }
}
