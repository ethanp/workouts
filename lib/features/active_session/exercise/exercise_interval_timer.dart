import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/exercise_interval_persistence.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';

class const ExerciseIntervalTimer({
  /// Locates this card's record in [ActiveTimerStore]. The store holds at
  /// most one record (single-active-timer invariant); only the card whose
  /// identity matches the persisted record will restore from it.
  required final TimerIdentity identity,
  required final ExerciseSetPlanContext planContext,
  required final bool isNextRecommended,
  required final Future<void> Function() onCompleted,

  /// Draws the timer; rebuilt every second while it runs.
  required final Widget Function(ExerciseCountdown countdown) builder,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<ExerciseIntervalTimer> createState() =>
      _ExerciseIntervalTimerState();
}

/// Countdown that survives an iOS background/lock by anchoring the
/// running phase to a wall-clock end-time, and survives an outright app
/// quit by mirroring its state to [ActiveTimerStore] and scheduling a
/// matching local notification via [TimerNotificationService].
///
/// Three layers of robustness, in order of severity:
/// - Foreground: a 1 Hz repaint ticker just rebuilds the UI; the
///   displayed value is always `endsAt - now`.
/// - Background / screen lock: `WidgetsBindingObserver` catches up the
///   display the moment the app resumes, and auto-advances the phase if
///   it expired while we were gone.
/// - Full app quit: the persisted record + scheduled notification cover
///   it. On the next launch, [initState] reads the record, restores the
///   phase, and either resumes live ticking or runs the same advance
///   path the resume hook would.
class _ExerciseIntervalTimerState()
    extends ConsumerState<ExerciseIntervalTimer>
    with WidgetsBindingObserver {
  Timer? _ticker;

  /// Wall-clock instant the current phase will complete. Null when the
  /// timer is idle, paused, or complete. Source of truth while running.
  DateTime? _endsAt;

  /// Remaining duration captured at pause. Null whenever the timer isn't
  /// paused. Source of truth while paused.
  Duration? _pausedRemaining;

  TimerPhase _phase = TimerPhase.idle;
  int _lastObservedLoggedSetCount = 0;
  late final ExerciseIntervalPersistence _persistence;
  late final StreamSubscription<void> _storedTimerChanges;

  bool get _isPaused => _pausedRemaining != null;

  bool get _isRunningPhase =>
      _phase == TimerPhase.setup ||
      _phase == TimerPhase.work ||
      _phase == TimerPhase.rest;

  bool get _shouldAutoStartSetupOrWork =>
      widget.isNextRecommended && widget.planContext.hasSetupOrWorkTiming;

  /// Live remaining duration derived from wall-clock state. Returns
  /// `Duration.zero` (not a negative value) once we're past `_endsAt` so
  /// the UI can render `00:00` while the next tick's `_advancePhase`
  /// fires.
  Duration? _liveRemaining() {
    if (_pausedRemaining != null) return _pausedRemaining;
    if (_endsAt == null) return null;
    final Duration delta = _endsAt!.difference(DateTime.now());
    return delta.isNegative ? Duration.zero : delta;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastObservedLoggedSetCount = widget.planContext.loggedSetCount;
    _persistence = ExerciseIntervalPersistence(
      store: ref.read(activeTimerStoreProvider),
      notifications: ref.read(timerNotificationServiceProvider),
      identity: widget.identity,
    );
    _storedTimerChanges = _persistence.store.watch().listen(
      (_) => _followStoredTimer(),
    );
    if (_restoreFromStore()) return;
    if (_shouldAutoStartSetupOrWork) {
      _scheduleAutoStart(_startInitialPhase);
    }
  }

  @override
  void didUpdateWidget(covariant ExerciseIntervalTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _endGoOnceSetIsLogged();
    _autoStartIfNewlyRecommended(oldWidget);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!_isRunningPhase || _isPaused) return;
    // Either the phase expired while we were backgrounded — advance now —
    // or it didn't, and we just need a repaint with the catch-up value.
    if (!_advanceIfRanOut()) setState(() {});
  }

  /// "Go" is over once its set is logged. The countdowns need nothing here:
  /// they end through the store, see `restAfterSetProvider`.
  void _endGoOnceSetIsLogged() {
    final int newLoggedSetCount = widget.planContext.loggedSetCount;
    final bool didLogSet = newLoggedSetCount > _lastObservedLoggedSetCount;
    _lastObservedLoggedSetCount = newLoggedSetCount;
    if (didLogSet && _phase == TimerPhase.go) _phase = TimerPhase.idle;
  }

  /// Matches this card to [ActiveTimerStore] after any write to it, this
  /// card's own included. Rest starts there when a set is logged, and another
  /// card's timer replaces this one's there. Runs even while the phone is
  /// locked and draws no frames, so a replaced work countdown can never run
  /// out and log its set again.
  void _followStoredTimer() {
    if (!mounted) return;
    // Read now, since the store may have changed again since the event.
    final ActiveTimerRecord? stored = _persistence.store.read();
    if (stored != null && widget.identity.matches(stored)) {
      setState(() => _showStored(stored));
      return;
    }
    final bool isOver =
        _isRunningPhase || (_phase == TimerPhase.go && stored != null);
    if (!isOver) return;
    _ticker?.cancel();
    setState(() {
      _phase = TimerPhase.idle;
      _pausedRemaining = null;
      _endsAt = null;
    });
  }

  void _showStored(ActiveTimerRecord stored) {
    _phase = stored.phase;
    _pausedRemaining = stored.pausedRemaining;
    _endsAt = stored.isPaused ? null : stored.endsAt;
    if (stored.isPaused) {
      _ticker?.cancel();
    } else {
      _startTicker();
    }
  }

  /// Auto-start only when this card *transitions* into being the next
  /// recommended exercise (and the timer is sitting idle). Re-running on
  /// every parent rebuild is dangerous: the parent's elapsed-clock ticker
  /// fires `setState` once a second, and a blanket "if recommended, start"
  /// would clobber a manually-running timer. It would also re-start a
  /// timer the user just tapped Reset on, which is hostile.
  void _autoStartIfNewlyRecommended(ExerciseIntervalTimer oldWidget) {
    final bool wasRecommended =
        oldWidget.isNextRecommended &&
        oldWidget.planContext.hasSetupOrWorkTiming;
    if (wasRecommended) return;
    if (!_shouldAutoStartSetupOrWork) return;
    if (_phase != TimerPhase.idle) return;
    _scheduleAutoStart(_startInitialPhase);
  }

  /// Auto-start work fires from build-phase lifecycles (initState,
  /// didUpdateWidget), where `setState` is not allowed, so it waits for the
  /// frame to finish.
  void _scheduleAutoStart(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      action();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _storedTimerChanges.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(
      ExerciseCountdown(
        phase: _phase,
        remaining: _liveRemaining(),
        length: _phaseLength,
        isPaused: _isPaused,
        onStarted: _startInitialPhase,
        onPaused: _pauseTimer,
        onResumed: _resumeTimer,
        onReset: _resetTimer,
        onSkipped: _skipToSet,
        onTimeAdded: _addTime,
      ),
    );
  }

  /// Rest is measured from its set, which counts any time added to it.
  Duration get _phaseLength {
    final DateTime? restStartedAt = widget.planContext.restStartedAt;
    if (_phase == TimerPhase.rest && _endsAt != null && restStartedAt != null) {
      // Synced times keep less precision than the clock; round, so that two
      // minutes never reads as 1:59.
      return Duration(
        seconds: (_endsAt!.difference(restStartedAt).inMilliseconds / 1000)
            .round(),
      );
    }
    return _durationForPhase(_phase);
  }

  /// Loads the persisted record (if any) and applies it to this state.
  /// Returns true iff the record matched this card and was restored —
  /// callers use that to skip auto-start (since the restored state takes
  /// precedence).
  bool _restoreFromStore() {
    final decision = _persistence.decideRestore();
    if (!decision.shouldRestore) return false;
    final record = decision.record!;
    _showStored(record);
    if (decision.advanceExpired) {
      // Phase expired while we were dead. Schedule the same advance path
      // the resume hook uses — including the auto-log for work/setup —
      // after this frame so the surrounding session UI is settled.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _advanceIfRanOut();
      });
    }
    return true;
  }

  void _startInitialPhase() {
    if (!widget.planContext.hasTiming) return;
    final TimerPhase phase = widget.planContext.setupDuration > Duration.zero
        ? TimerPhase.setup
        : TimerPhase.work;
    if (phase == TimerPhase.work &&
        widget.planContext.workDuration <= Duration.zero) {
      return;
    }
    _startPhase(phase);
  }

  void _startPhase(TimerPhase phase) {
    final Duration duration = _durationForPhase(phase);
    if (duration <= Duration.zero) {
      _advancePhase(phase);
      return;
    }
    final DateTime endsAt = DateTime.now().add(duration);
    setState(() {
      _phase = phase;
      _pausedRemaining = null;
      _endsAt = endsAt;
    });
    _startTicker();
    _persistence.persistRunning(phase: phase, endsAt: endsAt);
    _schedulePhaseNotification(phase: phase, endsAt: endsAt);
  }

  /// 1 Hz repaint pulse. Wall-clock arithmetic against `_endsAt` is what
  /// computes the displayed value — this exists only to schedule rebuilds
  /// and to detect expiry while the app is foregrounded.
  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _tickCountdown(),
    );
  }

  void _tickCountdown() {
    if (!mounted || _isPaused || _endsAt == null) return;
    if (!_advanceIfRanOut()) setState(() {});
  }

  /// Returns whether the running phase had run out. Several events ask, and
  /// only the first may advance it, since work running out logs a set.
  bool _advanceIfRanOut() {
    final DateTime? endsAt = _endsAt;
    if (endsAt == null || DateTime.now().isBefore(endsAt)) return false;
    _advancePhase(_phase);
    return true;
  }

  void _advancePhase(TimerPhase phase) {
    if (phase == TimerPhase.setup) {
      if (widget.planContext.workDuration > Duration.zero) {
        _startPhase(TimerPhase.work);
        return;
      }
      _endWithoutLogging(TimerPhase.go);
      return;
    }
    if (phase == TimerPhase.rest) {
      // The set was logged before rest started.
      _endWithoutLogging(TimerPhase.complete);
      return;
    }
    _completeTimedWork();
  }

  /// Only a timed work phase running out means the set was performed.
  void _completeTimedWork() {
    _endWithoutLogging(TimerPhase.complete);
    unawaited(widget.onCompleted());
  }

  void _endWithoutLogging(TimerPhase endedPhase) {
    _ticker?.cancel();
    setState(() {
      _phase = endedPhase;
      _pausedRemaining = null;
      _endsAt = null;
    });
    _persistence.clear();
  }

  void _pauseTimer() {
    if (!_isRunningPhase || _isPaused) return;
    _ticker?.cancel();
    final Duration paused = _liveRemaining() ?? Duration.zero;
    setState(() {
      _pausedRemaining = paused;
      _endsAt = null;
    });
    _persistence.persistPaused(phase: _phase, pausedRemaining: paused);
    _persistence.cancelNotification();
  }

  void _resumeTimer() {
    if (!_isRunningPhase || !_isPaused) return;
    final DateTime endsAt = DateTime.now().add(_pausedRemaining!);
    setState(() {
      _endsAt = endsAt;
      _pausedRemaining = null;
    });
    _startTicker();
    _persistence.persistRunning(phase: _phase, endsAt: endsAt);
    _schedulePhaseNotification(phase: _phase, endsAt: endsAt);
  }

  void _resetTimer() {
    _ticker?.cancel();
    setState(() {
      _phase = TimerPhase.idle;
      _pausedRemaining = null;
      _endsAt = null;
    });
    _persistence.clear();
  }

  /// Never ends a hold: that would log a set that was not finished.
  void _skipToSet() {
    if (_phase != TimerPhase.setup && _phase != TimerPhase.rest) return;
    _advancePhase(_phase);
  }

  void _addTime(Duration added) {
    if (!_isRunningPhase) return;
    if (_isPaused) {
      final Duration extended = _pausedRemaining! + added;
      setState(() => _pausedRemaining = extended);
      _persistence.persistPaused(phase: _phase, pausedRemaining: extended);
      return;
    }
    final DateTime extendedEndsAt = _endsAt!.add(added);
    setState(() => _endsAt = extendedEndsAt);
    _persistence.persistRunning(phase: _phase, endsAt: extendedEndsAt);
    _schedulePhaseNotification(phase: _phase, endsAt: extendedEndsAt);
  }

  Duration _durationForPhase(TimerPhase phase) => switch (phase) {
    TimerPhase.setup => widget.planContext.setupDuration,
    TimerPhase.work => widget.planContext.workDuration,
    TimerPhase.rest => widget.planContext.restDuration,
    TimerPhase.idle || TimerPhase.go || TimerPhase.complete => Duration.zero,
  };

  void _schedulePhaseNotification({
    required TimerPhase phase,
    required DateTime endsAt,
  }) {
    _persistence.scheduleNotification(
      phase: phase,
      endsAt: endsAt,
      exerciseName: widget.planContext.exercise.name,
    );
  }
}
