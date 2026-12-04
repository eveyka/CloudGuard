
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

  static int _parseIntBytes(dynamic val, int fallback) {
    if (val == null) return fallback;
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) {
      final s = val.trim();
      final numDirect = int.tryParse(s);
      if (numDirect != null) return numDirect;
      final doubleDirect = double.tryParse(s);
      if (doubleDirect != null) return doubleDirect.toInt();

      final lower = s.toLowerCase();
      final match = RegExp(r'([\d.]+)\s*(gb|mb|kb|b)?').firstMatch(lower);
      if (match != null) {
        final amount = double.tryParse(match.group(1) ?? '') ?? 0.0;
        final unit = match.group(2) ?? '';
        if (unit == 'gb') return (amount * 1024 * 1024 * 1024).toInt();
        if (unit == 'mb') return (amount * 1024 * 1024).toInt();
        if (unit == 'kb') return (amount * 1024).toInt();
        return amount.toInt();
      }
    }
    return fallback;
  }

  static DateTime? _parseDateTime(dynamic val) {
    if (val == null) return null;
    if (val is DateTime) return val;
    if (val is int) {
      return val < 10000000000
          ? DateTime.fromMillisecondsSinceEpoch(val * 1000)
          : DateTime.fromMillisecondsSinceEpoch(val);
    }
    if (val is String) {
      return DateTime.tryParse(val);
    }
    return null;
  }

  static bool _parseBool(dynamic val, bool fallback) {
    if (val == null) return fallback;
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) {
      final s = val.trim().toLowerCase();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
    }
    return fallback;
  }

  factory UserStorageInfo.fromMap(Map<String, dynamic>? data) =>
      UserStorageInfo.fromFirestore(data);

  factory UserStorageInfo.fromFirestore(Map<String, dynamic>? data, {int defaultBaseBytes = 100 * 1024 * 1024}) {
    if (data == null) {
      return UserStorageInfo(
        usedStorage: 0,
        maxStorage: defaultBaseBytes,
        baseStorage: defaultBaseBytes,
      );
    }

    final maxBytes = _parseIntBytes(
      data['maxStorage'] ?? data['storageLimit'] ?? data['max_storage'] ?? data['totalStorage'],
      defaultBaseBytes,
    );
    final usedBytes = _parseIntBytes(
      data['usedStorage'] ?? data['storageUsed'] ?? data['used_storage'] ?? data['totalStorageUsed'] ?? data['storage'],
      0,
    );
    final baseBytes = _parseIntBytes(
      data['baseStorage'] ?? data['base_storage'],
      maxBytes > defaultBaseBytes ? maxBytes : defaultBaseBytes,
    );

    DateTime? purchasedAt = _parseDateTime(data['planPurchasedAt']);
    DateTime? expiresAt = _parseDateTime(data['planExpiresAt']);
    DateTime? graceExpiresAt = _parseDateTime(data['gracePeriodExpiresAt']);

    if (graceExpiresAt == null && expiresAt != null) {
      graceExpiresAt = expiresAt.add(const Duration(days: 30));
    }

    final rawPlanName = data['currentPlan'] ?? data['planName'];
    final planName = rawPlanName != null
        ? rawPlanName.toString()
        : (maxBytes > defaultBaseBytes ? 'Upgraded Plan' : 'Free Tier');

    final rawBilling = data['billingCycle'];
    final billingCycle = rawBilling != null
        ? rawBilling.toString()
        : (expiresAt != null ? 'monthly' : 'none');

    final storageGB = _parseIntBytes(data['storageGB'], maxBytes ~/ (1024 * 1024 * 1024));
    final status = (data['planStatus'] ?? 'active').toString();
    final isAdminCustom = _parseBool(data['adminCustomStorage'], false);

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
