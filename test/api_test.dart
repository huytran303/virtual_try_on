import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:virtual_try_on/api.dart';

import 'fake_server.dart';

void main() {
  test('error JSON becomes an ApiException with code and field errors', () async {
    final server = FakeServer();
    final api = Api(client: server.client, baseUrl: 'http://test');
    await expectLater(
      api.authenticate('taken@example.com', 'password1', register: true),
      throwsA(isA<ApiException>()
          .having((e) => e.code, 'code', 'EMAIL_TAKEN')
          .having((e) => e.fields['email'], 'email field', 'EMAIL_TAKEN')),
    );
    // A wrong password is not a lost session.
    var expired = 0;
    api.onUnauthenticated = () => expired++;
    await expectLater(api.authenticate('a@b.co', 'wrong', register: false),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'INVALID_CREDENTIALS')));
    expect(expired, 0);
  });

  test('an expired session clears the token and notifies the app', () async {
    final server = FakeServer();
    final api = Api(client: server.client, baseUrl: 'http://test')..token = 'stale';
    var expired = 0;
    api.onUnauthenticated = () => expired++;
    await expectLater(api.history(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'UNAUTHENTICATED')));
    expect(api.token, isNull);
    expect(expired, 1);
  });

  test('connection failures and non-JSON errors get stable codes', () async {
    final server = FakeServer()..offline = true;
    final api = Api(client: server.client, baseUrl: 'http://test');
    await expectLater(api.garments(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NETWORK')));

    final gateway = Api(client: MockClient((_) async => http.Response('<html>502</html>', 502)), baseUrl: 'http://test');
    await expectLater(gateway.garments(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'SERVER_ERROR')));
  });

  testWidgets('a request that never answers times out as NETWORK', (tester) async {
    final hung = Api(client: MockClient((_) => Completer<http.Response>().future), baseUrl: 'http://test');
    Object? error;
    unawaited(hung.garments().then<void>((_) {}, onError: (Object e) => error = e));
    await tester.pump(Api.timeout - const Duration(seconds: 1));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(error, isA<ApiException>().having((e) => e.code, 'code', 'NETWORK'));
  });

  test('resending a try-on with the same key returns the same job', () async {
    final server = FakeServer();
    final api = Api(client: server.client, baseUrl: 'http://test')..token = server.validToken;
    final first = await api.createTryOn(tinyPng, 7, 'key-1');
    final again = await api.createTryOn(tinyPng, 7, 'key-1'); // what the app does after a timeout
    expect(again.id, first.id);
    expect(server.created.map((c) => c['key']), ['key-1', 'key-1']);
    expect(server.created.first['garmentId'], '7');
    expect(server.jobs.length, 1);
    expect(first.garment.imageUrl, 'http://test/garments/polo-green.jpg');
  });
}
