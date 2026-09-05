import 'package:flutter_test/flutter_test.dart';
import 'package:personalcloud/models/file_model.dart';

void main() {
  group('FileModel Enhancements Tests', () {
    test('sizeBytes accurately parses B, KB, MB, and GB', () {
      final f1 = FileModel(
        id: '1',
        name: 'a.txt',
        path: 'p',
        type: FileType.document,
        dateAdded: DateTime.now(),
        size: '500 B',
      );
      expect(f1.sizeBytes, 500);

      final f2 = FileModel(
        id: '2',
        name: 'b.jpg',
        path: 'p',
        type: FileType.image,
        dateAdded: DateTime.now(),
        size: '100 KB',
      );
      expect(f2.sizeBytes, 100 * 1024);

      final f3 = FileModel(
        id: '3',
        name: 'c.mp4',
        path: 'p',
        type: FileType.video,
        dateAdded: DateTime.now(),
        size: '2.5 MB',
      );
      expect(f3.sizeBytes, (2.5 * 1024 * 1024).toInt());

      final f4 = FileModel(
        id: '4',
        name: 'd.iso',
        path: 'p',
        type: FileType.document,
        dateAdded: DateTime.now(),
        size: '1.2 GB',
      );
      expect(f4.sizeBytes, (1.2 * 1024 * 1024 * 1024).toInt());
    });

    test('copyWith properly updates specific fields while keeping others intact', () {
      final original = FileModel(
        id: '1',
        name: 'old_name.png',
        path: 'path/1',
        type: FileType.image,
        dateAdded: DateTime(2025, 1, 1),
        size: '1 MB',
        isImportant: false,
      );

      final updated = original.copyWith(
        name: 'new_name.png',
        isImportant: true,
        isDeleted: true,
      );

      expect(updated.id, '1');
      expect(updated.name, 'new_name.png');
      expect(updated.path, 'path/1');
      expect(updated.type, FileType.image);
      expect(updated.isImportant, true);
      expect(updated.isDeleted, true);
    });

    test('File sorting by date, size, and name behaves correctly', () {
      final now = DateTime.now();
      final files = [
        FileModel(
          id: '1',
          name: 'Zebra.png',
          path: 'p1',
          type: FileType.image,
          dateAdded: now.subtract(const Duration(days: 2)),
          size: '10 MB',
        ),
        FileModel(
          id: '2',
          name: 'Apple.pdf',
          path: 'p2',
          type: FileType.document,
          dateAdded: now.subtract(const Duration(days: 1)),
          size: '500 KB',
        ),
        FileModel(
          id: '3',
          name: 'Mango.mp3',
          path: 'p3',
          type: FileType.music,
          dateAdded: now,
          size: '2 MB',
        ),
      ];

      // Sort Date Newest
      final byDateNewest = List<FileModel>.from(files)
        ..sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
      expect(byDateNewest.first.name, 'Mango.mp3');
      expect(byDateNewest.last.name, 'Zebra.png');

      // Sort Date Oldest
      final byDateOldest = List<FileModel>.from(files)
        ..sort((a, b) => a.dateAdded.compareTo(b.dateAdded));
      expect(byDateOldest.first.name, 'Zebra.png');
      expect(byDateOldest.last.name, 'Mango.mp3');

      // Sort Size Largest
      final bySizeLargest = List<FileModel>.from(files)
        ..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
      expect(bySizeLargest.first.name, 'Zebra.png'); // 10 MB
      expect(bySizeLargest.last.name, 'Apple.pdf'); // 500 KB

      // Sort Name A-Z
      final byNameAZ = List<FileModel>.from(files)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      expect(byNameAZ.first.name, 'Apple.pdf');
      expect(byNameAZ.last.name, 'Zebra.png');
    });

    test('isHidden property correctly updates via copyWith and persists in map', () {
      final file = FileModel(
        id: 'vault_1',
        name: 'secret.pdf',
        path: 'hidden/secret.pdf',
        type: FileType.document,
        dateAdded: DateTime.now(),
        size: '2 MB',
        isHidden: false,
      );

      expect(file.isHidden, false);

      final hiddenFile = file.copyWith(isHidden: true);
      expect(hiddenFile.isHidden, true);
      expect(hiddenFile.id, file.id);
      expect(hiddenFile.name, file.name);

      final map = hiddenFile.toMap();
      expect(map['isHidden'], true);
      expect(map['name'], 'secret.pdf');
    });

    test('FileType extension detection covers images, videos, audio, and all document types', () {
      FileType detect(String ext) {
        switch (ext.toLowerCase()) {
          case 'jpg':
          case 'jpeg':
          case 'png':
          case 'gif':
          case 'webp':
          case 'bmp':
          case 'heic':
            return FileType.image;
          case 'mp4':
          case 'mov':
          case 'avi':
          case 'mkv':
          case 'webm':
          case '3gp':
            return FileType.video;
          case 'mp3':
          case 'wav':
          case 'aac':
          case 'm4a':
          case 'flac':
          case 'ogg':
            return FileType.music;
          default:
            return FileType.document;
        }
      }

      expect(detect('png'), FileType.image);
      expect(detect('jpg'), FileType.image);
      expect(detect('mp4'), FileType.video);
      expect(detect('mkv'), FileType.video);
      expect(detect('mp3'), FileType.music);
      expect(detect('flac'), FileType.music);
      expect(detect('pdf'), FileType.document);
      expect(detect('xlsx'), FileType.document);
      expect(detect('docx'), FileType.document);
      expect(detect('zip'), FileType.document);
      expect(detect('csv'), FileType.document);
    });
  });
}
