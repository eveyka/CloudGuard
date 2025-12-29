import 'package:flutter/services.dart';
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
  late SharedPreferences _prefs;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();
    _initialized = true;
  }

  bool get isLockEnabled => _prefs.getBool('is_app_lock_enabled') ?? false;

  LockType get lockType {
    final typeStr = _prefs.getString('app_lock_type');
    if (typeStr == 'pin') return LockType.pin;
    return LockType.system;
  }

  String? get storedPin => _prefs.getString('app_lock_pin');

  Future<void> setLockEnabled(bool enabled) async {
    await _prefs.setBool('is_app_lock_enabled', enabled);
  }

  Future<void> setLockType(LockType type) async {
    await _prefs.setString(
        'app_lock_type', type == LockType.pin ? 'pin' : 'system');
  }

  Future<void> setPin(String pin) async {
    await _prefs.setString('app_lock_pin', pin);
  }

  Future<bool> authenticateWithSystem() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics ||
          await _localAuth.isDeviceSupported();

      if (!canCheck) {
        // Fallback or error if device doesn't support
        return false;
      }

      return await _localAuth.authenticate(
        localizedReason: 'Please authenticate to access Personal Cloud',
      );
    } catch (e) {
      // Catch PlatformException (including LocalAuthException) and others
      print('Authentication Error: $e');
      return false;
    }
  }

  bool authenticateWithPin(String inputPin) {
    return inputPin == storedPin;
  }
}
