import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  late final TextEditingController _server;
  late final TextEditingController _email;
  final TextEditingController _password = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final session = SessionScope.read(context);
    _server = TextEditingController(text: session.server);
    _email = TextEditingController(text: session.email);
    _error = session.message;
  }

  @override
  void dispose() {
    for (final c in [_server, _email, _password]) {
      c.dispose();
    }
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await SessionScope.read(context).signIn(_server.text, _email.text, _password.text);
      TextInput.finishAutofillContext();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground,
    child: SafeArea(
      child: AutofillGroup(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(top: 48, bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text('BTMS Tenders', style: context.headline.copyWith(fontSize: 32))),
                  const SizedBox(height: 6),
                  Text('Sign in with the same account you use on the computer.', style: context.body.copyWith(color: context.quiet)),
                ],
              ),
            ),
            if (_error.isNotEmpty) Semantics(liveRegion: true, child: Note(_error, tone: Tone.bad)),
            Field(
              label: 'Server address',
              controller: _server,
              placeholder: '192.168.1.20:8001',
              keyboard: TextInputType.url,
              action: TextInputAction.next,
              onSubmitted: (_) => _emailFocus.requestFocus(),
            ),
            Field(
              label: 'Email',
              controller: _email,
              focus: _emailFocus,
              keyboard: TextInputType.emailAddress,
              hints: const [AutofillHints.username, AutofillHints.email],
              action: TextInputAction.next,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
            ),
            Field(
              label: 'Password',
              controller: _password,
              focus: _passwordFocus,
              secret: true,
              hints: const [AutofillHints.password],
              action: TextInputAction.done,
              onSubmitted: (_) => _signIn(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
              child: CupertinoButton.filled(
                onPressed: _busy ? null : _signIn,
                child: _busy ? const CupertinoActivityIndicator() : const Text('Sign in'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Text(
                'The server address is the one you open in the browser, without the page name. This iPhone must be on the same Wi-Fi as the AI-BTMS computer.',
                style: context.small,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
