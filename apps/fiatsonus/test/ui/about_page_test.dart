import 'dart:async';

import 'package:fiatsonus/src/ui/about_page.dart';
import 'package:fiatsonus/src/ui/app_theme.dart';
import 'package:fiatsonus/src/ui/bundled_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../support/app_harness.dart';
import '../support/fake_url_launcher.dart';

const String _coffeeMessage =
    'I make fiatsonus with love and coffee. If you find it useful, please '
    'consider buying me a coffee. It unlocks nothing: the whole app is '
    'already yours. Thank you!';

/// Each web entry's key, spoken label and address without its scheme.
const List<({String key, String label, String address})> _webEntries = [
  (
    key: 'buyCoffee',
    label: 'Buy me a coffee',
    address: 'buymeacoffee.com/fiatcode',
  ),
  (
    key: 'openSource',
    label: 'Source code',
    address: 'github.com/fiatcode-gh/fiatsonus',
  ),
  (
    key: 'openPrivacy',
    label: 'Privacy policy',
    address: 'github.com/fiatcode-gh/fiatsonus/blob/main/PRIVACY.md',
  ),
];

Finder _key(String key) => find.byKey(Key(key));

/// Pumps the About page alone on the vivo's usable screen, its version read.
Future<void> _pumpPage(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2145);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      title: 'fiatsonus',
      theme: buildAppTheme(),
      home: const AboutPage(),
    ),
  );
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await tester.pump();
}

/// Doubles the text size until the test ends.
void _doubleText(WidgetTester tester) {
  tester.platformDispatcher.textScaleFactorTestValue = 2.0;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _expectGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'fiatsonus',
      packageName: 'dev.fiatcode.fiatsonus',
      version: '2.3.4',
      buildNumber: '56',
      buildSignature: '',
    );
  });

  group('entry', () {
    testWidgets('the header button is spoken as About and opens the page; '
        'back returns', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = AppHarness();
      await app.pump(tester);

      final button = tester.getSemantics(find.bySemanticsLabel('About'));
      expect(button, isSemantics(isButton: true, hasTapAction: true));
      expect(find.bySemanticsIdentifier('openAbout'), findsOneWidget);

      await tester.tap(_key('openAbout'));
      await tester.pumpAndSettle();
      expect(find.byType(AboutPage), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(AboutPage), findsNothing);
      expect(_key('openTimer'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('opening About while playing keeps playing and stops only '
        'the level', (tester) async {
      final app = AppHarness();
      await app.pump(tester);
      await app.play(tester);

      await tester.tap(_key('openAbout'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(AboutPage), findsOneWidget);
      expect(app.rig.phase.name, 'playing');
      expect(app.rig.engine.ops, ['start']);
      expect(app.rig.engine.levelSwitches, [true, false]);
    });
  });

  testWidgets('the page shows the lockup, the installed version and the '
      'coffee message', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpPage(tester);

    expect(find.bySemanticsLabel('fiatsonus'), findsOneWidget);
    expect(find.text('Version 2.3.4 (56)'), findsOneWidget);
    expect(find.text(_coffeeMessage), findsOneWidget);
    semantics.dispose();
  });

  group('web entries', () {
    testWidgets('a launch that fails after the page closed is ignored', (
      tester,
    ) async {
      final gate = Completer<void>();
      final launcher = FakeUrlLauncher.install()
        ..result = false
        ..gate = gate.future;
      await AppHarness().pump(tester);
      await tester.tap(_key('openAbout'));
      await tester.pumpAndSettle();
      await _tap(tester, 'buyCoffee');
      expect(launcher.launches, hasLength(1));

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(AboutPage), findsNothing);
      gate.complete();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
    });
    for (final (:key, :label, :address) in _webEntries) {
      testWidgets('$label opens its address in the external browser', (
        tester,
      ) async {
        final launcher = FakeUrlLauncher.install();
        await _pumpPage(tester);

        await _tap(tester, key);

        expect(
          find.descendant(of: _key(key), matching: find.text(label)),
          findsOneWidget,
        );
        expect(launcher.launches, [
          (
            url: 'https://$address',
            mode: PreferredLaunchMode.externalApplication,
          ),
        ]);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('$label names its address when no browser takes it', (
        tester,
      ) async {
        FakeUrlLauncher.install().result = false;
        await _pumpPage(tester);

        await _tap(tester, key);

        expect(find.text('Could not open $address.'), findsOneWidget);
      });
    }

    testWidgets('a launch that throws shows the message', (tester) async {
      FakeUrlLauncher.install().error = PlatformException(
        code: 'ACTIVITY_NOT_FOUND',
      );
      await _pumpPage(tester);

      await _tap(tester, 'buyCoffee');

      expect(tester.takeException(), isNull);
      expect(
        find.text('Could not open buymeacoffee.com/fiatcode.'),
        findsOneWidget,
      );
    });

    testWidgets('a second failure replaces the first message', (tester) async {
      FakeUrlLauncher.install().result = false;
      await _pumpPage(tester);

      await _tap(tester, 'buyCoffee');
      await tester.pumpAndSettle();
      await _tap(tester, 'openSource');
      await tester.pumpAndSettle();

      expect(
        find.text('Could not open github.com/fiatcode-gh/fiatsonus.'),
        findsOneWidget,
      );
      expect(
        find.text('Could not open buymeacoffee.com/fiatcode.'),
        findsNothing,
      );
    });
  });

  group('licence page', () {
    setUp(() {
      LicenseRegistry.reset();
      registerBundledLicenses();
      // A text cached by an earlier test completes in that test's zone only.
      rootBundle.clear();
    });
    tearDown(LicenseRegistry.reset);

    testWidgets('Credits and licences lists the native libraries on the '
        'night surface', (tester) async {
      final semantics = tester.ensureSemantics();
      await _pumpPage(tester);
      await _tap(tester, 'openLicences');
      await tester.pumpAndSettle();

      for (final name in [
        'SoLoud',
        'Signalsmith Stretch',
        'Signalsmith Linear',
        'PFFFT',
      ]) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      expect(find.text('Version 2.3.4 (56)'), findsOneWidget);
      final context = tester.element(find.text('PFFFT'));
      expect(Material.of(context).color, Theme.of(context).colorScheme.surface);
      await _expectGuidelines(tester);

      await tester.tap(find.text('PFFFT'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Julien Pommier'), findsOneWidget);
      await _expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('a licence fits at 2.0×', (tester) async {
      _doubleText(tester);
      await _pumpPage(tester);
      await _tap(tester, 'openLicences');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('PFFFT'), 200);
      await tester.tap(find.text('PFFFT'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Julien Pommier'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('accessibility', () {
    testWidgets('the page meets the guidelines, also with a failure message', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      FakeUrlLauncher.install().result = false;
      await _pumpPage(tester);
      await _expectGuidelines(tester);

      await _tap(tester, 'buyCoffee');
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      await _expectGuidelines(tester);
      semantics.dispose();
    });

    testWidgets('no overflow at 2.0× and every entry can be reached', (
      tester,
    ) async {
      _doubleText(tester);
      await _pumpPage(tester);

      for (final key in [
        for (final entry in _webEntries) entry.key,
        'openLicences',
      ]) {
        await tester.ensureVisible(_key(key));
        await tester.pump();
        expect(_key(key).hitTestable(), findsOneWidget, reason: key);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
