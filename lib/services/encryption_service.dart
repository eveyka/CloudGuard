import 'dart:convert';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Client-side AES-256-CBC encryption helper for sensitive vault text
/// (passwords, notes). Uses a `enc:v1:` prefix so legacy unencrypted
/// records remain readable without breaking existing data.
class EncryptionService {
  static final EncryptionService _instance = EncryptionService._internal();
  factory EncryptionService() => _instance;
  EncryptionService._internal();

  static const _keyStorageKey = 'cg_master_aes_key_v1';
  static const _prefix = 'enc:v1:';
  static const _storage = FlutterSecureStorage();

  enc.Key? _cachedKey;

  Future<enc.Key> _getOrCreateKey() async {
    if (_cachedKey != null) return _cachedKey!;
    String? stored = await _storage.read(key: _keyStorageKey);
    if (stored == null || stored.isEmpty) {
      final newKey = enc.Key.fromSecureRandom(32);
      stored = base64Encode(newKey.bytes);
      await _storage.write(key: _keyStorageKey, value: stored);
      _cachedKey = newKey;
      return newKey;
    }
    _cachedKey = enc.Key(Uint8List.fromList(base64Decode(stored)));
    return _cachedKey!;
  }

  Future<String> encryptText(String plainText) async {
    if (plainText.isEmpty || plainText.startsWith(_prefix)) return plainText;
    try {
      final key = await _getOrCreateKey();
      final iv = enc.IV.fromSecureRandom(16);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      final encrypted = encrypter.encrypt(plainText, iv: iv);
      return '$_prefix${iv.base64}:${encrypted.base64}';
    } catch (_) {
      return plainText;
    }
  }

  Future<String> decryptText(String value) async {
    if (!value.startsWith(_prefix)) return value;
    try {
      final rest = value.substring(_prefix.length);
      final colonIdx = rest.indexOf(':');
      if (colonIdx <= 0) return value;
      final ivB64 = rest.substring(0, colonIdx);
      final cipherB64 = rest.substring(colonIdx + 1);
      final key = await _getOrCreateKey();
      final iv = enc.IV.fromBase64(ivB64);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      return encrypter.decrypt64(cipherB64, iv: iv);
    } catch (_) {
      return value;
    }
  }
}
