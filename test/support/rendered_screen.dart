import 'package:ethan_ui/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

export 'package:ethan_ui/testing.dart' show ERenderedScreen;

/// [ERenderedScreen.show] as the Workouts app, with [overrides] on its
/// providers.
Future<void> showWorkoutsScreen(
  WidgetTester tester, {
  required Widget home,
  required Future<void> Function(ERenderedScreen rendered) body,
  EScreenFixture screen = EScreenFixture.ethansIphone,
  List<Override> overrides = const [],
}) => ERenderedScreen.show(
  tester,
  home: home,
  body: body,
  screen: screen,
  displayName: 'Workouts',
  wrapApp: (app) => ProviderScope(overrides: overrides, child: app),
);
