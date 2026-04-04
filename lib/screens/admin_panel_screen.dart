import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_animate/flutter_animate.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen>
    with SingleTickerProviderStateMixin {
  final FirestoreService _firestoreService = FirestoreService();
  late TabController _tabController;

  // Pricing controllers
  final _monthlyPriceController = TextEditingController();
  final _yearlyPriceController = TextEditingController();

  // Storage plan controllers
  final _planNameController = TextEditingController();
  final _planStorageController = TextEditingController();
  final _planMonthlyController = TextEditingController();
  final _planYearlyController = TextEditingController();

  // Coupon controllers
  final _couponCodeController = TextEditingController();
  final _discountController = TextEditingController();
  final _maxUsesController = TextEditingController();

  bool _offersAllowed = true;
  bool _isSaving = false;

  static const _adminGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _monthlyPriceController.dispose();
    _yearlyPriceController.dispose();
    _planNameController.dispose();
    _planStorageController.dispose();
    _planMonthlyController.dispose();
    _planYearlyController.dispose();
    _couponCodeController.dispose();
    _discountController.dispose();
    _maxUsesController.dispose();
    super.dispose();
  }

  Future<void> _savePrices() async {
    setState(() => _isSaving = true);
    try {
      await _firestoreService.updateAppSettings({
        'monthly_price': double.tryParse(_monthlyPriceController.text) ?? 20.0,
        'yearly_price': double.tryParse(_yearlyPriceController.text) ?? 99.0,
        'offers_allowed': _offersAllowed,
      });
      _showSuccess('Settings updated successfully');
    } catch (e) {
      _showError('Error: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _addCoupon() async {
    if (_couponCodeController.text.isEmpty ||
        _discountController.text.isEmpty) {
      _showError('Please fill Coupon Code and Discount');
      return;
    }
    final discount = double.tryParse(_discountController.text);
    if (discount == null || discount <= 0 || discount > 100) {
      _showError('Enter a valid discount (1–100%)');
      return;
    }
    try {
      await _firestoreService.addCoupon({
        'code': _couponCodeController.text.trim().toUpperCase(),
        'discount': discount,
        'maxUses': int.tryParse(_maxUsesController.text) ?? 0,
        'usedCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'active': true,
      });
      _couponCodeController.clear();
      _discountController.clear();
      _maxUsesController.clear();
      _showSuccess('Coupon created!');
    } catch (e) {
      _showError('Error adding coupon: $e');
    }
  }

  Future<void> _addStoragePlan() async {
    if (_planNameController.text.isEmpty ||
        _planStorageController.text.isEmpty ||
        _planMonthlyController.text.isEmpty) {
      _showError('Please fill all Plan fields');
      return;
    }
    try {
      await _firestoreService.addStoragePlan({
        'name': _planNameController.text.trim(),
        'storageGB': int.tryParse(_planStorageController.text) ?? 0,
        'monthlyPrice': double.tryParse(_planMonthlyController.text) ?? 0,
        'yearlyPrice': double.tryParse(_planYearlyController.text) ?? 0,
        'createdAt': FieldValue.serverTimestamp(),
        'active': true,
      });
      _planNameController.clear();
      _planStorageController.clear();
      _planMonthlyController.clear();
      _planYearlyController.clear();
      _showSuccess('Storage plan added!');
    } catch (e) {
      _showError('Error adding plan: $e');
    }
  }

  void _showSuccess(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(msg, style: const TextStyle(color: Colors.white)),
          ],
        ),
        backgroundColor: const Color(0xFF1DB954),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(msg, style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: _adminGradient),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              _buildTabBar(),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPricingTab(),
                    _buildPlansTab(),
                    _buildCouponsTab(),
                    _buildUsersTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Admin Control Panel',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.5,
                  ),
                ),
                Text(
                  'Manage pricing, plans & coupons',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF6C63FF), Color(0xFF4C3FFF)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6C63FF).withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.admin_panel_settings_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 500.ms).slideY(begin: -0.2);
  }

  Widget _buildTabBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: TabBar(
          controller: _tabController,
          indicator: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6C63FF), Color(0xFF4C3FFF)],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.45),
          labelStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
          unselectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 13,
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          padding: const EdgeInsets.all(4),
          tabs: const [
            Tab(text: 'Pricing'),
            Tab(text: 'Plans'),
            Tab(text: 'Coupons'),
            Tab(text: 'Users'),
          ],
        ),
      ),
    );
  }

  // ───────────────────── PRICING TAB ──────────────────────
  Widget _buildPricingTab() {
    return StreamBuilder<DocumentSnapshot>(
      stream: _firestoreService.getAppSettings(),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data!.exists && !_isSaving) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          _monthlyPriceController.text = (data['monthly_price'] ?? 20.0)
              .toString();
          _yearlyPriceController.text = (data['yearly_price'] ?? 99.0)
              .toString();
          _offersAllowed = data['offers_allowed'] ?? true;
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              _glassCard(
                child: Column(
                  children: [
                    _cardTitle(
                      Icons.price_change_rounded,
                      'Base Pricing',
                      Colors.tealAccent,
                    ),
                    const SizedBox(height: 20),
                    _adminField(
                      _monthlyPriceController,
                      'Monthly Price (₹ per GB)',
                      Icons.calendar_month_rounded,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 14),
                    _adminField(
                      _yearlyPriceController,
                      'Yearly Price (₹ per GB)',
                      Icons.event_available_rounded,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 20),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: StatefulBuilder(
                        builder: (ctx, ss) {
                          return SwitchListTile(
                            title: const Text(
                              'Allow Offers & Discounts',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: Text(
                              'Enable coupon redemption for users',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.4),
                                fontSize: 12,
                              ),
                            ),
                            value: _offersAllowed,
                            onChanged: (val) =>
                                setState(() => _offersAllowed = val),
                            activeThumbColor: const Color(0xFF6C63FF),
                            secondary: Icon(
                              Icons.local_offer_rounded,
                              color: _offersAllowed
                                  ? Colors.orangeAccent
                                  : Colors.white24,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                    _gradientButton(
                      label: 'Save Pricing Settings',
                      icon: Icons.save_rounded,
                      onTap: _isSaving ? null : _savePrices,
                      loading: _isSaving,
                      gradient: const LinearGradient(
                        colors: [Color(0xFF00B4D8), Color(0xFF0077B6)],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ───────────────────── PLANS TAB ──────────────────────
  Widget _buildPlansTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _glassCard(
            child: Column(
              children: [
                _cardTitle(
                  Icons.storage_rounded,
                  'Create Storage Plan',
                  Colors.purpleAccent,
                ),
                const SizedBox(height: 20),
                _adminField(
                  _planNameController,
                  'Plan Name (e.g. Pro 50GB)',
                  Icons.label_rounded,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 14),
                _adminField(
                  _planStorageController,
                  'Storage Amount (GB)',
                  Icons.sd_storage_rounded,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _adminField(
                        _planMonthlyController,
                        'Monthly ₹',
                        Icons.calendar_today_rounded,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _adminField(
                        _planYearlyController,
                        'Yearly ₹',
                        Icons.event_rounded,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _gradientButton(
                  label: 'Add Storage Plan',
                  icon: Icons.add_circle_rounded,
                  onTap: _addStoragePlan,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFB834FF), Color(0xFF6C00E0)],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _buildActivePlansList(),
        ],
      ),
    );
  }

  Widget _buildActivePlansList() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _firestoreService.getStoragePlans(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _emptyState('No plans yet', Icons.storage_rounded);
        }
        final docs = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'Active Plans',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            ...docs.map((d) {
              return _glassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.purpleAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.storage_rounded,
                        color: Colors.purpleAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d['name'] ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${d['storageGB']} GB  •  ₹${d['monthlyPrice']}/mo  •  ₹${d['yearlyPrice']}/yr',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                        size: 22,
                      ),
                      onPressed: () =>
                          _firestoreService.deleteStoragePlan(d['id']),
                    ),
                  ],
                ),
              ).animate().fadeIn(delay: 100.ms).slideX(begin: 0.05);
            }),
          ],
        );
      },
    );
  }

  // ───────────────────── COUPONS TAB ──────────────────────
  Widget _buildCouponsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _glassCard(
            child: Column(
              children: [
                _cardTitle(
                  Icons.confirmation_num_rounded,
                  'Create Coupon',
                  Colors.orangeAccent,
                ),
                const SizedBox(height: 20),
                _adminField(
                  _couponCodeController,
                  'Coupon Code (e.g. SAVE20)',
                  Icons.qr_code_rounded,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _adminField(
                        _discountController,
                        'Discount %',
                        Icons.percent_rounded,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _adminField(
                        _maxUsesController,
                        'Max Uses (0=∞)',
                        Icons.people_rounded,
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _gradientButton(
                  label: 'Create Coupon',
                  icon: Icons.add_rounded,
                  onTap: _addCoupon,
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF9A3C), Color(0xFFFF5E00)],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _buildActiveCouponsList(),
        ],
      ),
    );
  }

  Widget _buildActiveCouponsList() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _firestoreService.getCoupons(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _emptyState('No coupons yet', Icons.confirmation_num_rounded);
        }
        final coupons = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'Active Coupons',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.55),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            ...coupons.map((coupon) {
              final maxUses = coupon['maxUses'] ?? 0;
              final usedCount = coupon['usedCount'] ?? 0;
              return _glassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orangeAccent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.confirmation_num_rounded,
                        color: Colors.orangeAccent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                coupon['code'] ?? '',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(text: coupon['code']),
                                  );
                                  _showSuccess('Copied!');
                                },
                                child: Icon(
                                  Icons.copy_rounded,
                                  color: Colors.white.withValues(alpha: 0.35),
                                  size: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${coupon['discount']}% off  •  Used: $usedCount${maxUses > 0 ? '/$maxUses' : ''}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.45),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.redAccent,
                        size: 22,
                      ),
                      onPressed: () =>
                          _firestoreService.deleteCoupon(coupon['id']),
                    ),
                  ],
                ),
              ).animate().fadeIn(delay: 100.ms).slideX(begin: 0.05);
            }),
          ],
        );
      },
    );
  }

  // ───────────────────── USERS TAB ──────────────────────
  Widget _buildUsersTab() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _firestoreService.getUsers(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final users = snapshot.data!;
        if (users.isEmpty) {
          return _emptyState('No users found', Icons.people_rounded);
        }
        return ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            final used = (user['usedStorage'] ?? 0) as int;
            final max = (user['maxStorage'] ?? (100 * 1024 * 1024)) as int;
            final progress = (used / max).clamp(0.0, 1.0);

            return _glassCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.blueAccent.withValues(
                          alpha: 0.1,
                        ),
                        child: Text(
                          (user['displayName'] ?? 'U')
                              .substring(0, 1)
                              .toUpperCase(),
                          style: const TextStyle(color: Colors.blueAccent),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user['displayName'] ?? 'Unknown User',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              user['email'] ?? '',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.edit_rounded,
                          color: Colors.blueAccent,
                        ),
                        onPressed: () => _showEditStorageDialog(user),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Storage Usage',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        '${(used / (1024 * 1024)).toStringAsFixed(1)}MB / ${(max / (1024 * 1024)).toStringAsFixed(0)}MB',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      progress > 0.9 ? Colors.redAccent : Colors.blueAccent,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
            ).animate().fadeIn(delay: (index * 50).ms).slideY(begin: 0.1);
          },
        );
      },
    );
  }

  void _showEditStorageDialog(Map<String, dynamic> user) {
    final controller = TextEditingController(
      text: ((user['maxStorage'] ?? 104857600) / (1024 * 1024)).toStringAsFixed(
        0,
      ),
    );
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Update Storage Limit',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Update limit for ${user['displayName']}',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Max Storage (MB)',
                labelStyle: TextStyle(color: Colors.white70),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white24),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final mb = int.tryParse(controller.text);
              if (mb != null) {
                final scaffoldMessenger = ScaffoldMessenger.of(context);
                final navigator = Navigator.of(context);
                await _firestoreService.updateUserStorageLimit(
                  user['uid'],
                  mb * 1024 * 1024,
                );
                if (mounted) navigator.pop();
                scaffoldMessenger.showSnackBar(
                  const SnackBar(content: Text('Storage updated')),
                );
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  // ───────────────────── HELPERS ──────────────────────
  Widget _glassCard({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.04),
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.10),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _cardTitle(IconData icon, String title, Color accent) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: accent, size: 20),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _adminField(
    TextEditingController controller,
    String label,
    IconData icon, {
    TextInputType keyboardType = TextInputType.text,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.5),
          fontSize: 13,
        ),
        prefixIcon: Icon(icon, color: const Color(0xFF6C63FF), size: 20),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.07),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFF6C63FF), width: 1.5),
        ),
      ),
    );
  }

  Widget _gradientButton({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
    bool loading = false,
    required LinearGradient gradient,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        gradient: onTap != null ? gradient : null,
        color: onTap == null ? Colors.white12 : null,
        borderRadius: BorderRadius.circular(14),
        boxShadow: onTap != null
            ? [
                BoxShadow(
                  color: gradient.colors.first.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: loading
            ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(icon, color: Colors.white, size: 20),
        label: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 15,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _emptyState(String text, IconData icon) {
    return Center(
      child: Column(
        children: [
          const SizedBox(height: 16),
          Icon(icon, color: Colors.white24, size: 48),
          const SizedBox(height: 12),
          Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.3),
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
