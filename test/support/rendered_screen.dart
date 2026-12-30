import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;

/// A widget drawn the way the app draws it (the [EApp] shell, real theme and
/// real fonts), so it can be looked at as a PNG.
///
/// PNGs are written only when a render directory is asked for; without one the
/// same test still lays the screen out and fails on overflow or exceptions:
///
///     RENDER_DIR=/some/dir/outside/the/app flutter test <file>
///
/// An environment variable and not a `--dart-define`: Flutter keeps a kernel of
/// about 100 MB in build/test_cache for every set of defines.
class RenderedScreen._(
  final WidgetTester _tester,
  final EScreenFixture _screen,
) {
  static final _renderDirectory = Platform.environment['RENDER_DIR'] ?? '';
  static const _boundaryKey = ValueKey('rendered screen');
  static const _maxPages = 20;

  /// Shows [home] on [screen] with [overrides], then runs [body], which may
  /// interact through the tester and [capture] as many states as it likes.
  /// Call it from `testWidgets`; no `setUpAll` is needed.
  static Future<void> show(
    WidgetTester tester, {
    required Widget home,
    required Future<void> Function(RenderedScreen rendered) body,
    EScreenFixture screen = EScreenFixture.ethansIphone,
    List<Override> overrides = const [],
  }) async {
    await tester.runAsync(_loadFonts);
    screen.apply(tester);
    debugDisableShadows = false;
    try {
      await tester.pumpWidget(
        RepaintBoundary(
          key: _boundaryKey,
          child: ProviderScope(
            overrides: overrides,
            child: EApp(displayName: 'Workouts', home: home),
          ),
        ),
      );
      final rendered = RenderedScreen._(tester, screen);
      await rendered.settle();
      await body(rendered);
    } finally {
      // The test binding checks these before tear-downs run.
      debugDisableShadows = true;
      debugDefaultTargetPlatformOverride = null;
    }
  }

  static Future<void> _loadFonts() async {
    await ETheme.loadAssetsForWidgetTests();
    final cupertinoIcons = FontLoader('packages/cupertino_icons/CupertinoIcons')
      ..addFont(
        rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
      );
    await cupertinoIcons.load();
  }

  /// Advances two seconds of frames. Unlike `pumpAndSettle` it also returns on
  /// a screen with a spinner or running timer.
  Future<void> settle() async {
    for (var frame = 0; frame < 20; frame++) {
      await _tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Writes `<name>.png` of the window as it is now. Writes nothing when no
  /// render directory was asked for.
  Future<List<File>> capture(String name) async {
    if (_renderDirectory.isEmpty) return const [];
    return [await _writePng(name)];
  }

  /// Like [capture], but for a tall screen: one PNG per screenful of the
  /// largest vertical scroll view, from the top (`<name>.png`,
  /// `<name>_page_2.png`, ...). Leaves the scroll view where it was.
  Future<List<File>> captureScrolled(String name) async {
    final ScrollPosition? scrollPosition = _mainScrollPosition();
    if (scrollPosition == null) return capture(name);
    if (_renderDirectory.isEmpty) return const [];

    final double startingOffset = scrollPosition.pixels;
    final files = <File>[];
    scrollPosition.jumpTo(0);
    await settle();
    for (var page = 1; page <= _maxPages; page++) {
      files.add(await _writePng(page == 1 ? name : '${name}_page_$page'));
      if (scrollPosition.pixels >= scrollPosition.maxScrollExtent) break;
      scrollPosition.jumpTo(
        math.min(
          scrollPosition.pixels + scrollPosition.viewportDimension,
          scrollPosition.maxScrollExtent,
        ),
      );
      await settle();
    }
    scrollPosition.jumpTo(startingOffset);
    await settle();
    return files;
  }

  ScrollPosition? _mainScrollPosition() {
    final scrollPositions = _tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .map((scrollable) => scrollable.position)
        .where(
          (position) =>
              position.axis == Axis.vertical && position.maxScrollExtent > 0,
        );
    if (scrollPositions.isEmpty) return null;
    return scrollPositions.reduce(
      (largest, position) =>
          position.viewportDimension > largest.viewportDimension
          ? position
          : largest,
    );
  }

  Future<File> _writePng(String name) async {
    final file = File(path.join(_renderDirectory, '$name.png'));
    if (!path.isAbsolute(file.path) ||
        path.isWithin(Directory.current.path, file.path)) {
      throw ArgumentError.value(
        _renderDirectory,
        'RENDER_DIR',
        'must be an absolute directory outside the app',
      );
    }
    final boundary = _tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_boundaryKey),
    );
    await _tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(
        pixelRatio: _screen.pixelRatio,
      );
      final ByteData? png = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      image.dispose();
      await file.parent.create(recursive: true);
      await file.writeAsBytes(png!.buffer.asUint8List());
    });
    return file;
  }
}
