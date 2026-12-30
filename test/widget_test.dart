import 'dart:convert';

import 'package:btms_mobile/main.dart';
import 'package:btms_mobile/screens/tender_detail.dart';
import 'package:btms_mobile/session.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

Future<void> open(WidgetTester tester, Session session, {Size size = const Size(375, 667), double text = 1, Brightness brightness = Brightness.light}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(BtmsApp(session: session));
  await tester.pumpAndSettle();
}

Future<void> goTo(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(CupertinoTabBar), matching: find.text(label)).first);
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester, String password) async {
  final fields = find.byType(CupertinoTextField);
  await tester.enterText(fields.at(0), '192.168.1.20:8001');
  await tester.enterText(fields.at(1), 'demo.admin@demo.invalid');
  await tester.enterText(fields.at(2), password);
  await tester.ensureVisible(find.text('Sign in'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

Future<void> openFirstTender(WidgetTester tester) async {
  await goTo(tester, 'Tenders');
  await tester.tap(find.textContaining('Integrated Command and Control Centre').hitTestable().first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sign in, then see the overview', (tester) async {
    await open(tester, FakeServer().session(signedIn: false));
    await signIn(tester, 'secret-password');
    expect(find.text('Relevant and open'), findsOneWidget);
  });

  testWidgets('a wrong password is explained', (tester) async {
    final server = FakeServer();
    server.overrides['POST /api/auth/login'] = (_) => reply('{"detail":"Email or password is incorrect, or the account is temporarily locked"}', 401);
    await open(tester, server.session(signedIn: false));
    await signIn(tester, 'wrong');
    expect(find.textContaining('Email or password is incorrect', skipOffstage: false), findsOneWidget);
  });

  testWidgets('tenders: list, detail and conditions', (tester) async {
    await open(tester, FakeServer().session(), size: const Size(430, 932));
    await openFirstTender(tester);
    expect(find.textContaining('Not eligible:'), findsOneWidget);
    await tester.tap(find.text('ISO/IEC 27001').first);
    await tester.pumpAndSettle();
    expect(find.text('Company position'), findsOneWidget);
    expect(find.textContaining('Certificate expired'), findsWidgets);
  });

  testWidgets('a decision is sent as the server expects it', (tester) async {
    final server = FakeServer();
    await open(tester, server.session(), size: const Size(430, 932));
    await openFirstTender(tester);
    await tester.tap(find.descendant(of: find.byType(TenderDetailPage), matching: find.byIcon(CupertinoIcons.ellipsis_circle)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record decision'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField).last, 'Fits our experience');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final sent = server.requests.lastWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(sent.body), {'decision': 'BID', 'decision_reason': 'Fits our experience'});
    // Lets the "Decision saved" message disappear, so no timer is left running.
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the assistant answers and offers the prepared file', (tester) async {
    await open(tester, FakeServer().session(), size: const Size(430, 932));
    await goTo(tester, 'Ask');
    await tester.enterText(find.byType(CupertinoTextField).hitTestable().last, 'Prepare the data for Odisha');
    await tester.pump();
    await tester.tap(find.byIcon(CupertinoIcons.arrow_up_circle_fill));
    await tester.pumpAndSettle();
    expect(find.text('Prepare the data for Odisha', skipOffstage: false), findsWidgets);
    expect(find.textContaining('Open Tenders Odisha', skipOffstage: false), findsOneWidget);
  });

  testWidgets('a server problem offers to try again', (tester) async {
    final server = FakeServer();
    server.overrides['GET /prebid'] = (_) => reply('{"detail":"Database unavailable"}', 503);
    await open(tester, server.session());
    await goTo(tester, 'Pre-bid');
    expect(find.text('Try again'), findsOneWidget);
    server.overrides.clear();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pre-bid query'), findsWidgets);
  });

  // Text that does not fit makes these fail, so every page is checked on a small and a large iPhone,
  // in dark mode, and with the text size turned up.
  for (final (name, size, text, brightness) in [
    ('small iPhone', const Size(375, 667), 1.0, Brightness.light),
    ('large iPhone, dark', const Size(430, 932), 1.0, Brightness.dark),
    ('small iPhone, very large text', const Size(375, 667), 2.0, Brightness.light),
  ]) {
    testWidgets('every page fits: $name', (tester) async {
      await open(tester, FakeServer().session(), size: size, text: text, brightness: brightness);
      for (final label in ['Tenders', 'Ask', 'Pre-bid', 'More']) {
        await goTo(tester, label);
      }
      for (final page in ['Daily collection', 'Morning bot', 'Tender sources', 'Company credentials', 'Notifications']) {
        await tester.ensureVisible(find.text(page).last);
        await tester.pumpAndSettle();
        await tester.tap(find.text(page).last);
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsNothing, reason: page);
        await tester.tap(find.byType(CupertinoNavigationBarBackButton).hitTestable().last);
        await tester.pumpAndSettle();
      }
    });
  }
}
