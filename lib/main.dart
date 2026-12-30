import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import 'screens/assistant.dart';
import 'screens/login.dart';
import 'screens/more.dart';
import 'screens/overview.dart';
import 'screens/prebid.dart';
import 'screens/tenders.dart';
import 'session.dart';
import 'widgets.dart';

void main() => runApp(BtmsApp(session: Session(store: KeychainStore())));

class BtmsApp extends StatefulWidget {
  const BtmsApp({super.key, required this.session});

  final Session session;

  @override
  State<BtmsApp> createState() => _BtmsAppState();
}

class _BtmsAppState extends State<BtmsApp> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_changed);
    unawaited(widget.session.start());
  }

  @override
  void dispose() {
    widget.session.removeListener(_changed);
    super.dispose();
  }

  /// Forms and dialogs of the ended session are closed, so the sign-in page is visible.
  void _changed() {
    if (widget.session.state == SessionState.signedOut) _navigator.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => SessionScope(
    session: widget.session,
    child: CupertinoApp(
      title: 'BTMS Tenders',
      navigatorKey: _navigator,
      debugShowCheckedModeBanner: false,
      theme: const CupertinoThemeData(primaryColor: accent, primaryContrastingColor: onAccent),
      home: const _Root(),
    ),
  );
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return switch (session.state) {
      SessionState.starting => const CupertinoPageScaffold(child: Center(child: CupertinoActivityIndicator(radius: 14))),
      SessionState.signedOut => const LoginPage(),
      SessionState.unreachable => _Unreachable(session),
      SessionState.signedIn => Tabs(key: ValueKey(session.me['id'])),
    };
  }
}

class _Unreachable extends StatelessWidget {
  const _Unreachable(this.session);

  final Session session;

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground,
    child: SafeArea(
      child: ListView(
        children: [
          Blank('${session.message}\n\n${session.server}', icon: CupertinoIcons.wifi_exclamationmark, action: 'Try again', onAction: session.start),
          CupertinoButton(onPressed: session.signOut, child: const Text('Use another server address')),
        ],
      ),
    ),
  );
}

class Tabs extends StatefulWidget {
  const Tabs({super.key});

  @override
  State<Tabs> createState() => _TabsState();
}

class _TabsState extends State<Tabs> {
  final CupertinoTabController _controller = CupertinoTabController();
  final List<GlobalKey<NavigatorState>> _stacks = List.generate(5, (_) => GlobalKey<NavigatorState>());
  int _last = 0;

  static const List<Widget> _pages = [OverviewPage(), TendersPage(), AssistantPage(), PrebidPage(), MorePage()];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Pressing the tab that is already open goes back to its first page.
  void _tapped(int index) {
    if (index == _last) _stacks[index].currentState?.popUntil((route) => route.isFirst);
    _last = index;
  }

  @override
  Widget build(BuildContext context) => CupertinoTabScaffold(
    controller: _controller,
    tabBar: CupertinoTabBar(
      onTap: _tapped,
      items: const [
        BottomNavigationBarItem(icon: Icon(CupertinoIcons.square_grid_2x2), label: 'Overview'),
        BottomNavigationBarItem(icon: Icon(CupertinoIcons.doc_text_search), label: 'Tenders'),
        BottomNavigationBarItem(icon: Icon(CupertinoIcons.chat_bubble_2), label: 'Ask'),
        BottomNavigationBarItem(icon: Icon(CupertinoIcons.envelope), label: 'Pre-bid'),
        BottomNavigationBarItem(icon: Icon(CupertinoIcons.ellipsis_circle), label: 'More'),
      ],
    ),
    tabBuilder: (context, index) => CupertinoTabView(navigatorKey: _stacks[index], builder: (_) => _pages[index]),
  );
}
