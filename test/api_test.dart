import 'package:btms_mobile/api.dart';
import 'package:btms_mobile/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers.dart';

void main() {
  test('server addresses are accepted the way people type them', () {
    expect(Api.normalise('192.168.1.20:8001'), 'http://192.168.1.20:8001');
    expect(Api.normalise(' http://192.168.1.20:8001/#/overview '), 'http://192.168.1.20:8001');
    expect(Api.normalise('https://bids.example.com/'), 'https://bids.example.com');
    expect(Api.normalise(''), isNull);
    expect(Api.normalise('ftp://x'), isNull);
  });

  test('empty filters are left out of the address', () {
    expect(Api.query('/tenders', {'status': 'OPEN', 'state': '', 'q': 'a & b'}), '/tenders?status=OPEN&q=a+%26+b');
  });

  test('validation errors from the server become sentences', () async {
    final api = Api(
      baseUrl: 'http://x',
      client: MockClient((_) async => reply('{"detail":[{"loc":["body","note"],"msg":"String should have at least 5 characters"}]}', 422)),
    );
    await expectLater(api.get('/a'), throwsA(isA<ApiException>().having((e) => e.message, 'message', 'note: String should have at least 5 characters')));
  });

  test('an unreachable server is explained', () async {
    final api = Api(baseUrl: 'http://x', client: MockClient((_) async => throw http.ClientException('refused')));
    await expectLater(api.get('/a'), throwsA(isA<ApiException>().having((e) => e.offline, 'offline', isTrue)));
  });

  test('downloads keep the name the server gives', () async {
    final api = Api(
      baseUrl: 'http://x',
      client: MockClient(
        (_) async => http.Response.bytes([1, 2], 200, headers: {'content-disposition': "attachment; filename*=UTF-8''Tenders%202026-12-29.xlsx", 'content-type': 'application/pdf'}),
      ),
    );
    final file = await api.download('/x');
    expect(file.name, 'Tenders 2026-12-29.xlsx');
    expect(file.bytes, [1, 2]);
  });

  test('signing in stores the server and token, never the password', () async {
    final session = FakeServer().session(signedIn: false);
    await session.start();
    expect(session.state, SessionState.signedOut);
    await session.signIn('192.168.1.20:8001', ' demo.admin@demo.invalid ', 'secret-password');
    expect(session.state, SessionState.signedIn);
    expect(session.isAdmin, isTrue);
    final stored = (session.store as MemoryStore).values;
    expect(stored['token'], 'token-1');
    expect(stored.values.any((v) => v.contains('secret-password')), isFalse);
  });

  test('an expired session goes back to sign-in and forgets the token', () async {
    final server = FakeServer();
    final session = server.session();
    await session.start();
    server.overrides['GET /overview'] = (_) => reply('{"detail":"Session expired. Sign in again."}', 401);
    await expectLater(session.api.get('/overview'), throwsA(isA<ApiException>()));
    await Future<void>.delayed(Duration.zero);
    expect(session.state, SessionState.signedOut);
    expect((session.store as MemoryStore).values.containsKey('token'), isFalse);
  });
}
