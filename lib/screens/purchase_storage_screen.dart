import 'package:flutter/material.dart';
import 'package:personalcloud/widgets/enhanced_dialogs.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:personalcloud/widgets/scale_tap.dart';

class PurchaseStorageScreen extends StatefulWidget {
  const PurchaseStorageScreen({super.key});

  @override
  State<PurchaseStorageScreen> createState() => _PurchaseStorageScreenState();
}

class _PurchaseStorageScreenState extends State<PurchaseStorageScreen> {
  late Razorpay _razorpay;
  final FirestoreService _firestoreService = FirestoreService();
  final AuthService _authService = AuthService();
  final _couponController = TextEditingController();

  bool _isMonthly = true;
  bool _isProcessing = false;
  bool _offersAllowed = true;

  // Selected plan from Firestore
  Map<String, dynamic>? _selectedPlan;

  Map<String, dynamic>? _appliedCoupon;
  String _couponError = '';

  @override
  void initState() {
    super.initState();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('settings')
          .doc('app_config')
          .get();
      if (snapshot.exists && mounted) {
        final data = snapshot.data()!;
        setState(() {
          _offersAllowed = data['offers_allowed'] ?? true;
        });
      }
    } catch (e) {
      debugPrint('Firestore read error on settings/app_config: $e');
    }
  }

  @override
  void dispose() {
    _razorpay.clear();
    _couponController.dispose();
    super.dispose();
  }

  double get _basePrice {
    if (_selectedPlan == null) return 0;
    return _isMonthly
        ? (_selectedPlan!['monthlyPrice'] ?? 0).toDouble()
        : (_selectedPlan!['yearlyPrice'] ?? 0).toDouble();
  }

  double get _discountAmount {
    if (_appliedCoupon == null) return 0;
    double discountPct = (_appliedCoupon!['discount'] ?? 0.0).toDouble();
    return _basePrice * (discountPct / 100);
  }

  double get _totalPrice => _basePrice - _discountAmount;

  Future<void> _applyCoupon() async {
    final code = _couponController.text.trim().toUpperCase();
    if (code.isEmpty) return;

    final snapshot = await FirebaseFirestore.instance
        .collection('coupons')
        .where('code', isEqualTo: code)
        .get();

    if (snapshot.docs.isNotEmpty) {
      final couponData = snapshot.docs.first.data();
      final maxUses = couponData['maxUses'] ?? 0;
      final usedCount = couponData['usedCount'] ?? 0;
      if (maxUses > 0 && usedCount >= maxUses) {
        setState(() {
          _appliedCoupon = null;
          _couponError = 'This coupon has reached its usage limit';
        });
        return;
      }
      setState(() {
        _appliedCoupon = couponData;
        _appliedCoupon!['id'] = snapshot.docs.first.id;
        _couponError = '';
      });
      if (mounted) {
        EnhancedDialog.showSuccessSnackbar(
          context,
          '${couponData['discount']}% discount applied!',
        );
      }
    } else {
      setState(() {
        _appliedCoupon = null;
        _couponError = 'Invalid coupon code';
      });
    }
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) async {
    final user = _authService.currentUser;
    if (user != null && _selectedPlan != null) {
      final gb = (_selectedPlan!['storageGB'] ?? 0) as int;
      final additionalBytes = gb * 1024 * 1024 * 1024;
      await _firestoreService.upgradeStorage(user.uid, additionalBytes);

      if (mounted) {
        setState(() => _isProcessing = false);
        EnhancedDialog.showSuccessSnackbar(
          context,
          'Storage upgraded by $gb GB successfully!',
        );
        Navigator.pop(context);
      }
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (mounted) {
      setState(() => _isProcessing = false);
      EnhancedDialog.showErrorSnackbar(
        context,
        'Payment failed: ${response.message}',
      );
    }
  }

  void _handleExternalWallet(ExternalWalletResponse response) {}

  void _startPayment() {
    if (_selectedPlan == null) {
      EnhancedDialog.showErrorSnackbar(
        context,
        'Please select a storage plan first',
      );
      return;
    }
    setState(() => _isProcessing = true);
    final amountPaise = (_totalPrice * 100).toInt();
    final gb = _selectedPlan!['storageGB'] ?? 0;

    var options = {
      'key': 'rzp_live_Rp8IAc2CPYiUvo',
      'amount': amountPaise,
      'name': 'CloudGuard Storage',
      'description':
          '$gb GB – ${_selectedPlan!['name'] ?? ''} (${_isMonthly ? 'Monthly' : 'Yearly'})',
      'retry': {'enabled': true, 'max_count': 1},
      'send_sms_hash': true,
      'prefill': {
        'contact': '',
        'email': _authService.currentUser?.email ?? '',
      },
      'external': {
        'wallets': ['paytm'],
      },
    };

    try {
      _razorpay.open(options);
    } catch (e) {
      debugPrint('Error starting Razorpay: $e');
      setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF020617) : Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Storage Plans Section
                    _sectionTitle('Choose a Plan', Icons.storage_rounded, const Color(0xFF007DFF)),
                    const SizedBox(height: 12),
                    _buildPlansList(),

                    const SizedBox(height: 28),

                    // Billing Toggle
                    _sectionTitle('Billing Cycle', Icons.calendar_month_rounded, const Color(0xFF007DFF)),
                    const SizedBox(height: 12),
                    _buildBillingToggle(),

                    // Coupon
                    if (_offersAllowed) ...[
                      const SizedBox(height: 28),
                      _sectionTitle('Have a Coupon?', Icons.local_offer_rounded, const Color(0xFF8B5CF6)),
                      const SizedBox(height: 12),
                      _buildCouponField(),
                    ],

                    const SizedBox(height: 28),

                    // Price Summary
                    if (_selectedPlan != null) ...[
                      _buildPriceSummary(),
                      const SizedBox(height: 24),
                    ],

                    _buildPurchaseButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF030712),
            Color(0xFF0B1534),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(32),
        ),
        border: Border.all(
          color: Colors.white.withOpacity(0.04),
          width: 1,
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 16,
        20,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Back button
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withOpacity(0.12),
                  width: 1.2,
                ),
              ),
              child: const Icon(
                Icons.chevron_left_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Upgrade Storage',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Choose a plan that works for you',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.6),
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              // Cloud upload graphic
              SizedBox(
                width: 100,
                height: 70,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Blue glow
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF007DFF).withOpacity(0.35),
                            blurRadius: 28,
                            spreadRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    // Cloud icon
                    const Icon(
                      Icons.cloud_rounded,
                      color: Color(0xFF0080FF),
                      size: 78,
                    ),
                    // Arrow icon inside cloud
                    const Padding(
                      padding: EdgeInsets.only(top: 8.0),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                    // Sparkle icons
                    const Positioned(
                      top: 4,
                      right: 12,
                      child: Icon(
                        Icons.star_rounded,
                        color: Colors.cyanAccent,
                        size: 8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon, Color iconColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Icon(icon, color: iconColor, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildPlansList() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('storage_plans')
          .where('active', isEqualTo: true)
          .orderBy('storageGB')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _buildNoPlansFallback();
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _buildNoPlansFallback();
        }

        final plans = snapshot.data!.docs;
        return Column(
          children: plans.asMap().entries.map((entry) {
            final doc = entry.value;
            final plan = doc.data() as Map<String, dynamic>;
            final isSelected = _selectedPlan?['_id'] == doc.id;
            final gb = plan['storageGB'] ?? 0;
            final monthly = (plan['monthlyPrice'] ?? 0).toDouble();
            final yearly = (plan['yearlyPrice'] ?? 0).toDouble();
            final displayPrice = _isMonthly ? monthly : yearly;

            // Custom gradients and icons based on GB sizes (matching mockup)
            Color startColor;
            Color endColor;
            IconData planIcon;
            if (gb <= 2) {
              startColor = const Color(0xFF0052FF);
              endColor = const Color(0xFF00C0FF);
              planIcon = Icons.storage_rounded;
            } else if (gb <= 15) {
              startColor = const Color(0xFF8B5CF6);
              endColor = const Color(0xFFC084FC);
              planIcon = Icons.dns_rounded;
            } else {
              startColor = const Color(0xFF0EA5E9);
              endColor = const Color(0xFF14B8A6);
              planIcon = Icons.cloud_rounded;
            }

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedPlan = {...plan, '_id': doc.id};
                  _appliedCoupon = null;
                  _couponController.clear();
                  _couponError = '';
                });
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF090E20).withOpacity(0.6) : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF007DFF)
                            : (isDark ? Colors.white10 : Colors.black12),
                        width: isSelected ? 1.8 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: const Color(0xFF007DFF).withOpacity(0.18),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ]
                          : [],
                    ),
                    child: Row(
                      children: [
                        // Left Icon Container
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [startColor, endColor],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            planIcon,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                plan['name'] ?? '$gb GB Plan',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$gb GB Storage',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark ? Colors.white54 : Colors.black45,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '₹${displayPrice.toStringAsFixed(0)}',
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87),
                            ),
                            Text(
                              _isMonthly ? '/month' : '/year',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white30 : Colors.black38,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Checkmark bubble (floating on border)
                  if (isSelected)
                    Positioned(
                      top: -6,
                      right: -6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF007DFF),
                        ),
                        child: const Icon(
                          Icons.check,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildNoPlansFallback() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF090E20).withOpacity(0.6) : Colors.black.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
      ),
      child: Column(
        children: [
          Icon(Icons.storage_rounded, color: Colors.blue.shade100, size: 52),
          const SizedBox(height: 12),
          Text(
            'No Plans Available',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Admin has not set up any storage plans yet.\nPlease check back later.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: isDark ? Colors.white60 : Colors.black54),
          ),
        ],
      ),
    );
  }

  Widget _buildBillingToggle() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF090E20).withOpacity(0.6) : Colors.black.withOpacity(0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              _buildToggleItem('Monthly', _isMonthly),
              const SizedBox(width: 8),
              _buildToggleItem('Yearly  (Save ~60%)', !_isMonthly),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Yearly savings coupon tag chip
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF007DFF).withOpacity(0.06),
              border: Border.all(
                color: const Color(0xFF007DFF).withOpacity(0.12),
                width: 1.2,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.local_offer_rounded,
                  color: Color(0xFF007DFF),
                  size: 14,
                ),
                SizedBox(width: 8),
                Text(
                  'Save more with yearly billing',
                  style: TextStyle(
                    color: Color(0xFF007DFF),
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildToggleItem(String label, bool isSelected) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _isMonthly = (label == 'Monthly');
            _appliedCoupon = null;
            _couponController.clear();
            _couponError = '';
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            gradient: isSelected
                ? const LinearGradient(
                    colors: [Color(0xFF0052FF), Color(0xFF008CFF)],
                  )
                : null,
            borderRadius: BorderRadius.circular(16),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF0052FF).withOpacity(0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [],
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white60 : Colors.black54),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCouponField() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF090E20).withOpacity(0.6) : Colors.black.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _appliedCoupon != null
              ? Colors.green.shade400
              : _couponError.isNotEmpty
                  ? Colors.redAccent
                  : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Icon(
                  Icons.confirmation_number_rounded,
                  color: isDark ? Colors.white30 : Colors.black38,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _couponController,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter Coupon Code',
                      hintStyle: TextStyle(
                        color: isDark ? Colors.white30 : Colors.black38,
                        fontWeight: FontWeight.normal,
                      ),
                      border: InputBorder.none,
                    ),
                    textCapitalization: TextCapitalization.characters,
                    onChanged: (_) {
                      if (_appliedCoupon != null || _couponError.isNotEmpty) {
                        setState(() {
                          _appliedCoupon = null;
                          _couponError = '';
                        });
                      }
                    },
                  ),
                ),
                TextButton(
                  onPressed: _applyCoupon,
                  child: const Text(
                    'Apply',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF8B5CF6),
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_couponError.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                _couponError,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          if (_appliedCoupon != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                '${_appliedCoupon!['discount']}% discount applied 🎉',
                style: const TextStyle(
                  color: Colors.green,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPriceSummary() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gb = _selectedPlan!['storageGB'] ?? 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF090E20).withOpacity(0.6) : Colors.black.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.receipt_long_rounded,
                color: Colors.blueAccent,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Price Summary',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _summaryRow(
            'Plan',
            '${_selectedPlan!['name'] ?? '$gb GB Plan'}  ($gb GB)',
          ),
          const SizedBox(height: 10),
          _summaryRow('Billing', _isMonthly ? 'Monthly' : 'Yearly'),
          const SizedBox(height: 10),
          _summaryRow('Base Price', '₹${_basePrice.toStringAsFixed(0)}'),
          if (_appliedCoupon != null) ...[
            const SizedBox(height: 10),
            _summaryRow(
              'Discount (${_appliedCoupon!['discount']}%)',
              '- ₹${_discountAmount.toStringAsFixed(0)}',
              valueColor: Colors.green,
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: isDark ? Colors.white10 : Colors.black12),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              Text(
                '₹${_totalPrice.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 14, color: isDark ? Colors.white60 : Colors.black54)),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor ?? (isDark ? Colors.white : Colors.black87),
          ),
        ),
      ],
    );
  }

  Widget _buildPurchaseButton() {
    final isReady = _selectedPlan != null && !_isProcessing;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ScaleTap(
      onTap: isReady ? _startPayment : null,
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          gradient: isReady
              ? const LinearGradient(
                  colors: [Color(0xFF0052FF), Color(0xFF008CFF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isReady
              ? null
              : (isDark
                  ? const Color(0xFF334155).withOpacity(0.4)
                  : Colors.grey.shade300),
          borderRadius: BorderRadius.circular(20),
          boxShadow: isReady
              ? [
                  BoxShadow(
                    color: const Color(0xFF0052FF).withOpacity(0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : [],
        ),
        child: Center(
          child: _isProcessing
              ? SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      color: isReady
                          ? Colors.white
                          : (isDark ? Colors.white30 : Colors.black26),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _selectedPlan == null
                          ? 'Select a Plan to Continue'
                          : 'Pay ₹${_totalPrice.toStringAsFixed(0)} Securely',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isReady
                            ? Colors.white
                            : (isDark ? Colors.white30 : Colors.black26),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
