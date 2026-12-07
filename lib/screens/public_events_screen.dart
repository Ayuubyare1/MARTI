import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/supabase_service.dart';
import '../widgets/public_event_card.dart';
import 'event_detail_sheet.dart';
import 'scanner_screen.dart';

/// Dedicated screen displaying all public events with live search and category filtering.
class PublicEventsScreen extends StatefulWidget {
  final bool showBackButton;

  const PublicEventsScreen({super.key, this.showBackButton = false});

  @override
  State<PublicEventsScreen> createState() => _PublicEventsScreenState();
}

class _PublicEventsScreenState extends State<PublicEventsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  void dispose() {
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
          // Ambient Glows
          Positioned(
            top: -80,
            right: -60,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF00C9FF).withOpacity(0.12),
              ),
            ),
          ),
          Positioned(
            bottom: 120,
            left: -80,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF6366F1).withOpacity(0.10),
              ),
            ),
          ),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: Container(color: Colors.transparent),
            ),
          ),

          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
                  child: Row(
                    children: [
                      if (widget.showBackButton) ...[
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            margin: const EdgeInsets.only(right: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.06),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white.withOpacity(0.12)),
                            ),
                            child: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.public_rounded, color: Color(0xFF00C9FF), size: 24),
                                SizedBox(width: 8),
                                Text(
                                  "Public Events",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 2),
                            Text(
                              "Discover open events and get public access codes",
                              style: TextStyle(color: Colors.white54, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ScannerScreen(scanAttempts: 0)),
                          );
                        },
                        child: Container(
                          height: 46,
                          width: 46,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6366F1), Color(0xFF00C9FF)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00C9FF).withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 22),
                        ),
                      ),
                    ],
                  ),
                ),

                // Dedicated Search Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  child: Container(
                    height: 52,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withOpacity(0.12)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        Icon(Icons.search_rounded, color: Colors.white.withOpacity(0.55), size: 21),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                            decoration: InputDecoration(
                              hintText: "Search public events by title, host, location...",
                              hintStyle: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 13.5),
                              border: InputBorder.none,
                            ),
                            onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear_rounded, color: Colors.white70, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                      ],
                    ),
                  ),
                ),

                // Category Filter Pills
                SizedBox(
                  height: 42,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    itemCount: EventCardHelper.categories.length,
                    itemBuilder: (context, index) {
                      final cat = EventCardHelper.categories[index];
                      final String name = cat['name'];
                      final IconData catIcon = cat['icon'];
                      final Color catColor = cat['color'];
                      final bool isSelected = _selectedCategory == name;

                      return GestureDetector(
                        onTap: () => setState(() => _selectedCategory = name),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.only(right: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: isSelected ? catColor.withOpacity(0.24) : Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected ? catColor : Colors.white.withOpacity(0.1),
                              width: isSelected ? 1.4 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(catIcon, color: isSelected ? catColor : Colors.white.withOpacity(0.7), size: 16),
                              const SizedBox(width: 6),
                              Text(
                                name,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : Colors.white.withOpacity(0.7),
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 14),

                // Live Public Events List
                Expanded(
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: Supabase.instance.client
                        .from('events')
                        .stream(primaryKey: ['id'])
                        .eq('is_public', true),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: Color(0xFF00C9FF)),
                        );
                      }

                      final rows = snapshot.data ?? [];
                      final filtered = rows.where((data) {
                        final type = (data['type'] ?? 'Other').toString();
                        final title = (data['title'] ?? '').toString().toLowerCase();
                        final loc = (data['location'] ?? '').toString().toLowerCase();
                        final host = (data['creator_name'] ?? '').toString().toLowerCase();
                        final desc = (data['description'] ?? '').toString().toLowerCase();

                        final matchesCat = _selectedCategory == 'All' ||
                            type.toLowerCase() == _selectedCategory.toLowerCase();
                        final matchesSearch = _searchQuery.isEmpty ||
                            title.contains(_searchQuery) ||
                            loc.contains(_searchQuery) ||
                            host.contains(_searchQuery) ||
                            type.toLowerCase().contains(_searchQuery) ||
                            desc.contains(_searchQuery);

                        return matchesCat && matchesSearch;
                      }).toList();

                      filtered.sort((a, b) {
                        final aT = SupabaseService.parseTimestamp(a['created_at']);
                        final bT = SupabaseService.parseTimestamp(b['created_at']);
                        if (aT == null || bT == null) return 0;
                        return bT.compareTo(aT);
                      });

                      if (filtered.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.public_off_rounded, size: 58, color: Colors.white.withOpacity(0.2)),
                                const SizedBox(height: 14),
                                Text(
                                  _searchQuery.isNotEmpty
                                      ? "No public events matched '$_searchQuery'."
                                      : (_selectedCategory == 'All'
                                          ? "No public events available right now."
                                          : "No public events under '$_selectedCategory'."),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 15),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                        physics: const BouncingScrollPhysics(),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final docData = filtered[index];
                          return PublicEventCard(
                            docData: docData,
                            onTap: () {
                              final itemMap = EventCardHelper.toItemMap(docData, user?.id);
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
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
