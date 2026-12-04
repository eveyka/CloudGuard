import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String releaseTitle;
  final String releaseNotes;
  final String downloadUrl;
  final String assetName;
  final int assetSizeBytes;
  final DateTime? publishedAt;
  final bool hasUpdate;

  AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseTitle,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.assetName,
    required this.assetSizeBytes,
    required this.hasUpdate,
    this.publishedAt,
  });
}

class UpdateService {
  static const String currentVersion = '1.0.0';
  static const String githubRepo = 'jupiterbania/CloudGuard';
  static const String _latestReleaseUrl =
      'https://api.github.com/repos/$githubRepo/releases/latest';
  static const String _skippedVersionKey = 'skipped_update_version';

  static final UpdateService _instance = UpdateService._internal();
  factory UpdateService() => _instance;
  UpdateService._internal();

  final Dio _dio = Dio();

  String _normalizeVersion(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^[vV]'), '');
    return cleaned.split('+').first.split('-').first;
  }

  bool isNewerVersion(String remote, String local) {
    final rParts = _normalizeVersion(remote).split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final lParts = _normalizeVersion(local).split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final maxLen = rParts.length > lParts.length ? rParts.length : lParts.length;

    for (int i = 0; i < maxLen; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final l = i < lParts.length ? lParts[i] : 0;
      if (r > l) return true;
      if (r < l) return false;
    }
    return false;
  }

  String _preferredAbiKeyword() {
    final v = Platform.version.toLowerCase();
    if (v.contains('arm64') || v.contains('aarch64')) return 'arm64-v8a';
    if (v.contains('x86_64') || v.contains('x64')) return 'x86_64';
    if (v.contains('arm')) return 'armeabi-v7a';
    return 'arm64-v8a';
  }

  Map<String, dynamic>? _pickBestApkAsset(List<dynamic> assets) {
    final apkAssets = assets
        .whereType<Map<String, dynamic>>()
        .where((a) => (a['name'] ?? '').toString().toLowerCase().endsWith('.apk'))
        .toList();
    if (apkAssets.isEmpty) return null;

    final abi = _preferredAbiKeyword();
    for (final a in apkAssets) {
      final name = (a['name'] ?? '').toString().toLowerCase();
      if (name.contains(abi)) return a;
    }
    for (final a in apkAssets) {
      final name = (a['name'] ?? '').toString().toLowerCase();
      if (name.contains('universal') || name.contains('release')) return a;
    }
    return apkAssets.first;
  }

  Future<AppUpdateInfo?> checkForUpdates({bool respectSkipped = false}) async {
    final res = await http.get(
      Uri.parse(_latestReleaseUrl),
      headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'CloudGuard-App',
      },
    );

    if (res.statusCode == 404) {
      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        releaseTitle: 'No Releases Published Yet',
        releaseNotes: 'Push a release with an APK asset to GitHub Releases to enable updates.',
        downloadUrl: '',
        assetName: '',
        assetSizeBytes: 0,
        hasUpdate: false,
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('GitHub check failed (${res.statusCode})');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = (data['tag_name'] ?? '').toString();
    final latest = _normalizeVersion(tag);
    final hasNewer = latest.isNotEmpty && isNewerVersion(latest, currentVersion);

    if (respectSkipped && hasNewer) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_skippedVersionKey) == latest) {
        return null;
      }
    }

    final assets = (data['assets'] as List?) ?? [];
    final asset = _pickBestApkAsset(assets);

    return AppUpdateInfo(
      currentVersion: currentVersion,
      latestVersion: latest.isEmpty ? currentVersion : latest,
      releaseTitle: (data['name'] ?? 'CloudGuard v$latest').toString(),
      releaseNotes: (data['body'] ?? 'Bug fixes and performance improvements.').toString(),
      downloadUrl: (asset?['browser_download_url'] ?? '').toString(),
      assetName: (asset?['name'] ?? '').toString(),
      assetSizeBytes: (asset?['size'] as num?)?.toInt() ?? 0,
      publishedAt: DateTime.tryParse((data['published_at'] ?? '').toString()),
      hasUpdate: hasNewer && asset != null,
    );
  }

  Future<String> getApkSavePath(AppUpdateInfo info) async {
    final dir = await getApplicationSupportDirectory();
    final updatesDir = Directory('${dir.path}/updates');
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }
    final safeName = info.assetName.isNotEmpty
        ? info.assetName
        : 'cloudguard_${info.latestVersion}.apk';
    return '${updatesDir.path}/$safeName';
  }

  Future<String?> getExistingValidApkPath(AppUpdateInfo info) async {
    if (info.downloadUrl.isEmpty) return null;
    final savePath = await getApkSavePath(info);
    final file = File(savePath);
    if (!await file.exists()) return null;

    final len = await file.length();
    if (info.assetSizeBytes > 0 && len != info.assetSizeBytes) {
      return null;
    }
    if (len < 100000) return null;
    return savePath;
  }

  Future<String> downloadUpdate(
    AppUpdateInfo info, {
    bool forceRedownload = false,
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    if (info.downloadUrl.isEmpty) {
      throw Exception('No APK asset found in the latest GitHub release.');
    }

    final savePath = await getApkSavePath(info);
    final file = File(savePath);

    if (forceRedownload && await file.exists()) {
      await file.delete();
    }

    // Return cached file if already complete and valid
    if (!forceRedownload) {
      final existing = await getExistingValidApkPath(info);
      if (existing != null) return existing;
    }

    final tempPath = '$savePath.part';
    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    await _dio.download(
      info.downloadUrl,
      tempPath,
      cancelToken: cancelToken,
      onReceiveProgress: (received, total) {
        final effectiveTotal = total > 0 ? total : info.assetSizeBytes;
        onProgress?.call(received, effectiveTotal);
      },
      options: Options(
        headers: {'User-Agent': 'CloudGuard-App'},
        followRedirects: true,
      ),
    );

    final downloadedSize = await tempFile.length();
    if (info.assetSizeBytes > 0 && downloadedSize != info.assetSizeBytes) {
      await tempFile.delete();
      throw Exception('Downloaded APK verification failed (size mismatch). Please re-download.');
    }

    if (await file.exists()) {
      await file.delete();
    }
    await tempFile.rename(savePath);
    return savePath;
  }

  Future<void> installApk(String filePath) async {
    if (Platform.isAndroid) {
      final status = await Permission.requestInstallPackages.status;
      if (!status.isGranted) {
        final requested = await Permission.requestInstallPackages.request();
        if (!requested.isGranted) {
          throw Exception('Please allow "Install unknown apps" permission to install the update.');
        }
      }
    }

    final result = await OpenFilex.open(
      filePath,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw Exception(result.message.isNotEmpty ? result.message : 'Could not open APK installer.');
    }
  }

  Future<void> skipVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skippedVersionKey, _normalizeVersion(version));
  }

  Future<void> clearSkippedVersion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_skippedVersionKey);
  }
}
