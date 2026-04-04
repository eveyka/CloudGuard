import 'package:flutter/material.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:personalcloud/services/auth_service.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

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
                Text(
                  '${couponData['discount']}% discount applied!',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF1DB954),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Storage upgraded by $gb GB successfully!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
        Navigator.pop(context);
      }
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    if (mounted) {
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Payment failed: ${response.message}'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  void _handleExternalWallet(ExternalWalletResponse response) {}

  void _startPayment() {
    if (_selectedPlan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a storage plan first'),
          backgroundColor: Colors.orange,
        ),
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
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F1A),
      body: CustomScrollView(
        slivers: [
          // Custom SliverAppBar with gradient
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            elevation: 0,
            backgroundColor: Colors.blue.shade800,
            leading: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.blue.shade600, Colors.blue.shade900],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 60, 24, 20),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.cloud_upload_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Upgrade Storage',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Choose a plan that works for you',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.75),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Body
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Storage Plans Section
                  _sectionTitle('Choose a Plan', Icons.storage_rounded),
                  const SizedBox(height: 12),
                  _buildPlansList(),

                  const SizedBox(height: 28),

                  // Billing Toggle
                  _sectionTitle('Billing Cycle', Icons.calendar_month_rounded),
                  const SizedBox(height: 12),
                  _buildBillingToggle(),

                  // Coupon
                  if (_offersAllowed) ...[
                    const SizedBox(height: 28),
                    _sectionTitle('Have a Coupon?', Icons.local_offer_rounded),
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
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: Colors.blueAccent, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildPlansList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('storage_plans')
          .where('active', isEqualTo: true)
          .orderBy('storageGB')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          debugPrint(
            'Firestore read error on storage_plans: ${snapshot.error}',
          );
          return _buildNoPlansFallback();
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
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

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedPlan = {...plan, '_id': doc.id};
                  _appliedCoupon = null;
                  _couponController.clear();
                  _couponError = '';
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.blue.withOpacity(0.15)
                      : Colors.white.withOpacity(0.04),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSelected ? Colors.blueAccent : Colors.white12,
                    width: isSelected ? 2 : 1,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.blueAccent.withOpacity(0.2),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.blueAccent.withOpacity(0.2)
                            : Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        gb <= 10
                            ? Icons.storage_rounded
                            : gb <= 50
                            ? Icons.cloud_rounded
                            : Icons.cloud_done_rounded,
                        color: isSelected ? Colors.white : Colors.blue.shade700,
                        size: 24,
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
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$gb GB Storage',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white60,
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
                            color: isSelected
                                ? Colors.blueAccent
                                : Colors.white,
                          ),
                        ),
                        Text(
                          _isMonthly ? '/month' : '/year',
                          style: TextStyle(fontSize: 12, color: Colors.white38),
                        ),
                      ],
                    ),
                    if (isSelected) ...[
                      const SizedBox(width: 10),
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ],
                  ],
                ),
              ),
            ).animate().fadeIn(delay: (entry.key * 80).ms).slideX(begin: 0.08);
          }).toList(),
        );
      },
    );
  }

  Widget _buildNoPlansFallback() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          Icon(Icons.storage_rounded, color: Colors.blue.shade100, size: 52),
          const SizedBox(height: 12),
          const Text(
            'No Plans Available',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Admin has not set up any storage plans yet.\nPlease check back later.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.white60),
          ),
        ],
      ),
    );
  }

  Widget _buildBillingToggle() {
    return Row(
      children: [
        _buildToggleItem('Monthly', _isMonthly, () {
          setState(() {
            _isMonthly = true;
            _appliedCoupon = null;
            _couponController.clear();
            _couponError = '';
          });
        }),
        const SizedBox(width: 12),
        _buildToggleItem('Yearly  (Save ~60%)', !_isMonthly, () {
          setState(() {
            _isMonthly = false;
            _appliedCoupon = null;
            _couponController.clear();
            _couponError = '';
          });
        }),
      ],
    ).animate().fadeIn(delay: 200.ms);
  }

  Widget _buildToggleItem(String label, bool isSelected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: isSelected
                ? LinearGradient(
                    colors: [Colors.blue.shade600, Colors.blue.shade800],
                  )
                : null,
            color: isSelected ? null : Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? Colors.blueAccent : Colors.white12,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.blue.withOpacity(0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : Colors.white60,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCouponField() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _appliedCoupon != null
              ? Colors.green.shade400
              : _couponError.isNotEmpty
              ? Colors.redAccent
              : Colors.white12,
          width: _appliedCoupon != null || _couponError.isNotEmpty ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Icon(
                  _appliedCoupon != null
                      ? Icons.check_circle_rounded
                      : Icons.confirmation_num_outlined,
                  color: _appliedCoupon != null
                      ? Colors.green
                      : Colors.grey.shade400,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _couponController,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.white,
                      letterSpacing: 1.2,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter Coupon Code',
                      hintStyle: TextStyle(
                        color: Colors.white38,
                        fontWeight: FontWeight.normal,
                        letterSpacing: 0,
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
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.blueAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text(
                    'Apply',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          if (_couponError.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Text(
                _couponError,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          if (_appliedCoupon != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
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
    ).animate().fadeIn(delay: 300.ms);
  }

  Widget _buildPriceSummary() {
    final gb = _selectedPlan!['storageGB'] ?? 0;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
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
              Icon(
                Icons.receipt_long_rounded,
                color: Colors.blueAccent,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Price Summary',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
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
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Colors.white12),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              Text(
                '₹${_totalPrice.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent,
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: 100.ms).scale(begin: const Offset(0.97, 0.97));
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 14, color: Colors.white60)),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: valueColor ?? Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildPurchaseButton() {
    final isReady = _selectedPlan != null && !_isProcessing;
    return Container(
      height: 58,
      decoration: BoxDecoration(
        gradient: isReady
            ? LinearGradient(
                colors: [Colors.blue.shade600, Colors.blue.shade900],
              )
            : null,
        color: isReady ? null : Colors.grey.shade300,
        borderRadius: BorderRadius.circular(16),
        boxShadow: isReady
            ? [
                BoxShadow(
                  color: Colors.blue.shade700.withOpacity(0.4),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: ElevatedButton(
        onPressed: isReady ? _startPayment : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isProcessing
            ? const SizedBox(
                height: 22,
                width: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.lock_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    _selectedPlan == null
                        ? 'Select a Plan to Continue'
                        : 'Pay ₹${_totalPrice.toStringAsFixed(0)} Securely',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isReady ? Colors.white : Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
      ),
    ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.2);
  }
}
