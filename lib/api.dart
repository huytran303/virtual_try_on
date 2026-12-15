import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _configuredBaseUrl = String.fromEnvironment('API_BASE_URL');

/// Override with `--dart-define=API_BASE_URL=http://192.168.1.10:8080` on a real device.
/// The Android emulator reaches the host machine through 10.0.2.2.
String get defaultBaseUrl {
  if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
  final androidEmulator =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  return androidEmulator ? 'http://10.0.2.2:8080' : 'http://localhost:8080';
}

/// [code] is the backend error code, or NETWORK / SERVER_ERROR when no usable answer arrived.
class ApiException implements Exception {
  const ApiException(this.code, [this.fields = const {}]);

  final String code;
  final Map<String, String> fields;

  @override
  String toString() => 'ApiException($code)';
}

const ownGarmentLabel = 'Áo của bạn';

enum TryScope {
  outfit('Cả bộ trong một ảnh', 'cả bộ', 'Bộ đồ của bạn'),
  separates('Áo và quần ở hai ảnh riêng', 'cả bộ', 'Bộ đồ của bạn'),
  top('Chỉ áo', 'áo', ownGarmentLabel),
  bottom('Chỉ quần hoặc chân váy', 'quần', 'Quần / chân váy');

  const TryScope(this.choice, this.shortName, this.label);
  final String choice;
  final String shortName;
  final String label;
  String get code => name.toUpperCase();
}

class Garment {
  bool get isOutfit => category == 'MEN_OUTFIT' || category == 'WOMEN_OUTFIT';

  const Garment({
    required this.id,
    required this.name,
    required this.category,
    required this.imageUrl,
    this.description,
    this.material,
  });

  factory Garment.fromJson(Map<String, dynamic> json, String baseUrl) =>
      Garment(
        // A garment photo the user uploaded has no catalog entry: no id, name or category.
        id: json['id'] as int?,
        name: json['name'] as String? ?? ownGarmentLabel,
        category: json['category'] as String? ?? '',
        imageUrl: '$baseUrl${json['imageUrl']}',
        description: json['description'] as String?,
        material: json['material'] as String?,
      );

  final int? id;
  final String name;
  final String category;
  final String imageUrl;
  final String? description;
  final String? material;
}

class TryOnJob {
  const TryOnJob({
    required this.id,
    required this.status,
    required this.garment,
    required this.createdAt,
    this.errorCode,
    this.rating,
    this.scope = TryScope.top,
    this.bottomUrl,
  });

  factory TryOnJob.fromJson(Map<String, dynamic> json, String baseUrl) =>
      TryOnJob(
        scope: TryScope.values.firstWhere(
          (s) => s.code == json['scope'],
          orElse: () => TryScope.top,
        ),
        bottomUrl: json['bottomUrl'] == null
            ? null
            : '$baseUrl${json['bottomUrl']}',
        id: json['jobId'] as String,
        status: json['status'] as String,
        errorCode: json['errorCode'] as String?,
        garment: Garment.fromJson(
          json['garment'] as Map<String, dynamic>,
          baseUrl,
        ),
        createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
        rating: json['rating'] as String?,
      );

  final String id;
  final String status;
  final String? errorCode;

  /// OK, NOT_OK, or null when the user has not rated the result.
  final String? rating;
  final Garment garment;
  final TryScope scope;
  final String? bottomUrl;
  String get displayName => scope == TryScope.top ? garment.name : scope.label;
  final DateTime createdAt;

  bool get completed => status == 'COMPLETED';
  bool get failed => status == 'FAILED';
  bool get finished => completed || failed;
}

class AuthResult {
  const AuthResult(this.token, this.email);

  final String token;
  final String email;
}

