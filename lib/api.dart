import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;

/// Every problem the server or the network reports, in words a person can use.
class ApiException implements Exception {
  const ApiException(this.message, {this.status});

  final String message;
  final int? status;

  bool get offline => status == null;

  @override
  String toString() => message;
}

class DownloadedFile {
  const DownloadedFile(this.name, this.mime, this.bytes);

  final String name;
  final String mime;
  final Uint8List bytes;
}

/// Talks to the AI-BTMS server: the same API the website uses.
class Api {
  Api({required this.baseUrl, this.token, this.onSessionEnded, http.Client? client}) : _client = client ?? http.Client();

  static const String prefix = '/api/tender-intel';

  final String baseUrl;
  final http.Client _client;
  String? token;
  void Function()? onSessionEnded;

  /// Accepts what people type ("192.168.1.20:8001") and returns a full address, or null if it can't be one.
  static String? normalise(String typed) {
    var text = typed.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty || uri.host.contains(' ') || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null).toString();
  }

  Uri _uri(String path) => Uri.parse('$baseUrl${path.startsWith('/api') ? path : '$prefix$path'}');

  /// Builds "/tenders?status=OPEN", leaving out empty values.
  static String query(String path, Map<String, String> values) {
    final kept = Map<String, String>.fromEntries(values.entries.where((e) => e.value.isNotEmpty));
    return kept.isEmpty ? path : '$path?${Uri(queryParameters: kept).query}';
  }

  Future<dynamic> get(String path) => _json(http.Request('GET', _uri(path)));

  Future<dynamic> send(String method, String path, [Json? body, Duration timeout = const Duration(seconds: 60)]) {
    final request = http.Request(method, _uri(path));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    return _json(request, timeout);
  }

  Future<dynamic> post(String path, [Json? body]) => send('POST', path, body);

  Future<String> login(String email, String password) async {
    final request = http.Request('POST', _uri('/api/auth/login'))..bodyFields = {'username': email, 'password': password};
    final data = await _json(request) as Json;
    return data['access_token'] as String;
  }

  Future<dynamic> upload(String path, {required String filename, required List<int> bytes, Map<String, String> fields = const {}}) {
    final request = http.MultipartRequest('POST', _uri(path))
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    return _json(request, const Duration(minutes: 3));
  }

  Future<DownloadedFile> download(String path) async {
    final response = await _run(http.Request('GET', _uri(path)), const Duration(minutes: 2));
    final disposition = response.headers['content-disposition'] ?? '';
    final at = disposition.indexOf("''");
    final name = at < 0 ? 'download' : Uri.decodeComponent(disposition.substring(at + 2).split(';').first);
    final mime = (response.headers['content-type'] ?? 'application/octet-stream').split(';').first;
    return DownloadedFile(name.replaceAll(RegExp(r'[/\\:]'), '-'), mime, response.bodyBytes);
  }

  Future<dynamic> _json(http.BaseRequest request, [Duration timeout = const Duration(seconds: 30)]) async {
    final response = await _run(request, timeout);
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException('This address answered, but it is not AI-BTMS. Check the server address.', status: 200);
    }
  }

  Future<http.Response> _run(http.BaseRequest request, Duration timeout) async {
    final sentToken = token;
    if (sentToken != null) request.headers['Authorization'] = 'Bearer $sentToken';
    http.Response response;
    try {
      response = await _client.send(request).then(http.Response.fromStream).timeout(timeout);
    } on TimeoutException {
      throw const ApiException('The server took too long to answer. Try again.');
    } on Exception {
      throw const ApiException('The server can\'t be reached. Check that AI-BTMS is running and that this phone is on the same Wi-Fi.');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return response;
    final message = _explain(response);
    if (response.statusCode == 401 && sentToken != null && sentToken == token) {
      token = null;
      onSessionEnded?.call();
    }
    throw ApiException(message, status: response.statusCode);
  }

  static String _explain(http.Response response) {
    dynamic detail;
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      detail = body is Map ? body['detail'] : null;
    } on FormatException {
      detail = null;
    }
    if (detail is String) return detail;
    if (detail is List) {
      return detail.whereType<Map>().map((e) {
        final where = (e['loc'] as List? ?? const []).skip(1).join(' ');
        return where.isEmpty ? '${e['msg']}' : '$where: ${e['msg']}';
      }).join('\n');
    }
    return 'Something went wrong (error ${response.statusCode}). Try again.';
  }

  void close() => _client.close();
}
