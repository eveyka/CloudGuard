import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LockType { system, pin }

class LockService {
  static final LockService _instance = LockService._internal();

  factory LockService() {
    return _instance;
  }

  LockService._internal();

  final LocalAuthentication _localAuth = LocalAuthentication();
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  late SharedPreferences _prefs;
  String? _cachedPin;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();
    
    // Migrate legacy plaintext PIN from SharedPreferences to FlutterSecureStorage
    _cachedPin = await _secureStorage.read(key: 'app_lock_pin');
    final legacyPin = _prefs.getString('app_lock_pin');
    if (_cachedPin == null && legacyPin != null && legacyPin.isNotEmpty) {
      _cachedPin = legacyPin;
      await _secureStorage.write(key: 'app_lock_pin', value: legacyPin);
      await _prefs.remove('app_lock_pin');
    }
    
    _initialized = true;
  }

  bool get isLockEnabled => _prefs.getBool('is_app_lock_enabled') ?? false;

  LockType get lockType {
    final typeStr = _prefs.getString('app_lock_type');
    if (typeStr == 'pin') return LockType.pin;
    return LockType.system;
  }

  String? get storedPin => _cachedPin ?? _prefs.getString('app_lock_pin');

  Future<void> setLockEnabled(bool enabled) async {
    await _prefs.setBool('is_app_lock_enabled', enabled);
  }

  Future<void> setLockType(LockType type) async {
    await _prefs.setString(
      'app_lock_type',
      type == LockType.pin ? 'pin' : 'system',
    );
  }

  Future<void> setPin(String pin) async {
    _cachedPin = pin;
    await _secureStorage.write(key: 'app_lock_pin', value: pin);
    await _prefs.remove('app_lock_pin');
  }

  Future<bool> canAuthenticateWithBiometrics() async {
    try {
      return await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();
    } catch (e) {
      return false;
    }
  }

  Future<bool> authenticateWithSystem({
    String reason = 'Please authenticate to access Personal Cloud',
  }) async {
    try {
      final canCheck = await canAuthenticateWithBiometrics();

      if (!canCheck) {
        // Fallback or error if device doesn't support
        return false;
      }

      // Ensure any previous or lingering authentication is stopped cleanly
      try {
        await _localAuth.stopAuthentication();
      } catch (_) {}

      return await _localAuth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      // Catch PlatformException (including LocalAuthException) and others
      debugPrint('Authentication Error: $e');
      return false;
    }
  }

  bool authenticateWithPin(String inputPin) {
    return inputPin == storedPin;
  }

  /// Whether biometric quick-unlock is enabled for individual protected categories & hidden folders.
  bool get isCategoryBiometricsEnabled =>
      _prefs.getBool('is_category_biometrics_enabled') ?? true;

  Future<void> setCategoryBiometricsEnabled(bool enabled) async {
    await _prefs.setBool('is_category_biometrics_enabled', enabled);
  }

  /// Whether Calculator Disguise mode is enabled for hidden vaults.
  bool get isCalculatorVaultEnabled =>
      _prefs.getBool('is_calculator_vault_enabled') ?? false;

  Future<void> setCalculatorVaultEnabled(bool enabled) async {
    await _prefs.setBool('is_calculator_vault_enabled', enabled);
  }

  /// Optional Decoy PIN for stealth / duress situations.
  String? get decoyPin => _prefs.getString('decoy_vault_pin');

  Future<void> setDecoyPin(String? pin) async {
    if (pin == null || pin.isEmpty) {
      await _prefs.remove('decoy_vault_pin');
    } else {
      await _prefs.setString('decoy_vault_pin', pin);
    }
  }

  /// Helper to trigger direct biometric authentication for a specific category or folder.
  Future<bool> authenticateForCategory({required String categoryTitle}) async {
    if (!isCategoryBiometricsEnabled) return false;
    final canAuth = await canAuthenticateWithBiometrics();
    if (!canAuth) return false;
    return await authenticateWithSystem(
      reason: 'Scan biometric to unlock $categoryTitle',
    );
  }
}
