import 'dart:async';
import 'dart:io';

import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/services/quick_do_notifications.dart';
import 'package:workouts/features/quick_dos/quick_do_swaps.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';

/// While listened to on the iPhone, saves what was answered on the Lock Screen
/// and renews the pending quick-dos on every new swap, done mark and return to
/// the app.
final keepQuickDoNotificationsProvider = Provider<void>((ref) {
  if (!Platform.isIOS) return;
  final notifications = ref.watch(quickDoNotificationsProvider);

  Future<void> renew() async {
    final swapRounds = ref.read(quickDoSwapRoundsProvider).value;
    final marks = ref.read(quickDoMarksProvider).value;
    if (swapRounds == null || marks == null) return;
    try {
      final answered = await notifications.doneAnswers();
      if (answered.isNotEmpty) {
        final repository = ref.read(quickDoMarksRepositoryProvider);
        for (final mark in answered) {
          await repository.save(mark);
        }
        await notifications.forgetDoneAnswers(answered);
        // The saved marks arrive on the stream, which renews again.
        return;
      }
      await notifications.schedule(
        now: ref.read(currentTimeProvider)(),
        swapRounds: swapRounds,
        marks: marks,
      );
    } catch (error, stackTrace) {
      errorBus.add(AppError('Schedule quick-dos', error, stackTrace));
    }
  }

  final lifecycle = AppLifecycleListener(onResume: () => unawaited(renew()));
  ref.onDispose(lifecycle.dispose);
  ref.listen(quickDoSwapRoundsProvider, (_, _) => unawaited(renew()));
  ref.listen(quickDoMarksProvider, (_, _) => unawaited(renew()));
});
