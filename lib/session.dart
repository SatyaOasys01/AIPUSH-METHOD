import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'api.dart';

/// Where the server address and the sign-in are kept between launches.
abstract class Store {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The iPhone Keychain. If it refuses (it can on an unsigned test build), values last until the app closes.
class KeychainStore implements Store {
  final FlutterSecureStorage _keychain = const FlutterSecureStorage();
  final Map<String, String> _memory = {};

  @override
  Future<String?> read(String key) async {
    try {
      return await _keychain.read(key: key) ?? _memory[key];
    } catch (_) {
      return _memory[key];
    }
  }

  @override
  Future<void> write(String key, String value) async {
    _memory[key] = value;
    try {
      await _keychain.write(key: key, value: value);
    } catch (_) {
      // Kept in memory above.
    }
  }

  @override
  Future<void> delete(String key) async {
    _memory.remove(key);
    try {
      await _keychain.delete(key: key);
    } catch (_) {
      // Nothing was stored.
    }
  }
}

enum SessionState { starting, signedOut, unreachable, signedIn }

class Session extends ChangeNotifier {
  Session({required this.store, this.clientFactory});

  final Store store;
  final http.Client Function()? clientFactory;

  SessionState state = SessionState.starting;
  Api? _api;
  Json me = const {};
  String server = '';
  String email = '';
  String message = '';

  Api get api => _api!;
  String get name => '${me['name'] ?? ''}';
  String get userEmail => '${me['email'] ?? ''}';
  List<String> get roles => List<String>.from(me['roles'] as List? ?? const []);

  /// Administrators can do everything, exactly as on the server.
  bool can([List<String> wanted = const []]) => roles.contains('ADMIN') || wanted.any(roles.contains);
  bool get isAdmin => can();
  bool get isBidder => can(const ['BID_MANAGER', 'BID_EXECUTIVE']);
  bool get isManager => can(const ['BID_MANAGER']);
  bool get isExecutive => can(const ['BID_EXECUTIVE']);
  bool get isVerifier => can(const ['CREDENTIAL_VERIFIER']);
  bool get canSeeEvidence => can(const ['CREDENTIAL_VERIFIER', 'BID_EXECUTIVE', 'BID_MANAGER']);

  Api _connect(String address, String? token) {
    _api?.close();
    final api = Api(baseUrl: address, token: token, client: clientFactory?.call());
    api.onSessionEnded = () {
      if (identical(_api, api)) _end('Your session has ended. Sign in again.');
    };
    return _api = api;
  }

  Future<void> start() async {
    state = SessionState.starting;
    notifyListeners();
    server = await store.read('server') ?? '';
    email = await store.read('email') ?? '';
    final token = await store.read('token');
    if (server.isEmpty || token == null) {
      state = SessionState.signedOut;
      notifyListeners();
      return;
    }
    try {
      me = await _connect(server, token).get('/api/auth/me') as Json;
      state = SessionState.signedIn;
    } on ApiException catch (e) {
      if (state != SessionState.signedOut) {
        message = e.message;
        state = SessionState.unreachable;
      }
    }
    notifyListeners();
  }

  Future<void> signIn(String address, String mail, String password) async {
    final url = Api.normalise(address);
    if (url == null) throw const ApiException('Enter the server address, for example 192.168.1.20:8001');
    final api = _connect(url, null);
    final token = await api.login(mail.trim(), password);
    api.token = token;
    me = await api.get('/api/auth/me') as Json;
    server = url;
    email = mail.trim();
    message = '';
    await store.write('server', server);
    await store.write('email', email);
    await store.write('token', token);
    state = SessionState.signedIn;
    notifyListeners();
  }

  Future<void> signOut() => _end('');

  Future<void> _end(String why) async {
    message = why;
    me = const {};
    state = SessionState.signedOut;
    notifyListeners();
    await store.delete('token');
  }
}

class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({super.key, required Session session, required super.child}) : super(notifier: session);

  static Session of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// For use in callbacks, where the widget must not start listening.
  static Session read(BuildContext context) => context.getInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}