class Api {
  Api({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      baseUrl = baseUrl ?? defaultBaseUrl;

  static const timeout = Duration(seconds: 20);
  static const uploadTimeout = Duration(seconds: 45);

  final http.Client _client;
  final String baseUrl;
  String? token;

  /// Called when the server no longer accepts [token] (expired or revoked session).
  void Function()? onUnauthenticated;

  /// For images that only their owner may load (see GarmentImage).
  Map<String, String> get authHeaders => _auth;

  Map<String, String> get _auth =>
      token == null ? {} : {'Authorization': 'Bearer $token'};

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<http.Response> _guard(
    Future<http.Response> Function() send, [
    Duration limit = timeout,
  ]) async {
    final http.Response response;
    try {
      response = await send().timeout(limit);
    } catch (_) {
      // Timeouts, DNS failures, refused connections: the request may or may not have reached the server.
      throw const ApiException('NETWORK');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }

    var code = 'SERVER_ERROR';
    var fields = <String, String>{};
    try {
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      code = body['code'] as String;
      fields = Map<String, String>.from(body['fields'] as Map? ?? {});
    } catch (_) {
      // Not our JSON error format (proxy page, empty body): keep SERVER_ERROR.
    }
    if (response.statusCode == 401 && code != 'INVALID_CREDENTIALS') {
      code = 'UNAUTHENTICATED';
      token = null;
      onUnauthenticated?.call();
    }
    throw ApiException(code, fields);
  }

  dynamic _json(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes));

  Future<AuthResult> authenticate(
    String email,
    String password, {
    required bool register,
  }) async {
    final response = await _guard(
      () => _client.post(
        _uri('/api/auth/${register ? 'register' : 'login'}'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      ),
    );
    final body = _json(response) as Map<String, dynamic>;
    return AuthResult(body['token'] as String, body['email'] as String);
  }

  Future<void> logout() =>
      _guard(() => _client.post(_uri('/api/auth/logout'), headers: _auth));

  /// Signs out every other device; this session stays valid.
  Future<void> changePassword(String current, String next) => _guard(
    () => _client.post(
      _uri('/api/auth/change-password'),
      headers: {..._auth, 'Content-Type': 'application/json'},
      body: jsonEncode({'currentPassword': current, 'newPassword': next}),
    ),
  );

  Future<void> deleteAccount(String password) => _guard(
    () => _client.delete(
      _uri('/api/auth/account'),
      headers: {..._auth, 'Content-Type': 'application/json'},
      body: jsonEncode({'password': password}),
    ),
  );

  Future<List<Garment>> garments() async {
    final response = await _guard(() => _client.get(_uri('/api/garments')));
    return [
      for (final item in _json(response) as List)
        Garment.fromJson(item as Map<String, dynamic>, baseUrl),
    ];
  }

  /// Sending the same [idempotencyKey] with the same photo and garment returns the job that already exists,
  /// so it is safe to call this again after a timeout. The garment is a catalog [garmentId] or the user's
  /// own [garmentPhoto].
  Future<TryOnJob> createTryOn(
    Uint8List photo,
    int? garmentId,
    String idempotencyKey, {
    Uint8List? garmentPhoto,
    TryScope scope = TryScope.top,
    Uint8List? bottomPhoto,
  }) async {
    final response = await _guard(() async {
      final request = http.MultipartRequest('POST', _uri('/api/try-ons'))
        ..headers.addAll({..._auth, 'Idempotency-Key': idempotencyKey})
        ..files.add(
          http.MultipartFile.fromBytes(
            'personImage',
            photo,
            filename: 'person.jpg',
          ),
        );
      request.fields['scope'] = scope.code;
      if (bottomPhoto != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'bottomImage',
            bottomPhoto,
            filename: 'bottom.jpg',
          ),
        );
      }
      if (garmentPhoto != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'garmentImage',
            garmentPhoto,
            filename: 'garment.jpg',
          ),
        );
      } else {
        request.fields['garmentId'] = '$garmentId';
      }
      return http.Response.fromStream(await _client.send(request));
    }, uploadTimeout);
    return TryOnJob.fromJson(_json(response) as Map<String, dynamic>, baseUrl);
  }

  Future<TryOnJob> job(String id) async {
    final response = await _guard(
      () => _client.get(_uri('/api/try-ons/$id'), headers: _auth),
    );
    return TryOnJob.fromJson(_json(response) as Map<String, dynamic>, baseUrl);
  }

  Future<List<TryOnJob>> history() async {
    final response = await _guard(
      () => _client.get(_uri('/api/try-ons'), headers: _auth),
    );
    return [
      for (final item in _json(response) as List)
        TryOnJob.fromJson(item as Map<String, dynamic>, baseUrl),
    ];
  }

  /// The result image is only served to its owner, so it is fetched with the session token.
  Future<Uint8List> resultImage(String id) async {
    final response = await _guard(
      () => _client.get(_uri('/api/try-ons/$id/result'), headers: _auth),
    );
    if (response.bodyBytes.isEmpty) {
      throw const ApiException('RESULT_NOT_AVAILABLE');
    }
    return response.bodyBytes;
  }

  /// [rating] is OK, NOT_OK, or null to clear it.
  Future<TryOnJob> rate(String id, String? rating) async {
    final response = await _guard(
      () => _client.put(
        _uri('/api/try-ons/$id/rating'),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'rating': rating}),
      ),
    );
    return TryOnJob.fromJson(_json(response) as Map<String, dynamic>, baseUrl);
  }

  Future<void> deleteJob(String id) =>
      _guard(() => _client.delete(_uri('/api/try-ons/$id'), headers: _auth));
}
