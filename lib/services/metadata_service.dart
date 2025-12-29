import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:id3/id3.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

class MetadataService {
  static final MetadataService _instance = MetadataService._internal();
  factory MetadataService() => _instance;
  MetadataService._internal();

  final Map<String, String> _artworkCache = {};

  Future<String?> extractArtworkIterative(String url, String fileId) async {
    // Check memory cache first
    if (_artworkCache.containsKey(fileId)) {
      return _artworkCache[fileId];
    }

    try {
      // 1. Get temp file path
      final tempDir = await getTemporaryDirectory();
      final tempFile = File(path.join(tempDir.path, 'art_$fileId.jpg'));

      if (await tempFile.exists()) {
        _artworkCache[fileId] = tempFile.path;
        return tempFile.path;
      }

      // 2. Fetch first chunk to determine ID3 size
      // ID3v2 header is 10 bytes.
      // We fetch a bit more just in case.
      final headResponse = await http.get(
        Uri.parse(url),
        headers: {'Range': 'bytes=0-128'},
      );

      if (headResponse.statusCode != 206 && headResponse.statusCode != 200) {
        return null;
      }

      final bytes = headResponse.bodyBytes;
      if (bytes.length < 10) return null;

      // Check for 'ID3' identifier
      if (String.fromCharCodes(bytes.sublist(0, 3)) != 'ID3') {
        // Not ID3v2
        return null;
      }

      // Calculate size
      // The ID3v2 tag size is encoded with four bytes where the most significant
      // bit (bit 7) is set to zero in every byte, making a total of 28 bits.
      // The zero is ignored.
      int size = 0;
      size = (bytes[6] & 0x7F) << 21;
      size |= (bytes[7] & 0x7F) << 14;
      size |= (bytes[8] & 0x7F) << 7;
      size |= (bytes[9] & 0x7F);

      // Add 10 bytes for header
      int totalTagSize = size + 10;

      // 3. Fetch the full ID3 tag
      final tagResponse = await http.get(
        Uri.parse(url),
        headers: {'Range': 'bytes=0-${totalTagSize - 1}'},
      );

      if (tagResponse.statusCode != 206 && tagResponse.statusCode != 200) {
        return null;
      }

      final tagBytes = tagResponse.bodyBytes;
      
      // Parse with id3 package
      final mp3 = MP3Instance(tagBytes);
      if (mp3.parseTagsSync()) {
         final meta = mp3.getMetaTags();
         if (meta != null && meta['APIC'] != null) {
           final apic = meta['APIC'];
           // APIC usually returns a Map or object depending on implementation?
           // The id3 package doc says:
           // "APIC": { "mime": "image/jpeg", "textEncoding": "0", "picType": "0", "desc": "", "base64": "..." }
           
           if (apic is Map && apic['base64'] != null) {
              final base64Image = apic['base64'] as String;
              final imageBytes = base64Decode(base64Image);
              
              await tempFile.writeAsBytes(imageBytes);
              _artworkCache[fileId] = tempFile.path;
              return tempFile.path;
           }
         }
      }
      
      return null;
    } catch (e) {
      print('Error extracting artwork: $e');
      return null;
    }
  }
}
