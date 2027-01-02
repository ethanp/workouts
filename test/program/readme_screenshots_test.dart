import 'dart:ui' as ui;

import 'package:ethan_ui/testing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/app/workouts_home.dart';
import 'package:workouts/features/active_session/session_resume/session_ending_screen.dart';

import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';
import 'program_test_app.dart';

/// Writes the README's screenshots from a made-up person:
///
///     flutter test --update-goldens test/program/readme_screenshots_test.dart
///
/// Skipped otherwise: they are pictures for the README, not goldens to compare
/// against.
const _phone = EScreenFixture(
  name: 'README phone',
  logicalSize: Size(390, 844),
  pixelRatio: 2,
  platform: TargetPlatform.iOS,
  textScale: 1,
);

Future<void> _writeScreenshot(WidgetTester tester, String name) async {
  final RenderRepaintBoundary boundary = tester.renderObject(
    find.byType(RepaintBoundary).first,
  );
  final ui.Image screenshot = (await tester.runAsync(
    () => boundary.toImage(pixelRatio: _phone.pixelRatio),
  ))!;
  await expectLater(
    screenshot,
    matchesGoldenFile('../../screenshots/$name.png'),
  );
}

void main() {
  final MadeUpPerson improver = MadeUpPerson.a();

  testWidgetsAtScreenshotMoment(
    'Today with a session ready, Progress and Program',
    (tester) async {
      await showWorkoutsScreen(
        tester,
        screen: _phone,
        home: const WorkoutsHome(),
        overrides: appRecordsOf(improver, ready: true),
        body: (rendered) async {
          await _writeScreenshot(tester, 'today');
          for (final tab in ['Progress', 'Program']) {
            await tester.tap(find.text(tab).last);
            await rendered.settle();
            await _writeScreenshot(tester, tab.toLowerCase());
          }
        },
      );
    },
    skip: !autoUpdateGoldenFiles,
  );

  testWidgetsAtScreenshotMoment('the session ending', (tester) async {
    await showWorkoutsScreen(
      tester,
      screen: _phone,
      home: SessionEndingScreen(finishedSession: improver.sessions.last),
      overrides: appRecordsOf(improver),
      body: (rendered) => _writeScreenshot(tester, 'session-ending'),
    );
  }, skip: !autoUpdateGoldenFiles);
}
