import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String code;
  final String message;

  ApiException(this.code, this.message);

  @override
  String toString() => message;
}

class CloudGuardUser {
  final String uid;
  final String? email;
  final String? displayName;
  final String? photoURL;
  final String? username;
  final bool emailVerified;
  final int storageUsed;
  final int storageLimit;
  final bool isAdmin;
  final Map<String, dynamic> extra;

  CloudGuardUser({
    required this.uid,
    this.email,
    this.displayName,
    this.photoURL,
    this.username,
    this.emailVerified = true,
    this.storageUsed = 0,
    this.storageLimit = 5368709120,
    this.isAdmin = false,
    this.extra = const {},
  });

  factory CloudGuardUser.fromJson(Map<String, dynamic> json) {
    return CloudGuardUser(
      uid: (json['uid'] ?? '').toString(),
      email: json['email']?.toString(),
      displayName: (json['displayName'] ?? json['display_name'])?.toString(),
      photoURL: (json['photoURL'] ?? json['photoUrl'])?.toString(),
      username: (json['username'] ?? json['uniqueId'])?.toString(),
      emailVerified: json['emailVerified'] != false,
      storageUsed: (json['storageUsed'] as num?)?.toInt() ?? 0,
      storageLimit: (json['storageLimit'] as num?)?.toInt() ?? 5368709120,
      isAdmin: json['isAdmin'] == true,
      extra: json,
    );
  }

  Map<String, dynamic> toJson() => {
        ...extra,
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'photoURL': photoURL,
        'username': username,
        'emailVerified': emailVerified,
        'storageUsed': storageUsed,
        'storageLimit': storageLimit,
        'isAdmin': isAdmin,
      };
}

class ApiClient {
  static const String baseUrl = 'https://cloudguard-api.eveyka.workers.dev';
  static const _tokenKey = 'cf_auth_token';
  static const _userKey = 'cf_current_user';
  static const _storage = FlutterSecureStorage();

  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  String? _token;
  CloudGuardUser? _currentUser;

  String? get token => _token;
  CloudGuardUser? get currentUser => _currentUser;

  Future<void> init() async {
    _token = await _storage.read(key: _tokenKey);
    final rawUser = await _storage.read(key: _userKey);
    if (rawUser != null && rawUser.isNotEmpty) {
      try {
        _currentUser = CloudGuardUser.fromJson(
          jsonDecode(rawUser) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
  }

  Future<void> saveSession(String token, CloudGuardUser user) async {
    _token = token;
    _currentUser = user;
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
  }

  Future<void> updateCachedUser(CloudGuardUser user) async {
    _currentUser = user;
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
  }

  Future<void> clearSession() async {
    _token = null;
    _currentUser = null;
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
  }

  Map<String, String> _headers({bool jsonBody = true}) {
    final headers = <String, String>{};
    if (jsonBody) headers['Content-Type'] = 'application/json';
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final res = await http.get(Uri.parse('$baseUrl$path'), headers: _headers(jsonBody: false));
    return _decode(res);
  }

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> body) async {
    final res = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) async {
    final res = await http.put(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) async {
    final res = await http.patch(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _decode(res);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final res = await http.delete(
      Uri.parse('$baseUrl$path'),
      headers: _headers(jsonBody: false),
    );
    return _decode(res);
  }

  Future<void> uploadBytes(String objectKey, Uint8List bytes, {String contentType = 'application/octet-stream'}) async {
    final uri = Uri.parse('$baseUrl/api/r2/upload').replace(queryParameters: {'key': objectKey});
    final res = await http.put(
      uri,
      headers: {
        ..._headers(jsonBody: false),
        'Content-Type': contentType,
      },
      body: bytes,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('upload-failed', 'R2 upload failed (${res.statusCode}): ${res.body}');
    }
  }

  Future<Uint8List> downloadBytes(String objectKey) async {
    final uri = Uri.parse('$baseUrl/api/r2/download').replace(queryParameters: {'key': objectKey});
    final res = await http.get(uri, headers: _headers(jsonBody: false));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('download-failed', 'R2 download failed (${res.statusCode})');
    }
    return res.bodyBytes;
  }

  Future<void> deleteObject(String objectKey) async {
    final uri = Uri.parse('$baseUrl/api/r2/object').replace(queryParameters: {'key': objectKey});
    final res = await http.delete(uri, headers: _headers(jsonBody: false));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('delete-failed', 'R2 delete failed (${res.statusCode})');
    }
  }

  String r2DownloadUrl(String objectKey) {
    return Uri.parse('$baseUrl/api/r2/download').replace(queryParameters: {'key': objectKey}).toString();
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic> data = {};
    if (res.body.isNotEmpty) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      }
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = (data['error'] ?? data['message'] ?? 'Request failed (${res.statusCode})').toString();
      throw ApiException('http-${res.statusCode}', msg);
    }
    return data;
  }
}
