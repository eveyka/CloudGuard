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

  double _selectedGB = 1.0;
  bool _isMonthly = true;
  bool _isProcessing = false;

  double _monthlyPrice = 20.0;
  double _yearlyPrice = 99.0;
  bool _offersAllowed = true;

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
    final snapshot = await FirebaseFirestore.instance
        .collection('settings')
        .doc('app_config')
        .get();
    if (snapshot.exists) {
      final data = snapshot.data()!;
      setState(() {
        _monthlyPrice = (data['monthly_price'] ?? 20.0).toDouble();
        _yearlyPrice = (data['yearly_price'] ?? 99.0).toDouble();
        _offersAllowed = data['offers_allowed'] ?? true;
      });
    }
  }

  @override
  void dispose() {
    _razorpay.clear();
    _couponController.dispose();
    super.dispose();
  }

  int get _basePrice {
    double rate = _isMonthly ? _monthlyPrice : _yearlyPrice;
    return (_selectedGB * rate).toInt();
  }

  int get _discountAmount {
    if (_appliedCoupon == null) return 0;
    double discountPct = (_appliedCoupon!['discount'] ?? 0.0).toDouble();
    return (_basePrice * (discountPct / 100)).toInt();
  }

  int get _totalPrice {
    return _basePrice - _discountAmount;
  }

  Future<void> _applyCoupon() async {
    final code = _couponController.text.trim().toUpperCase();
    if (code.isEmpty) return;

    final snapshot = await FirebaseFirestore.instance
        .collection('coupons')
        .where('code', isEqualTo: code)
        .get();

    if (snapshot.docs.isNotEmpty) {
      setState(() {
        _appliedCoupon = snapshot.docs.first.data();
        _appliedCoupon!['id'] = snapshot.docs.first.id;
        _couponError = '';
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Coupon applied!'),
            backgroundColor: Colors.green,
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
    if (user != null) {
      int additionalBytes = (_selectedGB * 1024 * 1024 * 1024).toInt();
      await _firestoreService.upgradeStorage(user.uid, additionalBytes);

      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Storage upgraded by ${_selectedGB.toInt()} GB successfully!',
            ),
            backgroundColor: Colors.green,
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
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _handleExternalWallet(ExternalWalletResponse response) {}

  void _startPayment() {
    setState(() => _isProcessing = true);

    var options = {
      'key': 'rzp_live_Rp8IAc2CPYiUvo',
      'amount': _totalPrice * 100, // Amount in paise
      'name': 'CloudGuard Storage',
      'description':
          '${_selectedGB.toInt()} GB Storage Plan (${_isMonthly ? 'Monthly' : 'Yearly'})',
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
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          'Upgrade Storage',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoCard(),
            const SizedBox(height: 32),
            const Text(
              'Select Storage Amount',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            _buildGBSelector(),
            const SizedBox(height: 32),
            const Text(
              'Choose Billing Cycle',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 16),
            _buildBillingToggle(),
            if (_offersAllowed) ...[
              const SizedBox(height: 32),
              const Text(
                'Have a Coupon?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 16),
              _buildCouponField(),
            ],
            const SizedBox(height: 48),
            _buildPriceSummary(),
            const SizedBox(height: 32),
            _buildPurchaseButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blue.shade700, Colors.blue.shade900],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.cloud_upload_rounded,
              color: Colors.white,
              size: 32,
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'More Space, More Memories',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Upgrade your storage to keep more photos, videos, and documents safely.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: 0.1);
  }

  Widget _buildGBSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Storage Size',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                '${_selectedGB.toInt()} GB',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.blue,
                  fontSize: 20,
                ),
              ),
            ],
          ),
          Slider(
            value: _selectedGB,
            min: 1,
            max: 100,
            divisions: 99,
            activeColor: Colors.blue.shade700,
            onChanged: (value) => setState(() => _selectedGB = value),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '1 GB',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
              Text(
                '100 GB',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: 100.ms).slideX(begin: -0.1);
  }

  Widget _buildBillingToggle() {
    return Row(
      children: [
        _buildToggleItem(
          'Monthly',
          _isMonthly,
          () => setState(() => _isMonthly = true),
        ),
        const SizedBox(width: 16),
        _buildToggleItem(
          'Yearly (Save ~60%)',
          !_isMonthly,
          () => setState(() => _isMonthly = false),
        ),
      ],
    ).animate().fadeIn(delay: 200.ms).slideX(begin: 0.1);
  }

  Widget _buildToggleItem(String label, bool isSelected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: isSelected ? Colors.blue.shade700 : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? Colors.blue.shade700 : Colors.grey.shade300,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isSelected ? Colors.white : Colors.black87,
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _couponController,
              decoration: InputDecoration(
                hintText: 'Enter Coupon Code',
                border: InputBorder.none,
                errorText: _couponError.isEmpty ? null : _couponError,
              ),
              textCapitalization: TextCapitalization.characters,
            ),
          ),
          TextButton(
            onPressed: _applyCoupon,
            child: const Text(
              'Apply',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 300.ms).slideX(begin: -0.1);
  }

  Widget _buildPriceSummary() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.blue.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          _buildSummaryRow('Plan', '${_selectedGB.toInt()} GB storage'),
          const Divider(height: 32),
          _buildSummaryRow('Base Price', '₹$_basePrice'),
          if (_appliedCoupon != null) ...[
            const SizedBox(height: 12),
            _buildSummaryRow(
              'Discount (${_appliedCoupon!['discount'] ?? 0}%)',
              '- ₹$_discountAmount',
              color: Colors.green,
            ),
          ],
          const Divider(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Amount',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                '₹$_totalPrice',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade800,
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(delay: 400.ms).scale();
  }

  Widget _buildSummaryRow(String label, String value, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildPurchaseButton() {
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: ElevatedButton(
        onPressed: _isProcessing ? null : _startPayment,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.blue.shade800,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 4,
        ),
        child: _isProcessing
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'Proceed to Payment',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
      ),
    ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.2);
  }
}
