import 'dart:convert';
import 'dart:io';

import 'package:btms_mobile/session.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryStore implements Store {
  MemoryStore([Map<String, String>? values]) : values = {...?values};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

String fixture(String name) => File('test/fixtures/$name.json').readAsStringSync();

http.Response reply(String body, [int status = 200]) => http.Response.bytes(utf8.encode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

/// Answers with responses captured from the real AI-BTMS server (its own demo data).
class FakeServer {
  final List<http.Request> requests = [];
  final Map<String, http.Response Function(http.Request)> overrides = {};

  http.Client client() => MockClient((request) async {
    requests.add(request);
    final path = request.url.path.replaceFirst('/api/tender-intel', '');
    final override = overrides['${request.method} $path'];
    if (override != null) return override(request);
    if (path == '/api/auth/login') return reply('{"access_token":"token-1","token_type":"bearer"}');
    if (request.headers['Authorization'] != 'Bearer token-1') return reply('{"detail":"Sign in required"}', 401);
    if (request.method != 'GET') return path == '/assistant/ask' ? reply(fixture('ask')) : reply('{}');
    final name = switch (path) {
      '/api/auth/me' => 'me',
      '/overview' => 'overview',
      '/tenders' => 'tenders',
      '/tenders/filters' => 'filters',
      '/prebid' => 'prebid',
      '/notifications' => 'notifications',
      '/bot' => 'bot',
      '/collect' => 'collect',
      '/sources' => 'sources',
      '/credentials' => 'credentials',
      '/assistant/settings' => 'assistant_settings',
      _ => path.startsWith('/tenders/') ? 'tender' : (path.startsWith('/sources/') ? 'source' : null),
    };
    return name == null ? reply('{"detail":"Not found"}', 404) : reply(fixture(name));
  });

  Session session({bool signedIn = true}) => Session(
    store: MemoryStore(signedIn ? {'server': 'http://192.168.1.20:8001', 'email': 'demo.admin@demo.invalid', 'token': 'token-1'} : null),
    clientFactory: client,
  );
}
