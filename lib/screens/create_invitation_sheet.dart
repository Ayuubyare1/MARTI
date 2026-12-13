import 'dart:ui';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import '../widgets/top_banner.dart';

class CreateInvitationSheet extends StatefulWidget {
  final Map<String, dynamic>? eventData; // null = create, non-null = edit
  const CreateInvitationSheet({super.key, this.eventData});

  @override
  State<CreateInvitationSheet> createState() => _CreateInvitationSheetState();
}

class _CreateInvitationSheetState extends State<CreateInvitationSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isLoading = false;

  bool _requiresApproval = false;
  bool _allowRefund = false;
  bool _isPublic = false; // false = Private (invite/code only), true = Public (visible to everyone)
  bool _vipPublic = false;
  bool _regularPublic = true;
  bool _privatePublic = false;
  
  final List<String> _categories = ['Wedding', 'Birthdays', 'Graduation', 'Business', 'Dinner', 'Party', 'Other'];
  String _selectedCategory = 'Wedding';

  // Private code referral settings (default OFF)
  bool _allowReferral = false;
  int _referralLimit = 0;
  bool _isCustomLimit = false;
  final TextEditingController _customLimitController = TextEditingController();
  final List<int> _referralOptions = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

  late String _vipCode;
  late String _regularCode;
  late String _privateCode;

  // Code Active / Inactive (ON / OFF) toggles
  bool _vipEnabled = true;
  bool _regularEnabled = true;
  bool _privateEnabled = true;

  // Who Can Access ('who_get' = anyone with code, 'who_invited' = only invited by owner)
  String _vipAccessMode = 'who_get';
  String _regularAccessMode = 'who_get';
  String _privateAccessMode = 'who_get';

  // Guest Limit settings
  bool _hasGuestLimit = false; // false = Unlimited (No limit), true = Limited
  String _guestLimitType = 'overall'; // 'overall' (Total limit) or 'per_code' (Per-tier limit)
  final TextEditingController _overallLimitController = TextEditingController();
  final TextEditingController _vipLimitController = TextEditingController();
  final TextEditingController _regularLimitController = TextEditingController();
  final TextEditingController _privateLimitController = TextEditingController();

  // Paid event settings
  bool _isPaidEvent = false;
  String _pricingType = 'single'; // 'single' (Hal Qiime Guud) or 'custom' (Qiime Gaar ah mid kasta)
  final TextEditingController _generalPriceController = TextEditingController();
  final TextEditingController _vipPriceController = TextEditingController();
  final TextEditingController _regularPriceController = TextEditingController();
  final TextEditingController _privatePriceController = TextEditingController();

  @override
  void initState() {
    super.initState();

    // If editing, pre-fill all fields with existing event data
    final data = widget.eventData;
    if (data != null) {
      // ── EDIT MODE: load existing codes from Firestore — never regenerate ──
      _vipCode = (data['vipCode'] ?? '').toString().isNotEmpty
          ? data['vipCode']
          : _generateCode();
      _regularCode = (data['regularCode'] ?? '').toString().isNotEmpty
          ? data['regularCode']
          : _generateCode();
      _privateCode = (data['privateCode'] ?? '').toString().isNotEmpty
          ? data['privateCode']
          : _generateCode();

      // Code Active/Inactive states
      _vipEnabled = data['vipEnabled'] ?? true;
      _regularEnabled = data['regularEnabled'] ?? true;
      _privateEnabled = data['privateEnabled'] ?? true;

      // Who Can Access modes
      _vipAccessMode = (data['vipAccessMode'] ?? 'who_get').toString();
      _regularAccessMode = (data['regularAccessMode'] ?? 'who_get').toString();
      _privateAccessMode = (data['privateAccessMode'] ?? 'who_get').toString();

      // Guest Limit settings
      _hasGuestLimit = data['hasGuestLimit'] ?? false;
      _guestLimitType = (data['guestLimitType'] ?? 'overall').toString();
      _overallLimitController.text = data['maxGuests'] != null ? data['maxGuests'].toString() : '';
      _vipLimitController.text = data['vipLimit'] != null ? data['vipLimit'].toString() : '';
      _regularLimitController.text = data['regularLimit'] != null ? data['regularLimit'].toString() : '';
      _privateLimitController.text = data['privateLimit'] != null ? data['privateLimit'].toString() : '';

      _titleController.text = data['title'] ?? '';
      _locationController.text = data['location'] ?? '';
      _descriptionController.text = data['description'] ?? '';
      _isPublic = data['isPublic'] ?? false;
      _vipPublic = data['vipPublic'] ?? false;
      _regularPublic = data['regularPublic'] ?? true;
      _privatePublic = data['privatePublic'] ?? false;
      _requiresApproval = data['requiresApproval'] ?? false;
      _allowRefund = data['allowRefund'] ?? false;
      _allowReferral = data['allowReferral'] ?? false;
      if (!_allowReferral) {
        _referralLimit = 0;
        _isCustomLimit = false;
      } else {
        _referralLimit = data['referralLimit'] ?? 2;
        if (!_referralOptions.contains(_referralLimit)) {
          _isCustomLimit = true;
          _customLimitController.text = _referralLimit.toString();
        } else {
          _isCustomLimit = false;
        }
      }

      // Paid event settings
      _isPaidEvent = data['isPaid'] ?? false;
      _pricingType = (data['pricingType'] ?? 'single').toString();
      _generalPriceController.text = (data['generalPrice'] ?? data['price'] ?? '').toString();
      _vipPriceController.text = (data['vipPrice'] ?? '').toString();
      _regularPriceController.text = (data['regularPrice'] ?? '').toString();
      _privatePriceController.text = (data['privatePrice'] ?? '').toString();

      // Category
      final type = data['type'] ?? 'Wedding';
      if (_categories.contains(type)) _selectedCategory = type;

      // Parse date e.g. "Oct 24, 2026"
      try {
        _selectedDate = DateFormat('MMM dd, yyyy').parse(data['date'] ?? '');
      } catch (_) {}

      // Parse time e.g. "6:30 PM"
      try {
        final timeParts = (data['time'] ?? '').split(':');
        if (timeParts.length >= 2) {
          final hourStr = timeParts[0].trim();
          final rest = timeParts[1].trim(); // e.g. "30 PM"
          final restParts = rest.split(' ');
          int hour = int.tryParse(hourStr) ?? 0;
          int minute = int.tryParse(restParts[0]) ?? 0;
          final isPm = rest.toLowerCase().contains('pm');
          if (isPm && hour != 12) hour += 12;
          if (!isPm && hour == 12) hour = 0;
          _selectedTime = TimeOfDay(hour: hour, minute: minute);
        }
      } catch (_) {}
    } else {
      // ── CREATE MODE: generate fresh random codes ──
      _vipCode = _generateCode();
      _regularCode = _generateCode();
      _privateCode = _generateCode();
    }
  }

  @override
  void dispose() {
    _customLimitController.dispose();
    _titleController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    _generalPriceController.dispose();
    _vipPriceController.dispose();
    _regularPriceController.dispose();
    _privatePriceController.dispose();
    _overallLimitController.dispose();
    _vipLimitController.dispose();
    _regularLimitController.dispose();
    _privateLimitController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF6366F1),
              onPrimary: Colors.white,
              surface: Color(0xFF16161D),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _selectTime(BuildContext context) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF6366F1),
              onPrimary: Colors.white,
              surface: Color(0xFF16161D),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  Future<void> _createEvent() async {
    if (_titleController.text.isEmpty || 
        _locationController.text.isEmpty ||
        _selectedDate == null ||
        _selectedTime == null) {
      TopBanner.show(
        context,
        title: "Required Fields",
        message: "Please fill in all required fields.",
        icon: Icons.warning_amber_rounded,
        color: Colors.amber,
      );
      return;
    }

    // Validation: At least one code must be active
    if (!_vipEnabled && !_regularEnabled && !_privateEnabled) {
      TopBanner.show(
        context,
        title: "Active Code Required",
        message: "Please keep at least one access code (VIP, Regular, or Private) turned on so guests can join.",
        icon: Icons.vpn_key_off_rounded,
        color: Colors.amber,
      );
      return;
    }

    // Guest limit validation if enabled
    if (_hasGuestLimit) {
      if (_guestLimitType == 'overall') {
        final parsed = int.tryParse(_overallLimitController.text.trim());
        if (parsed == null || parsed <= 0) {
          TopBanner.show(
            context,
            title: "Guest Limit Required",
            message: "Please enter a valid overall guest capacity limit.",
            icon: Icons.people_outline_rounded,
            color: Colors.amber,
          );
          return;
        }
      } else if (_guestLimitType == 'per_code') {
        if (_vipEnabled && (int.tryParse(_vipLimitController.text.trim()) ?? 0) <= 0) {
          TopBanner.show(
            context,
            title: "Limit Required",
            message: "Please enter a guest limit for the VIP Code.",
            icon: Icons.people_outline_rounded,
            color: Colors.amber,
          );
          return;
        }
        if (_regularEnabled && (int.tryParse(_regularLimitController.text.trim()) ?? 0) <= 0) {
          TopBanner.show(
            context,
            title: "Limit Required",
            message: "Please enter a guest limit for the Regular Code.",
            icon: Icons.people_outline_rounded,
            color: Colors.amber,
          );
          return;
        }
        if (_privateEnabled && (int.tryParse(_privateLimitController.text.trim()) ?? 0) <= 0) {
          TopBanner.show(
            context,
            title: "Limit Required",
            message: "Please enter a guest limit for the Private Code.",
            icon: Icons.people_outline_rounded,
            color: Colors.amber,
          );
          return;
        }
      }
    }

    // Pricing validation if paid event is enabled
    if (_isPaidEvent) {
      if (_pricingType == 'single' && _generalPriceController.text.trim().isEmpty) {
        TopBanner.show(
          context,
          title: "Price Required",
          message: "Please enter the general ticket price for this event.",
          icon: Icons.payments_rounded,
          color: Colors.amber,
        );
        return;
      } else if (_pricingType == 'custom') {
        if ((_vipEnabled && _vipPriceController.text.trim().isEmpty) ||
            (_regularEnabled && _regularPriceController.text.trim().isEmpty) ||
            (_privateEnabled && _privatePriceController.text.trim().isEmpty)) {
          TopBanner.show(
            context,
            title: "Prices Required",
            message: "Please enter a ticket price for all active access codes.",
            icon: Icons.payments_rounded,
            color: Colors.amber,
          );
          return;
        }
      }
    }

    setState(() { _isLoading = true; });

    try {
      final user = SupabaseService.instance.currentUser;
      if (user == null) throw Exception("Not authenticated");

      final String dateStr = DateFormat('MMM dd, yyyy').format(_selectedDate!);
      final String timeStr = _selectedTime!.format(context);
      final bool isEditing = widget.eventData != null && widget.eventData!['id'] != null;

      final String singlePrice = _generalPriceController.text.trim();
      final String vipPrice = _pricingType == 'custom' ? _vipPriceController.text.trim() : singlePrice;
      final String regularPrice = _pricingType == 'custom' ? _regularPriceController.text.trim() : singlePrice;
      final String privatePrice = _pricingType == 'custom' ? _privatePriceController.text.trim() : singlePrice;
      final String generalPrice = _pricingType == 'single' ? singlePrice : '';
      final String displayPrice = _isPaidEvent ? (_pricingType == 'single' ? singlePrice : regularPrice) : '0';

      final int? overallLimit = _hasGuestLimit && _guestLimitType == 'overall'
          ? int.tryParse(_overallLimitController.text.trim())
          : null;
      final int? vipLimit = _hasGuestLimit && _guestLimitType == 'per_code' && _vipEnabled
          ? int.tryParse(_vipLimitController.text.trim())
          : null;
      final int? regularLimit = _hasGuestLimit && _guestLimitType == 'per_code' && _regularEnabled
          ? int.tryParse(_regularLimitController.text.trim())
          : null;
      final int? privateLimit = _hasGuestLimit && _guestLimitType == 'per_code' && _privateEnabled
          ? int.tryParse(_privateLimitController.text.trim())
          : null;

      if (isEditing) {
        // ── UPDATE existing event ──────────────────────────────────
        await SupabaseService.instance.client
            .from('events')
            .update({
          'title': _titleController.text.trim(),
          'type': _selectedCategory,
          'date': dateStr,
          'time': timeStr,
          'location': _locationController.text.trim(),
          'description': _descriptionController.text.trim(),
          'is_public': _isPublic,
          'vip_public': _isPublic && _vipEnabled && _vipPublic,
          'regular_public': _isPublic && _regularEnabled && _regularPublic,
          'private_public': _isPublic && _privateEnabled && _privatePublic,
          'requires_approval': _requiresApproval,
          'allow_refund': _isPaidEvent && _allowRefund,
          'allow_referral': _allowReferral,
          'referral_limit': _allowReferral ? _referralLimit : 0,
          'vip_enabled': _vipEnabled,
          'regular_enabled': _regularEnabled,
          'private_enabled': _privateEnabled,
          'vip_access_mode': _vipAccessMode,
          'regular_access_mode': _regularAccessMode,
          'private_access_mode': _privateAccessMode,
          'has_guest_limit': _hasGuestLimit,
          'guest_limit_type': _guestLimitType,
          'max_guests': overallLimit,
          'vip_limit': vipLimit,
          'regular_limit': regularLimit,
          'private_limit': privateLimit,
          'is_paid': _isPaidEvent,
          'pricing_type': _pricingType,
          'price': displayPrice,
          'general_price': _isPaidEvent ? generalPrice : '0',
          'vip_price': _isPaidEvent ? vipPrice : '0',
          'regular_price': _isPaidEvent ? regularPrice : '0',
          'private_price': _isPaidEvent ? privatePrice : '0',
        }).eq('id', widget.eventData!['id']);
        try {
          await SupabaseService.instance.client.rpc(
            'clear_event_12h_reminders',
            params: {'p_event_id': widget.eventData!['id']},
          );
        } catch (_) {}
        NotificationService.instance.syncEventRemindersAndSchedule();
        if (mounted) {
          Navigator.pop(context);
          TopBanner.show(
            context,
            title: "Event Updated",
            message: "Event updated successfully!",
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF00C9FF),
          );
        }
      } else {
        // ── CREATE new event ──────────────────────────────────────
        final String creatorDisplayName = await SupabaseService.instance.getDisplayName(user.id);

        await SupabaseService.instance.client.from('events').insert({
          'title': _titleController.text.trim(),
          'type': _selectedCategory,
          'date': dateStr,
          'time': timeStr,
          'location': _locationController.text.trim(),
          'description': _descriptionController.text.trim(),
          'is_public': _isPublic,
          'vip_public': _isPublic && _vipEnabled && _vipPublic,
          'regular_public': _isPublic && _regularEnabled && _regularPublic,
          'private_public': _isPublic && _privateEnabled && _privatePublic,
          'requires_approval': _requiresApproval,
          'allow_refund': _isPaidEvent && _allowRefund,
          'allow_referral': _allowReferral,
          'referral_limit': _allowReferral ? _referralLimit : 0,
          'vip_enabled': _vipEnabled,
          'regular_enabled': _regularEnabled,
          'private_enabled': _privateEnabled,
          'vip_access_mode': _vipAccessMode,
          'regular_access_mode': _regularAccessMode,
          'private_access_mode': _privateAccessMode,
          'has_guest_limit': _hasGuestLimit,
          'guest_limit_type': _guestLimitType,
          'max_guests': overallLimit,
          'vip_limit': vipLimit,
          'regular_limit': regularLimit,
          'private_limit': privateLimit,
          'vip_guests_count': 0,
          'regular_guests_count': 0,
          'private_guests_count': 0,
          'is_paid': _isPaidEvent,
          'pricing_type': _pricingType,
          'price': displayPrice,
          'general_price': _isPaidEvent ? generalPrice : '0',
          'vip_price': _isPaidEvent ? vipPrice : '0',
          'regular_price': _isPaidEvent ? regularPrice : '0',
          'private_price': _isPaidEvent ? privatePrice : '0',
          'vip_code': _vipCode,
          'regular_code': _regularCode,
          'private_code': _privateCode,
          'creator_id': user.id,
          'creator_email': user.email ?? '',
          'creator_name': creatorDisplayName,
          'status': 'Upcoming',
          'guests': 0,
        });
        NotificationService.instance.syncEventRemindersAndSchedule();
        if (mounted) {
          Navigator.pop(context);
          TopBanner.show(
            context,
            title: "Event Created",
            message: "New event created successfully!",
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF6366F1),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        TopBanner.show(
          context,
          title: "Error",
          message: "Error: $e",
          icon: Icons.error_outline_rounded,
          color: Colors.redAccent,
        );
      }
    } finally {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  String _generateCode() {
    final random = Random();
    String digits = (random.nextInt(900000) + 100000).toString();
    String letter = String.fromCharCode(random.nextInt(26) + 65);
    List<String> specials = ['!', '@', '#', '\$', '%', '&', '*'];
    String special = specials[random.nextInt(specials.length)];
    return '$digits$letter$special';
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label Copied: $text'),
        backgroundColor: const Color(0xFF6366F1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.92,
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
            const SizedBox(height: 20),
            Text(
              widget.eventData != null ? "Edit Event" : "Create New Invitation",
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTextField("Event Title", Icons.title, controller: _titleController),
                    const SizedBox(height: 16),
                    _buildCategorySelection(),
                    const SizedBox(height: 16),
                    _buildDateTimePicker(),
                    const SizedBox(height: 16),
                    _buildTextField("Location", Icons.location_on, controller: _locationController),
                    const SizedBox(height: 16),
                    _buildTextField("Description", Icons.description, maxLines: 3, controller: _descriptionController),
                    const SizedBox(height: 24),

                    // Visibility Selector (Public / Private)
                    _buildVisibilitySection(),
                    const SizedBox(height: 20),

                    // Approval Switch
                    _buildToggleCard(
                      title: "Require Approval",
                      subtitle: _requiresApproval
                          ? "Guests must request to attend."
                          : "Guests are automatically accepted.",
                      icon: Icons.verified_user_rounded,
                      iconColor: const Color(0xFF6366F1),
                      value: _requiresApproval,
                      onChanged: (val) => setState(() => _requiresApproval = val),
                    ),
                    const SizedBox(height: 20),

                    // Event Pricing Section (Paid Event)
                    _buildPricingSection(),
                    const SizedBox(height: 20),

                    // Guest Limit Section
                    _buildGuestLimitSection(),
                    const SizedBox(height: 32),

                    // Access Codes
                    Text(
                      widget.eventData != null
                          ? "Your Event Codes"
                          : "Generated Access Codes",
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.eventData != null
                          ? "Toggle each code ON or OFF as needed. Disabled codes cannot be used by guests to join."
                          : "Share these codes with your guests so they can access the event. You can turn individual codes ON/OFF anytime.",
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 16),

                    _buildCodeRow(
                      "VIP Code", 
                      _vipCode, 
                      const Color(0xFFFDBB2D),
                      isEnabled: _vipEnabled,
                      onToggle: (val) {
                        if (!val && !_regularEnabled && !_privateEnabled) {
                          TopBanner.show(
                            context,
                            title: "Action Not Allowed",
                            message: "At least one access code must remain active.",
                            icon: Icons.warning_amber_rounded,
                            color: Colors.amber,
                          );
                          return;
                        }
                        setState(() {
                          _vipEnabled = val;
                          if (!val && _isPublic) {
                            _vipPublic = false;
                            _ensureAtLeastOnePublicCode();
                          }
                        });
                      },
                      accessMode: _vipAccessMode,
                      onAccessModeChanged: (val) => setState(() => _vipAccessMode = val),
                      price: _isPaidEvent 
                          ? (_pricingType == 'custom' ? _vipPriceController.text : _generalPriceController.text) 
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _buildCodeRow(
                      "Regular Code", 
                      _regularCode, 
                      const Color(0xFF00C9FF),
                      isEnabled: _regularEnabled,
                      onToggle: (val) {
                        if (!val && !_vipEnabled && !_privateEnabled) {
                          TopBanner.show(
                            context,
                            title: "Action Not Allowed",
                            message: "At least one access code must remain active.",
                            icon: Icons.warning_amber_rounded,
                            color: Colors.amber,
                          );
                          return;
                        }
                        setState(() {
                          _regularEnabled = val;
                          if (!val && _isPublic) {
                            _regularPublic = false;
                            _ensureAtLeastOnePublicCode();
                          }
                        });
                      },
                      accessMode: _regularAccessMode,
                      onAccessModeChanged: (val) => setState(() => _regularAccessMode = val),
                      price: _isPaidEvent 
                          ? (_pricingType == 'custom' ? _regularPriceController.text : _generalPriceController.text) 
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _buildPrivateCodeCard(),

                    const SizedBox(height: 40),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 60,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _createEvent,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          elevation: 10,
                          shadowColor: const Color(0xFF6366F1).withOpacity(0.5),
                        ),
                        child: _isLoading 
                            ? const CircularProgressIndicator(color: Colors.white)
                            : Text(
                                widget.eventData != null ? "Edit Event" : "Create Event",
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySelection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.category, color: Colors.white.withOpacity(0.5), size: 20),
            const SizedBox(width: 12),
            const Text(
              "Event Category",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = _categories[index];
              final isSelected = _selectedCategory == cat;
              return GestureDetector(
                onTap: () => setState(() => _selectedCategory = cat),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF6366F1) : Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected ? const Color(0xFF6366F1) : Colors.white.withOpacity(0.1),
                    ),
                    boxShadow: isSelected
                        ? [BoxShadow(color: const Color(0xFF6366F1).withOpacity(0.4), blurRadius: 8, offset: const Offset(0, 3))]
                        : [],
                  ),
                  child: Center(
                    child: Text(
                      cat,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white.withOpacity(0.7),
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPrivateCodeCard() {
    const color = Color(0xFFFC466B);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: _privateEnabled ? 1.0 : 0.6,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _privateEnabled ? color.withOpacity(0.08) : Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _privateEnabled ? color.withOpacity(0.35) : Colors.white.withOpacity(0.1),
            width: _privateEnabled ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Code header row with ON/OFF switch
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.lock_rounded, color: _privateEnabled ? color : Colors.white54, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      "Private Code",
                      style: TextStyle(
                        color: _privateEnabled ? color : Colors.white60,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _privateEnabled ? color.withOpacity(0.2) : Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _privateEnabled ? "ACTIVE" : "OFF",
                        style: TextStyle(
                          color: _privateEnabled ? color : Colors.white54,
                          fontWeight: FontWeight.w900,
                          fontSize: 9,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    if (_privateEnabled && _isPaidEvent) ...[
                      const SizedBox(width: 6),
                      Builder(builder: (context) {
                        final p = _pricingType == 'custom' 
                            ? _privatePriceController.text.trim() 
                            : _generalPriceController.text.trim();
                        if (p.isEmpty) return const SizedBox.shrink();
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: color.withOpacity(0.5)),
                          ),
                          child: Text(
                            "\$$p",
                            style: const TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
                Switch(
                  value: _privateEnabled,
                  activeColor: color,
                  onChanged: (val) {
                    if (!val && !_vipEnabled && !_regularEnabled) {
                      TopBanner.show(
                        context,
                        title: "Action Not Allowed",
                        message: "At least one access code must remain active.",
                        icon: Icons.warning_amber_rounded,
                        color: Colors.amber,
                      );
                      return;
                    }
                    setState(() {
                      _privateEnabled = val;
                      if (!val && _isPublic) {
                        _privatePublic = false;
                        _ensureAtLeastOnePublicCode();
                      }
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _privateCode,
                  style: TextStyle(
                    color: _privateEnabled ? Colors.white : Colors.white38,
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                    letterSpacing: 2,
                    decoration: _privateEnabled ? null : TextDecoration.lineThrough,
                  ),
                ),
                if (_privateEnabled)
                  IconButton(
                    onPressed: () => _copyToClipboard(_privateCode, "Private Code"),
                    icon: const Icon(Icons.copy, color: Colors.white, size: 20),
                    tooltip: "Copy Code",
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.1),
                    ),
                  )
                else
                  Text(
                    "Code Disabled",
                    style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 11, fontStyle: FontStyle.italic),
                  ),
              ],
            ),

            if (_privateEnabled) ...[
              const SizedBox(height: 16),
              Divider(color: Colors.white.withOpacity(0.1)),
              const SizedBox(height: 12),
              _buildWhoCanAccessSelector(
                color: color,
                selectedMode: _privateAccessMode,
                onChanged: (val) => setState(() => _privateAccessMode = val),
              ),
              const SizedBox(height: 16),
              Divider(color: Colors.white.withOpacity(0.1)),
              const SizedBox(height: 14),

              // Referral Toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Allow Re-Inviting",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _allowReferral
                              ? "Each holder can invite up to $_referralLimit more guests."
                              : "No one can invite others using this code.",
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.55),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _allowReferral,
                    activeColor: color,
                    onChanged: (val) {
                      setState(() {
                        _allowReferral = val;
                        if (!val) {
                          _referralLimit = 0;
                        } else if (_referralLimit == 0) {
                          _referralLimit = 2;
                        }
                      });
                    },
                  ),
                ],
              ),

              // Referral Limit Selector (only shown if referral is ON)
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 300),
                crossFadeState: _allowReferral
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond,
                firstChild: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 14),
                    Text(
                      "Max guests each holder can invite:",
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Number chips 1-10
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ..._referralOptions.map((num) {
                          final isSelected = !_isCustomLimit && _referralLimit == num;
                          return GestureDetector(
                            onTap: () => setState(() {
                              _referralLimit = num;
                              _isCustomLimit = false;
                              _customLimitController.clear();
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: isSelected ? color : Colors.white.withOpacity(0.07),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected ? color : Colors.white.withOpacity(0.15),
                                  width: 1.5,
                                ),
                                boxShadow: isSelected
                                    ? [BoxShadow(color: color.withOpacity(0.35), blurRadius: 10, offset: const Offset(0, 4))]
                                    : [],
                              ),
                              child: Center(
                                child: Text(
                                  '$num',
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : Colors.white.withOpacity(0.6),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        // Custom chip
                        GestureDetector(
                          onTap: () => setState(() => _isCustomLimit = true),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            height: 44,
                            decoration: BoxDecoration(
                              color: _isCustomLimit ? color : Colors.white.withOpacity(0.07),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _isCustomLimit ? color : Colors.white.withOpacity(0.15),
                                width: 1.5,
                              ),
                              boxShadow: _isCustomLimit
                                  ? [BoxShadow(color: color.withOpacity(0.35), blurRadius: 10, offset: const Offset(0, 4))]
                                  : [],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.edit, size: 14, color: _isCustomLimit ? Colors.white : Colors.white.withOpacity(0.6)),
                                const SizedBox(width: 4),
                                Text(
                                  "Custom",
                                  style: TextStyle(
                                    color: _isCustomLimit ? Colors.white : Colors.white.withOpacity(0.6),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Custom input field (appears when Custom is selected)
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 250),
                      crossFadeState: _isCustomLimit ? CrossFadeState.showFirst : CrossFadeState.showSecond,
                      firstChild: Padding(
                        padding: const EdgeInsets.only(top: 12.0),
                        child: TextField(
                          controller: _customLimitController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          onChanged: (val) {
                            final parsed = int.tryParse(val);
                            if (parsed != null && parsed > 0) {
                              setState(() => _referralLimit = parsed);
                            }
                          },
                          decoration: InputDecoration(
                            hintText: "Enter any number e.g. 15, 50...",
                            hintStyle: TextStyle(color: Colors.white.withOpacity(0.3), fontSize: 14),
                            prefixIcon: const Icon(Icons.people_alt, color: color),
                            filled: true,
                            fillColor: color.withOpacity(0.08),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: color, width: 1.5),
                            ),
                          ),
                        ),
                      ),
                      secondChild: const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Each guest using this code can share it with up to $_referralLimit person(s). You can approve or reject each one.",
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.4),
                        fontSize: 11,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
                secondChild: Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Row(
                    children: [
                      Icon(Icons.block, color: Colors.white.withOpacity(0.35), size: 16),
                      const SizedBox(width: 6),
                      Text(
                        "Re-inviting is disabled for this code.",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.4),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildToggleCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.6),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: iconColor,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildDateTimePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Date & Time",
          style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 14),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _selectDate(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_month, color: Colors.white.withOpacity(0.5), size: 20),
                      const SizedBox(width: 12),
                      Text(
                        _selectedDate == null 
                            ? "Select Date" 
                            : DateFormat('MMM dd, yyyy').format(_selectedDate!),
                        style: TextStyle(
                          color: _selectedDate == null ? Colors.white.withOpacity(0.5) : Colors.white,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _selectTime(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.1)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.access_time, color: Colors.white.withOpacity(0.5), size: 20),
                      const SizedBox(width: 12),
                      Text(
                        _selectedTime == null 
                            ? "Time" 
                            : _selectedTime!.format(context),
                        style: TextStyle(
                          color: _selectedTime == null ? Colors.white.withOpacity(0.5) : Colors.white,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTextField(String label, IconData icon, {int maxLines = 1, TextEditingController? controller}) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
        prefixIcon: maxLines == 1
            ? Icon(icon, color: Colors.white.withOpacity(0.5))
            : null,
        filled: true,
        fillColor: Colors.white.withOpacity(0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF6366F1)),
        ),
      ),
    );
  }

  Widget _buildCodeRow(
    String title, 
    String code, 
    Color color, {
    String? price,
    required bool isEnabled,
    required ValueChanged<bool> onToggle,
    required String accessMode,
    required ValueChanged<String> onAccessModeChanged,
  }) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: isEnabled ? 1.0 : 0.6,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isEnabled ? color.withOpacity(0.1) : Colors.white.withOpacity(0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isEnabled ? color.withOpacity(0.3) : Colors.white.withOpacity(0.1),
            width: isEnabled ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: isEnabled ? color : Colors.white60,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isEnabled ? color.withOpacity(0.2) : Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isEnabled ? "ACTIVE" : "OFF",
                        style: TextStyle(
                          color: isEnabled ? color : Colors.white54,
                          fontWeight: FontWeight.w900,
                          fontSize: 9,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    if (isEnabled && price != null && price.trim().isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: color.withOpacity(0.5)),
                        ),
                        child: Text(
                          "\$$price",
                          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                      ),
                    ],
                  ],
                ),
                Switch(
                  value: isEnabled,
                  activeColor: color,
                  onChanged: onToggle,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  code,
                  style: TextStyle(
                    color: isEnabled ? Colors.white : Colors.white38,
                    fontWeight: FontWeight.w900,
                    fontSize: 20,
                    letterSpacing: 2,
                    decoration: isEnabled ? null : TextDecoration.lineThrough,
                  ),
                ),
                if (isEnabled)
                  IconButton(
                    onPressed: () => _copyToClipboard(code, title),
                    icon: const Icon(Icons.copy, color: Colors.white, size: 20),
                    tooltip: "Copy Code",
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withOpacity(0.1),
                    ),
                  )
                else
                  Text(
                    "Code Disabled",
                    style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 11, fontStyle: FontStyle.italic),
                  ),
              ],
            ),
            if (isEnabled) ...[
              const SizedBox(height: 14),
              Divider(color: Colors.white.withOpacity(0.08), height: 1),
              const SizedBox(height: 12),
              _buildWhoCanAccessSelector(
                color: color,
                selectedMode: accessMode,
                onChanged: onAccessModeChanged,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWhoCanAccessSelector({
    required Color color,
    required String selectedMode,
    required ValueChanged<String> onChanged,
  }) {
    final bool isInvitedOnly = selectedMode == 'who_invited';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, color: color, size: 15),
                const SizedBox(width: 6),
                const Text(
                  "Who Can Access",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (isInvitedOnly ? Colors.amber : color).withOpacity(0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: (isInvitedOnly ? Colors.amber : color).withOpacity(0.45),
                ),
              ),
              child: Text(
                isInvitedOnly ? "INVITED ONLY" : "WHO GET",
                style: TextStyle(
                  color: isInvitedOnly ? Colors.amber : color,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _whoAccessOptionCard(
                title: "Who Get",
                subtitle: "Anyone with code",
                icon: Icons.vpn_key_rounded,
                color: color,
                selected: !isInvitedOnly,
                onTap: () => onChanged('who_get'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _whoAccessOptionCard(
                title: "Who Invited",
                subtitle: "Owner invited only",
                icon: Icons.mail_lock_rounded,
                color: color,
                selected: isInvitedOnly,
                onTap: () => onChanged('who_invited'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _whoAccessOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.18) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? color : Colors.white.withOpacity(0.1),
            width: selected ? 1.4 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? color : Colors.white54, size: 17),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: color, size: 15),
          ],
        ),
      ),
    );
  }

  Widget _buildPricingSection() {
    const primaryColor = Color(0xFF10B981); // Emerald green for pricing

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _isPaidEvent ? primaryColor.withOpacity(0.4) : Colors.white.withOpacity(0.1),
          width: _isPaidEvent ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Toggle Row
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.payments_rounded, color: primaryColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Paid Event",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _isPaidEvent
                            ? "Guests must purchase a ticket to join."
                            : "Free admission for all guests.",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isPaidEvent,
                  activeColor: primaryColor,
                  onChanged: (val) {
                    setState(() {
                      _isPaidEvent = val;
                      if (!val) _allowRefund = false;
                    });
                  },
                ),
              ],
            ),
          ),

          // Pricing Options (Shown only when _isPaidEvent is true)
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 300),
            crossFadeState: _isPaidEvent ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Padding(
              padding: const EdgeInsets.only(left: 18, right: 18, bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(color: Colors.white.withOpacity(0.08), height: 1),
                  const SizedBox(height: 16),
                  
                  Text(
                    "Select Pricing Model:",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Segmented Tabs: "Single General Price" vs "Custom Tier Prices"
                  Row(
                    children: [
                      // Single General Price Option
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _pricingType = 'single'),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            decoration: BoxDecoration(
                              color: _pricingType == 'single'
                                  ? primaryColor.withOpacity(0.2)
                                  : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _pricingType == 'single'
                                    ? primaryColor
                                    : Colors.white.withOpacity(0.12),
                                width: _pricingType == 'single' ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.confirmation_number_rounded,
                                  color: _pricingType == 'single' ? primaryColor : Colors.white60,
                                  size: 20,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  "Single General Price",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _pricingType == 'single' ? Colors.white : Colors.white70,
                                    fontWeight: _pricingType == 'single' ? FontWeight.bold : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "All ticket codes",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.45),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Custom 3 Codes Price Option
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _pricingType = 'custom'),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            decoration: BoxDecoration(
                              color: _pricingType == 'custom'
                                  ? primaryColor.withOpacity(0.2)
                                  : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _pricingType == 'custom'
                                    ? primaryColor
                                    : Colors.white.withOpacity(0.12),
                                width: _pricingType == 'custom' ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.dashboard_customize_rounded,
                                  color: _pricingType == 'custom' ? primaryColor : Colors.white60,
                                  size: 20,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  "Custom Tier Prices",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _pricingType == 'custom' ? Colors.white : Colors.white70,
                                    fontWeight: _pricingType == 'custom' ? FontWeight.bold : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "VIP, Reg, Private",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.45),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Inputs based on selected pricingType
                  if (_pricingType == 'single') ...[
                    // Single General Price Input Field
                    Text(
                      "General Ticket Price (\$):",
                      style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _generalPriceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: "e.g. 20",
                        hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                        prefixIcon: const Icon(Icons.attach_money_rounded, color: primaryColor),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.06),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Quick chip price values
                    Row(
                      children: [5, 10, 20, 50, 100].map((amt) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _generalPriceController.text = amt.toString();
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white.withOpacity(0.12)),
                              ),
                              child: Text(
                                "\$$amt",
                                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "ℹ️ All three codes (VIP, Regular, and Private) will use this general price.",
                      style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 11, height: 1.4),
                    ),
                  ] else ...[
                    // Custom Tier Prices Inputs (shown for active codes)
                    if (_vipEnabled) ...[
                      _buildTierPriceInput(
                        label: "VIP Code Ticket Price (\$)",
                        icon: Icons.star_rounded,
                        color: const Color(0xFFFDBB2D),
                        controller: _vipPriceController,
                        hint: "e.g. 50",
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_regularEnabled) ...[
                      _buildTierPriceInput(
                        label: "Regular Code Ticket Price (\$)",
                        icon: Icons.confirmation_num_rounded,
                        color: const Color(0xFF00C9FF),
                        controller: _regularPriceController,
                        hint: "e.g. 20",
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_privateEnabled) ...[
                      _buildTierPriceInput(
                        label: "Private Code Ticket Price (\$)",
                        icon: Icons.lock_rounded,
                        color: const Color(0xFFFC466B),
                        controller: _privatePriceController,
                        hint: "e.g. 15",
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],

                  const SizedBox(height: 6),
                  Divider(color: Colors.white.withOpacity(0.08), height: 1),
                  const SizedBox(height: 16),

                  // Integrated Refund Policy Subsection inside Paid Event
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Refund Policy",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.75),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: (_allowRefund ? primaryColor : Colors.amber).withOpacity(0.16),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (_allowRefund ? primaryColor : Colors.amber).withOpacity(0.45),
                          ),
                        ),
                        child: Text(
                          _allowRefund ? "REFUND ALLOWED" : "NO SELF-REFUND",
                          style: TextStyle(
                            color: _allowRefund ? primaryColor : Colors.amber,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: (_allowRefund ? primaryColor : Colors.white).withOpacity(_allowRefund ? 0.1 : 0.035),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _allowRefund
                            ? primaryColor.withOpacity(0.45)
                            : Colors.white.withOpacity(0.1),
                        width: _allowRefund ? 1.4 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: (_allowRefund ? primaryColor : Colors.amber).withOpacity(0.16),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _allowRefund ? Icons.currency_exchange_rounded : Icons.money_off_rounded,
                                color: _allowRefund ? primaryColor : Colors.amber,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Allow Refund",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _allowRefund
                                        ? "Guests who leave on their own get an automatic refund to MARTIWOLLET."
                                        : "Guests who leave voluntarily won't be refunded.",
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.6),
                                      fontSize: 11.5,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Switch(
                              value: _allowRefund,
                              activeColor: primaryColor,
                              onChanged: (val) => setState(() => _allowRefund = val),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.22),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.shield_outlined,
                                color: (_allowRefund ? primaryColor : Colors.white54).withOpacity(0.85),
                                size: 14,
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  _allowRefund
                                      ? "100% of paid ticket amount returns to the guest's MARTIWOLLET on cancel or removal."
                                      : "Host removal or decline still refunds guests to MARTIWOLLET automatically.",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.55),
                                    fontSize: 10.5,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            secondChild: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildTierPriceInput({
    required String label,
    required IconData icon,
    required Color color,
    required TextEditingController controller,
    required String hint,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.3), fontSize: 14),
              prefixIcon: Icon(Icons.attach_money_rounded, color: color, size: 20),
              isDense: true,
              filled: true,
              fillColor: Colors.white.withOpacity(0.05),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: color, width: 1.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestLimitSection() {
    const primaryColor = Color(0xFF8B5CF6); // Purple/Violet for Guest Limits

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _hasGuestLimit ? primaryColor.withOpacity(0.4) : Colors.white.withOpacity(0.1),
          width: _hasGuestLimit ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Toggle Row
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.people_alt_rounded, color: primaryColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Guest Limit",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _hasGuestLimit
                            ? "Cap the number of guests who can attend."
                            : "Unlimited guests (no limit on attendance).",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.6),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _hasGuestLimit,
                  activeColor: primaryColor,
                  onChanged: (val) {
                    setState(() {
                      _hasGuestLimit = val;
                    });
                  },
                ),
              ],
            ),
          ),

          // Limit Options (Shown only when _hasGuestLimit is true)
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 300),
            crossFadeState: _hasGuestLimit ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Padding(
              padding: const EdgeInsets.only(left: 18, right: 18, bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Divider(color: Colors.white.withOpacity(0.08), height: 1),
                  const SizedBox(height: 16),

                  Text(
                    "Choose Capacity Restriction:",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Segmented Tabs: "Overall Limit" vs "Per-Code Limit"
                  Row(
                    children: [
                      // Overall Event Limit Tab
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _guestLimitType = 'overall'),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            decoration: BoxDecoration(
                              color: _guestLimitType == 'overall'
                                  ? primaryColor.withOpacity(0.2)
                                  : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _guestLimitType == 'overall'
                                    ? primaryColor
                                    : Colors.white.withOpacity(0.12),
                                width: _guestLimitType == 'overall' ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.groups_rounded,
                                  color: _guestLimitType == 'overall' ? primaryColor : Colors.white60,
                                  size: 20,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  "Overall Limit",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _guestLimitType == 'overall' ? Colors.white : Colors.white70,
                                    fontWeight: _guestLimitType == 'overall' ? FontWeight.bold : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "Total for event",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.45),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Per-Code Limit Tab
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _guestLimitType = 'per_code'),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            decoration: BoxDecoration(
                              color: _guestLimitType == 'per_code'
                                  ? primaryColor.withOpacity(0.2)
                                  : Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: _guestLimitType == 'per_code'
                                    ? primaryColor
                                    : Colors.white.withOpacity(0.12),
                                width: _guestLimitType == 'per_code' ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.badge_rounded,
                                  color: _guestLimitType == 'per_code' ? primaryColor : Colors.white60,
                                  size: 20,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  "Per-Code Limit",
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: _guestLimitType == 'per_code' ? Colors.white : Colors.white70,
                                    fontWeight: _guestLimitType == 'per_code' ? FontWeight.bold : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "Separate by tier",
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.45),
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  if (_guestLimitType == 'overall') ...[
                    Text(
                      "Maximum Total Guests:",
                      style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _overallLimitController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: "e.g. 50, 100, 250...",
                        hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                        prefixIcon: const Icon(Icons.people_outline_rounded, color: primaryColor),
                        suffixText: "Guests",
                        suffixStyle: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 13),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.06),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: primaryColor, width: 1.5)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Quick chips for overall limits
                    Row(
                      children: [20, 50, 100, 200, 500].map((amt) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _overallLimitController.text = amt.toString();
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white.withOpacity(0.12)),
                              ),
                              child: Text(
                                "$amt",
                                style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "ℹ️ Once this total number of guests is reached across all codes, the event will close to new joins.",
                      style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 11, height: 1.4),
                    ),
                  ] else ...[
                    // Per-Code Tier Limits
                    if (_vipEnabled) ...[
                      _buildTierLimitInput(
                        label: "VIP Code Guest Limit",
                        icon: Icons.star_rounded,
                        color: const Color(0xFFFDBB2D),
                        controller: _vipLimitController,
                        hint: "e.g. 15",
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_regularEnabled) ...[
                      _buildTierLimitInput(
                        label: "Regular Code Guest Limit",
                        icon: Icons.confirmation_num_rounded,
                        color: const Color(0xFF00C9FF),
                        controller: _regularLimitController,
                        hint: "e.g. 50",
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_privateEnabled) ...[
                      _buildTierLimitInput(
                        label: "Private Code Guest Limit",
                        icon: Icons.lock_rounded,
                        color: const Color(0xFFFC466B),
                        controller: _privateLimitController,
                        hint: "e.g. 20",
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text(
                      "ℹ️ Each code will independently stop accepting guests once its specific limit is reached.",
                      style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 11, height: 1.4),
                    ),
                  ],
                ],
              ),
            ),
            secondChild: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  void _ensureAtLeastOnePublicCode() {
    final anyPublic = (_vipEnabled && _vipPublic) ||
        (_regularEnabled && _regularPublic) ||
        (_privateEnabled && _privatePublic);
    if (!anyPublic) {
      if (_regularEnabled) {
        _regularPublic = true;
      } else if (_vipEnabled) {
        _vipPublic = true;
      } else if (_privateEnabled) {
        _privatePublic = true;
      }
    }
  }

  void _togglePublicCode(String tier) {
    final bool currentlySelected = tier == 'vip'
        ? _vipPublic
        : (tier == 'regular' ? _regularPublic : _privatePublic);

    if (currentlySelected) {
      final int activePublicCount = (_vipEnabled && _vipPublic ? 1 : 0) +
          (_regularEnabled && _regularPublic ? 1 : 0) +
          (_privateEnabled && _privatePublic ? 1 : 0);
      if (activePublicCount <= 1) {
        TopBanner.show(
          context,
          title: "Required",
          message: "At least one active code must stay Public when the event is Public.",
          icon: Icons.info_outline_rounded,
          color: Colors.amber,
        );
        return;
      }
    }

    setState(() {
      if (tier == 'vip') _vipPublic = !_vipPublic;
      if (tier == 'regular') _regularPublic = !_regularPublic;
      if (tier == 'private') _privatePublic = !_privatePublic;
    });
  }

  Widget _buildVisibilitySection() {
    const accent = Color(0xFF00C9FF);
    final bool allEnabledPublic = (!_vipEnabled || _vipPublic) &&
        (!_regularEnabled || _regularPublic) &&
        (!_privateEnabled || _privatePublic);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isPublic ? accent.withOpacity(0.45) : Colors.white.withOpacity(0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_isPublic ? accent : const Color(0xFFFC466B)).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _isPublic ? Icons.public_rounded : Icons.lock_outline_rounded,
                  color: _isPublic ? accent : const Color(0xFFFC466B),
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Event Visibility",
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _isPublic
                          ? "Public: Visible to everyone. Choose which code(s) are public below."
                          : "Private: Only joined guests and access-code holders can see it.",
                      style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _isPublic = false),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: !_isPublic ? const Color(0xFFFC466B).withOpacity(0.2) : Colors.white.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: !_isPublic ? const Color(0xFFFC466B) : Colors.white.withOpacity(0.1),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.lock_rounded,
                          size: 16,
                          color: !_isPublic ? const Color(0xFFFC466B) : Colors.white54,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "Private",
                          style: TextStyle(
                            color: !_isPublic ? Colors.white : Colors.white54,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() {
                    _isPublic = true;
                    _ensureAtLeastOnePublicCode();
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: _isPublic ? accent.withOpacity(0.2) : Colors.white.withOpacity(0.04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _isPublic ? accent : Colors.white.withOpacity(0.1),
                        width: 1.5,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.public_rounded,
                          size: 16,
                          color: _isPublic ? accent : Colors.white54,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "Public",
                          style: TextStyle(
                            color: _isPublic ? Colors.white : Colors.white54,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 250),
            crossFadeState: _isPublic ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Which access code(s) should be Public?",
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() {
                          _vipPublic = _vipEnabled;
                          _regularPublic = _regularEnabled;
                          _privatePublic = _privateEnabled;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: allEnabledPublic ? accent.withOpacity(0.2) : Colors.white.withOpacity(0.06),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: allEnabledPublic ? accent : Colors.white.withOpacity(0.15),
                            ),
                          ),
                          child: Text(
                            "Select All",
                            style: TextStyle(
                              color: allEnabledPublic ? accent : Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildPublicCodeChip(
                        label: "Regular",
                        color: const Color(0xFF00C9FF),
                        enabled: _regularEnabled,
                        selected: _regularEnabled && _regularPublic,
                        onTap: () => _togglePublicCode('regular'),
                      ),
                      const SizedBox(width: 8),
                      _buildPublicCodeChip(
                        label: "VIP",
                        color: const Color(0xFFFDBB2D),
                        enabled: _vipEnabled,
                        selected: _vipEnabled && _vipPublic,
                        onTap: () => _togglePublicCode('vip'),
                      ),
                      const SizedBox(width: 8),
                      _buildPublicCodeChip(
                        label: "Private",
                        color: const Color(0xFFFC466B),
                        enabled: _privateEnabled,
                        selected: _privateEnabled && _privatePublic,
                        onTap: () => _togglePublicCode('private'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Only selected code(s) will be visible for public access. Unselected codes remain hidden & private.",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.45),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            secondChild: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildPublicCodeChip({
    required String label,
    required Color color,
    required bool enabled,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: !enabled
                ? Colors.white.withOpacity(0.02)
                : (selected ? color.withOpacity(0.2) : Colors.white.withOpacity(0.04)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: !enabled
                  ? Colors.white.withOpacity(0.06)
                  : (selected ? color : Colors.white.withOpacity(0.14)),
              width: 1.3,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                !enabled
                    ? Icons.block
                    : (selected ? Icons.check_circle_rounded : Icons.lock_outline_rounded),
                size: 14,
                color: !enabled ? Colors.white24 : (selected ? color : Colors.white38),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: !enabled ? Colors.white24 : (selected ? Colors.white : Colors.white54),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTierLimitInput({
    required String label,
    required IconData icon,
    required Color color,
    required TextEditingController controller,
    required String hint,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.white.withOpacity(0.3), fontSize: 14),
              prefixIcon: Icon(Icons.people_alt_rounded, color: color, size: 20),
              suffixText: "Guests",
              suffixStyle: TextStyle(color: Colors.white.withOpacity(0.5), fontSize: 12),
              isDense: true,
              filled: true,
              fillColor: Colors.white.withOpacity(0.05),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: color, width: 1.5)),
            ),
          ),
        ],
      ),
    );
  }
}
