import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// 1x1 transparent PNG.
final tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

/// In-memory stand-in for the backend, enough to drive the app through a whole try-on.
class FakeServer {
  String validToken = 't1';
  String password = 'password1';
  bool accountDeleted = false;
  int _tokens = 1;
  final List<Map<String, String>> created = []; // one entry per POST /api/try-ons that reached the handler
  final Map<String, Map<String, dynamic>> jobs = {};
  final Map<String, String> _jobByKey = {};
  String finalStatus = 'COMPLETED';
  String? finalError;
  String? createError; // e.g. GARMENT_UNAVAILABLE
  bool offline = false;

  static const garments = [
    {
      'id': 1, 'name': 'Áo thun trắng basic', 'category': 'TSHIRT', 'imageUrl': '/garments/tee-white.jpg',
      'description': 'Áo thun trơn cổ tròn, form suông vừa người.', 'material': '100% cotton',
    },
    // A row from before description/material existed: both null.
    {'id': 7, 'name': 'Polo xanh rêu', 'category': 'POLO', 'imageUrl': '/garments/polo-green.jpg', 'description': null, 'material': null},
  ];

  late final http.Client client = MockClient(_handle);

  http.Response _json(int status, Object body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

  http.Response _error(int status, String code, [Map<String, String> fields = const {}]) =>
      _json(status, {'code': code, 'message': code, 'fields': fields});

  Future<http.Response> _handle(http.Request request) async {
    if (offline) throw http.ClientException('offline');
    final path = request.url.path;
    if (path == '/api/garments') return _json(200, garments);
    if (path == '/api/auth/login' || path == '/api/auth/register') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['email'] == 'taken@example.com') return _error(409, 'EMAIL_TAKEN', {'email': 'EMAIL_TAKEN'});
      if (accountDeleted || body['password'] != password) return _error(401, 'INVALID_CREDENTIALS');
      validToken = 't${++_tokens}';
      return _json(200, {'token': validToken, 'email': body['email']});
    }
    if (request.headers['Authorization'] != 'Bearer $validToken') return _error(401, 'UNAUTHENTICATED');

    if (path == '/api/auth/change-password') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['currentPassword'] != password) {
        return _error(403, 'CURRENT_PASSWORD_WRONG', {'currentPassword': 'CURRENT_PASSWORD_WRONG'});
      }
      password = body['newPassword'] as String;
      return http.Response('', 204);
    }
    if (path == '/api/auth/account') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['password'] != password) return _error(403, 'CURRENT_PASSWORD_WRONG', {'password': 'CURRENT_PASSWORD_WRONG'});
      accountDeleted = true;
      validToken = 'deleted';
      jobs.clear();
      return http.Response('', 204);
    }

    if (path == '/api/try-ons' && request.method == 'POST') {
      final key = request.headers['Idempotency-Key']!;
      final body = latin1.decode(request.bodyBytes);
      // No garmentId means the user's own garment photo was sent instead.
      final garmentId = RegExp(r'name="garmentId"\r\n\r\n(\d+)').firstMatch(body)?.group(1);
      final scope = RegExp(r'name="scope"\r\n\r\n([A-Z]+)').firstMatch(body)?.group(1) ?? 'TOP';
      created.add({'key': key, 'scope': scope, 'bottom': body.contains('name="bottomImage"').toString(), 'garmentId': garmentId ?? (body.contains('name="garmentImage"') ? 'upload' : 'none')});
      if (createError != null) return _error(409, createError!);
      final id = _jobByKey.putIfAbsent(key, () => 'job-${jobs.length + 1}');
      jobs.putIfAbsent(id, () => _job(id, 'QUEUED', garmentId == null ? null : int.parse(garmentId)));
      jobs[id]!['scope'] = scope;
      return _json(202, jobs[id]!);
    }
    if (path == '/api/try-ons') return _json(200, jobs.values.toList().reversed.toList());
    final id = path.split('/')[3];
    if (!jobs.containsKey(id)) return _error(404, 'JOB_NOT_FOUND');
    if (path.endsWith('/result')) return http.Response.bytes(tinyPng, 200);
    if (path.endsWith('/rating')) {
      if (jobs[id]!['status'] != 'COMPLETED') return _error(409, 'JOB_NOT_COMPLETED');
      jobs[id]!['rating'] = (jsonDecode(request.body) as Map<String, dynamic>)['rating'];
      return _json(200, jobs[id]!);
    }
    if (request.method == 'DELETE') {
      jobs.remove(id);
      return http.Response('', 204);
    }
    // Each status check advances the job: QUEUED -> PROCESSING -> final.
    final job = jobs[id]!;
    if (job['status'] == 'QUEUED') {
      job['status'] = 'PROCESSING';
    } else if (job['status'] == 'PROCESSING') {
      job['status'] = finalStatus;
      job['errorCode'] = finalError;
    }
    return _json(200, job);
  }

  Map<String, dynamic> _job(String id, String status, int? garmentId) => {
        'jobId': id,
        'status': status,
        'errorCode': null,
        'rating': null,
        'garment': garmentId == null
            ? {'id': null, 'name': null, 'category': null, 'imageUrl': '/api/try-ons/$id/garment', 'description': null, 'material': null}
            : garments.firstWhere((g) => g['id'] == garmentId),
        'createdAt': '2026-12-01T03:00:00Z',
      };
}
