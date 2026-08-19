import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:personalcloud/services/encryption_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});

  group('Zero-Knowledge E2EE Cryptographic Tests', () {
    final encryptionService = EncryptionService.instance;
    const testUserId = 'test_user_uid_12345';

    test('Master Key Derivation', () async {
      final key = await encryptionService.getMasterKey(testUserId);
      expect(key.bytes.length, equals(32)); // 256 bits
    });

    test('Text Encryption and Decryption Roundtrip', () async {
      const originalText = 'CloudGuard-Military-Grade-Zero-Knowledge-E2EE-Vault-Secret-12345!';
      final encryptedBase64 = await encryptionService.encryptText(originalText, testUserId);
      expect(encryptedBase64, isNot(equals(originalText)));

      final decrypted = await encryptionService.decryptText(encryptedBase64, testUserId);
      expect(decrypted, equals(originalText));
    });

    test('Binary Image/File Bytes Encryption and Decryption Roundtrip', () async {
      final rawBytes = Uint8List.fromList(List.generate(1024, (i) => (i * 7) % 256));
      final encryptedBytes = await encryptionService.encryptBytes(rawBytes, testUserId);

      // Ciphertext length must exceed plaintext by at least IV (16B) + PKCS7 block padding (16B)
      expect(encryptedBytes.length, greaterThan(rawBytes.length));

      final decryptedBytes = await encryptionService.decryptBytes(encryptedBytes, testUserId);
      expect(decryptedBytes, equals(rawBytes));
    });

    test('12-Word Recovery Phrase Generation and Restore', () async {
      final phrase = await encryptionService.getRecoveryPhrase(testUserId);
      expect(phrase.length, equals(12));
      for (final word in phrase) {
        expect(word.isNotEmpty, isTrue);
      }

      final restored = await encryptionService.restoreFromRecoveryPhrase(phrase, testUserId);
      expect(restored, isTrue);
    });
  });
}
