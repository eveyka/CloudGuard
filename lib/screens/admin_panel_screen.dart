import 'package:flutter/material.dart';
import 'package:personalcloud/services/firestore_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_animate/flutter_animate.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final FirestoreService _firestoreService = FirestoreService();
  final _monthlyPriceController = TextEditingController();
  final _yearlyPriceController = TextEditingController();
  final _couponCodeController = TextEditingController();
  final _discountController = TextEditingController();

  bool _offersAllowed = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    // Initial load will be handled by StreamBuilder in build,
    // but we can pre-set controllers if data exists
  }

  Future<void> _savePrices() async {
    setState(() => _isSaving = true);
    try {
      await _firestoreService.updateAppSettings({
        'monthly_price': double.tryParse(_monthlyPriceController.text) ?? 20.0,
        'yearly_price': double.tryParse(_yearlyPriceController.text) ?? 99.0,
        'offers_allowed': _offersAllowed,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Settings updated successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error updating settings: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _addCoupon() async {
    if (_couponCodeController.text.isEmpty || _discountController.text.isEmpty)
      return;

    try {
      await _firestoreService.addCoupon({
        'code': _couponCodeController.text.trim().toUpperCase(),
        'discount': double.tryParse(_discountController.text) ?? 0.0,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _couponCodeController.clear();
      _discountController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Coupon added'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error adding coupon: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        title: const Text(
          'Admin Control Panel',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: _firestoreService.getAppSettings(),
        builder: (context, snapshot) {
          if (snapshot.hasData && snapshot.data!.exists) {
            final data = snapshot.data!.data() as Map<String, dynamic>;
            if (!_isSaving) {
              _monthlyPriceController.text = (data['monthly_price'] ?? 20.0)
                  .toString();
              _yearlyPriceController.text = (data['yearly_price'] ?? 99.0)
                  .toString();
              _offersAllowed = data['offers_allowed'] ?? true;
            }
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionTitle('Pricing & Offers'),
                _buildPricingCard(),
                const SizedBox(height: 32),
                _buildSectionTitle('Coupons & Discounts'),
                _buildCouponManager(),
                const SizedBox(height: 32),
                _buildActiveCouponsList(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.blueGrey,
        ),
      ),
    );
  }

  Widget _buildPricingCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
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
          _buildTextField(
            'Monthly Price (per GB)',
            _monthlyPriceController,
            Icons.calendar_month,
          ),
          const SizedBox(height: 16),
          _buildTextField(
            'Yearly Price (per GB)',
            _yearlyPriceController,
            Icons.event_available,
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text(
              'Allow Offers',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Enable special discounts for users'),
            value: _offersAllowed,
            onChanged: (val) => setState(() => _offersAllowed = val),
            secondary: Icon(
              Icons.local_offer_rounded,
              color: _offersAllowed ? Colors.orange : Colors.grey,
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isSaving ? null : _savePrices,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isSaving
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      'Save Changes',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: 0.1);
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    IconData icon,
  ) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
    );
  }

  Widget _buildCouponManager() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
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
            children: [
              Expanded(
                child: _buildTextField(
                  'Coupon Code',
                  _couponCodeController,
                  Icons.qr_code,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildTextField(
                  'Discount %',
                  _discountController,
                  Icons.percent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: _addCoupon,
              icon: const Icon(Icons.add),
              label: const Text(
                'Create Coupon',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.blue.shade700),
                foregroundColor: Colors.blue.shade700,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.1);
  }

  Widget _buildActiveCouponsList() {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _firestoreService.getCoupons(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return const Center(
            child: Text(
              'No active coupons',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        final coupons = snapshot.data!;
        return Column(
          children: coupons
              .map(
                (coupon) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: ListTile(
                    leading: const Icon(
                      Icons.confirmation_num_rounded,
                      color: Colors.blue,
                    ),
                    title: Text(
                      coupon['code'],
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                    ),
                    subtitle: Text('${coupon['discount']}% Discount'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () =>
                          _firestoreService.deleteCoupon(coupon['id']),
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    ).animate().fadeIn(delay: 400.ms);
  }
}
