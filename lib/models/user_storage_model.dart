import 'package:cloud_firestore/cloud_firestore.dart';

class UserStorageInfo {
  final int usedStorage;
  final int maxStorage;
  final int baseStorage;
  final String planName;
  final String billingCycle;
  final int storageGB;
  final DateTime? planPurchasedAt;
  final DateTime? planExpiresAt;
  final DateTime? gracePeriodExpiresAt;
  final String planStatus;
  final bool isAdminCustom;

  UserStorageInfo({
    required this.usedStorage,
    required this.maxStorage,
    required this.baseStorage,
    this.planName = 'Free Tier',
    this.billingCycle = 'none',
    this.storageGB = 0,
    this.planPurchasedAt,
    this.planExpiresAt,
    this.gracePeriodExpiresAt,
    this.planStatus = 'free',
    this.isAdminCustom = false,
  });

  /// Is the plan currently expired (i.e. beyond planExpiresAt)
  bool get isExpired {
    if (planExpiresAt == null) return false;
    return DateTime.now().isAfter(planExpiresAt!);
  }

  /// Is the user currently in their 30-day (1 month) grace period after plan expiry
  bool get isInGracePeriod {
    if (!isExpired) return false;
    if (gracePeriodExpiresAt == null) {
      // Default grace period is 30 days after planExpiresAt
      final defaultGrace = planExpiresAt!.add(const Duration(days: 30));
      return DateTime.now().isBefore(defaultGrace);
    }
    return DateTime.now().isBefore(gracePeriodExpiresAt!);
  }

  /// Has the 1-month grace period expired without renewal?
  bool get isGracePeriodExpired {
    if (planExpiresAt == null) return false;
    final graceExpiry = gracePeriodExpiresAt ?? planExpiresAt!.add(const Duration(days: 30));
    return DateTime.now().isAfter(graceExpiry);
  }

  /// Available storage in bytes (never negative)
  int get availableStorage {
    final available = maxStorage - usedStorage;
    return available < 0 ? 0 : available;
  }

  /// Is the user exceeding their allowed storage capacity?
  bool get isOverCapacity => usedStorage > maxStorage;

  /// Percentage of storage used (0.0 to 1.0)
  double get usagePercentage {
    if (maxStorage <= 0) return 0.0;
    return (usedStorage / maxStorage).clamp(0.0, 1.0);
  }

  /// Percentage string formatted, e.g. "45%"
  String get usagePercentageText => '${(usagePercentage * 100).toStringAsFixed(0)}%';

  /// Days remaining before plan expires (for active paid plans)
  int get planDaysRemaining {
    if (planExpiresAt == null) return 0;
    final diff = planExpiresAt!.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff + 1;
  }

  /// Days remaining in 30-day grace period before extra storage is permanently deleted
  int get gracePeriodDaysRemaining {
    if (!isInGracePeriod) return 0;
    final graceExpiry = gracePeriodExpiresAt ?? (planExpiresAt?.add(const Duration(days: 30)) ?? DateTime.now());
    final diff = graceExpiry.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff + 1;
  }

  factory UserStorageInfo.fromFirestore(Map<String, dynamic>? data, {int defaultBaseBytes = 100 * 1024 * 1024}) {
    if (data == null) {
      return UserStorageInfo(
        usedStorage: 0,
        maxStorage: defaultBaseBytes,
        baseStorage: defaultBaseBytes,
      );
    }

    final maxBytes = (data['maxStorage'] ?? defaultBaseBytes) as int;
    final usedBytes = (data['usedStorage'] ?? 0) as int;
    final baseBytes = (data['baseStorage'] ?? defaultBaseBytes) as int;

    DateTime? purchasedAt;
    if (data['planPurchasedAt'] is Timestamp) {
      purchasedAt = (data['planPurchasedAt'] as Timestamp).toDate();
    }

    DateTime? expiresAt;
    if (data['planExpiresAt'] is Timestamp) {
      expiresAt = (data['planExpiresAt'] as Timestamp).toDate();
    }

    DateTime? graceExpiresAt;
    if (data['gracePeriodExpiresAt'] is Timestamp) {
      graceExpiresAt = (data['gracePeriodExpiresAt'] as Timestamp).toDate();
    } else if (expiresAt != null) {
      graceExpiresAt = expiresAt.add(const Duration(days: 30));
    }

    final planName = (data['currentPlan'] ?? data['planName'] ?? (maxBytes > defaultBaseBytes ? 'Upgraded Plan' : 'Free Tier')) as String;
    final billingCycle = (data['billingCycle'] ?? (expiresAt != null ? 'monthly' : 'none')) as String;
    final storageGB = (data['storageGB'] ?? (maxBytes ~/ (1024 * 1024 * 1024))) as int;
    final status = (data['planStatus'] ?? 'active') as String;
    final isAdminCustom = (data['adminCustomStorage'] ?? false) as bool;

    return UserStorageInfo(
      usedStorage: usedBytes,
      maxStorage: maxBytes,
      baseStorage: baseBytes,
      planName: planName,
      billingCycle: billingCycle,
      storageGB: storageGB,
      planPurchasedAt: purchasedAt,
      planExpiresAt: expiresAt,
      gracePeriodExpiresAt: graceExpiresAt,
      planStatus: status,
      isAdminCustom: isAdminCustom,
    );
  }
}
