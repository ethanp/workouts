import 'dart:async';

import 'package:ethan_ui/ethan_ui.dart';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/add_note_sheet.dart';
import 'package:workouts/features/active_session/block_progress.dart';
import 'package:workouts/features/active_session/block_view.dart';
import 'package:workouts/features/active_session/early_stopped_notifier.dart';
import 'package:workouts/features/active_session/session_resume/block_navigation_bar.dart';
import 'package:workouts/features/active_session/session_resume/keyboard_enter_accessory.dart';
import 'package:workouts/features/active_session/session_resume/session_ending_screen.dart';
import 'package:workouts/features/active_session/session_resume/session_finish_sheet.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_action_row.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_metrics_panel.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';
import 'package:workouts/providers/watch_connectivity_provider.dart';
import 'package:workouts/widgets/delete_confirmation_dialog.dart';

class const SessionResumeBody({required final Session session})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<SessionResumeBody> createState() => _SessionResumeBodyState();
}

class _SessionResumeBodyState() extends ConsumerState<SessionResumeBody> {
  late final PageController _pageController;
  Timer? _timer;
  late int _currentBlockIndex;

  /// Session id we've already auto-shown the finish sheet for. Prevents
  /// the prompt from re-appearing if the user dismisses it and then keeps
  /// poking around (or if the all-done signal flickers off and back on
  /// because they unlogged a set and then re-logged it).
  String? _autoPromptedSessionId;

  /// Block indices we have already auto-scrolled away from after they
  /// became done. Tracking the set (rather than just "last index") means
  /// a manual back-swipe to a completed earlier block doesn't re-trigger
  /// the auto-advance.
  final Set<int> _autoAdvancedFromBlocks = {};

  /// How long to leave the just-completed block on screen before sliding
  /// to the next one. Long enough for the green-tinted "all done" cards
  /// to register visually; short enough to not feel sluggish.
  static const _autoAdvanceDelay = Duration(milliseconds: 700);

  @override
  void initState() {
    super.initState();
    // Resume on the block that still has work — i.e. the first block whose
    // exercises aren't all either fully logged or marked stopped-early.
    // Otherwise opening a part-finished session always lands on block 1
    // even if the user is on block 4.
    _currentBlockIndex = _firstBlockWithWork(widget.session);
    _pageController = PageController(initialPage: _currentBlockIndex);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  /// Returns the index of the first block in [session] that has at least one
  /// exercise that is neither fully logged nor flagged as early-stopped.
  /// Falls back to 0 when every block is complete — the all-done auto
  /// prompt handles the next-step UX from there.
  int _firstBlockWithWork(Session session) {
    for (var blockIndex = 0; blockIndex < session.blocks.length; blockIndex++) {
      final progress = ref.read(
        blockProgressProvider(session.blocks[blockIndex]),
      );
      if (progress.firstUnfinishedExercise() != null) return blockIndex;
    }
    return 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Session? activeSession = ref.watch(activeSessionProvider).value;
    final Session session = activeSession ?? widget.session;
    final bool usesPairedWatch = defaultTargetPlatform == TargetPlatform.iOS;
    if (usesPairedWatch) ref.watch(watchHeartRateRecordingProvider);
    final heartRateSamples =
        ref.watch(heartRateSamplesStreamProvider(session.id)).value ?? const [];
    final bool? watchConnected = usesPairedWatch
        ? ref.watch(watchConnectionStatusProvider).value ?? false
        : null;
    final bool keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    ref.listen<bool>(sessionAllExercisesDoneProvider, (previous, next) {
      if (!next) return;
      if (_autoPromptedSessionId == session.id) return;
      _autoPromptedSessionId = session.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _completeSession(context);
      });
    });

    _maybeAutoAdvanceBlock(session);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: _appHeader(session),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!keyboardVisible) ...[
                  SelectionArea(
                    child: SessionResumeMetricsPanel(
                      session: session,
                      heartRateSamples: heartRateSamples,
                      watchConnected: watchConnected,
                      onTogglePause: () => _togglePause(session),
                      onAddNote: () => _showAddNoteSheet(context, session),
                      onClockCutRequested: _confirmClockCut,
                    ),
                  ),
                  if (session.blocks.isNotEmpty) blockNavigation(session),
                ],
                _blockPager(session),
              ],
            ),
            if (keyboardVisible)
              KeyboardEnterAccessory(
                onKeyboardDismissRequested: _dismissKeyboard,
              ),
          ],
        ),
      ),
    );
  }

  bool get _canGoPrevious => _currentBlockIndex > 0;

  bool _canGoNext(Session session) {
    return _currentBlockIndex < session.blocks.length - 1;
  }

  EAppHeader _appHeader(Session session) {
    return EAppHeader(
      title: session.elapsedAt(DateTime.now()).formattedClock,
      subtitle: session.isPaused ? 'Paused' : null,
      automaticallyImplyLeading: false,
      leading: IconButton(
        tooltip: 'Hide session',
        onPressed: () => ref.read(sessionUIVisibilityProvider.notifier).hide(),
        icon: const Icon(Icons.expand_more),
      ),
      actions: [
        TextButton(
          onPressed: () => _completeSession(context),
          child: const Text('Finish'),
        ),
      ],
    );
  }

  Widget blockNavigation(Session session) => BlockNavigationBar(
    blockNumber: _currentBlockIndex + 1,
    totalBlocks: session.blocks.length,
    onPrevious: _canGoPrevious
        ? () => _goToBlock(_currentBlockIndex - 1)
        : null,
    onNext: _canGoNext(session)
        ? () => _goToBlock(_currentBlockIndex + 1)
        : null,
  );

  /// No [SelectionArea] may wrap the pager: a selection keeps a swiped-away
  /// block alive with no position on screen, and selecting again then asserts.
  /// Each selectable part of a block brings its own.
  Widget _blockPager(Session session) {
    return Expanded(
      child: PageView.builder(
        controller: _pageController,
        itemCount: session.blocks.length,
        onPageChanged: (int blockIndex) {
          setState(() => _currentBlockIndex = blockIndex);
        },
        itemBuilder: (context, blockIndex) {
          return BlockView(block: session.blocks[blockIndex]);
        },
      ),
    );
  }

  /// When the current block's exercises are all logged or stopped-early,
  /// slide to the next block. Skips when this is the last block (the
  /// session-all-done listener handles the finish prompt instead) or when
  /// we've already auto-advanced from this block in this session.
  void _maybeAutoAdvanceBlock(Session session) {
    if (session.blocks.isEmpty) return;
    if (_currentBlockIndex >= session.blocks.length - 1) return;
    if (_autoAdvancedFromBlocks.contains(_currentBlockIndex)) return;
    final block = session.blocks[_currentBlockIndex];
    if (!ref.watch(blockProgressProvider(block)).allComplete) return;

    final triggeredFromBlock = _currentBlockIndex;
    _autoAdvancedFromBlocks.add(triggeredFromBlock);
    Future.delayed(_autoAdvanceDelay, () {
      if (!mounted) return;
      // Don't fight a manual page change that landed during the delay,
      // and don't loop past the end of the session.
      if (_currentBlockIndex != triggeredFromBlock) return;
      if (_currentBlockIndex >= session.blocks.length - 1) return;
      _goToBlock(_currentBlockIndex + 1);
    });
  }

  void _goToBlock(int blockIndex) {
    _pageController.animateToPage(
      blockIndex,
      duration: EMotion.emphasized,
      curve: EMotion.curve,
    );
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _showAddNoteSheet(BuildContext context, Session session) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => AddNoteSheet(
        sessionId: session.id,
        currentBlockId: session.blocks.isEmpty
            ? null
            : session.blocks[_currentBlockIndex].id,
      ),
    );
  }

  Future<void> _togglePause(Session session) async {
    final activeSessionNotifier = ref.read(activeSessionProvider.notifier);
    if (session.isPaused) {
      await activeSessionNotifier.resume();
      return;
    }
    await activeSessionNotifier.pause();
  }

  Future<void> _confirmClockCut() async {
    final ActiveSessionNotifier activeSessionNotifier = ref.read(
      activeSessionProvider.notifier,
    );
    final int minutes = SessionResumeActionRow.clockCut.inMinutes;
    final bool confirmed = await confirmDeleteDialog(
      context,
      title: 'Cut the last $minutes minutes?',
      content:
          'The session clock goes back $minutes minutes and the heart rate '
          'from that time is deleted. Logged sets stay.',
      confirmLabel: 'Cut',
    );
    if (!confirmed) return;
    try {
      await activeSessionNotifier.cutFromClock(SessionResumeActionRow.clockCut);
    } catch (error, stackTrace) {
      errorBus.add(AppError('Cut session time', error, stackTrace));
    }
  }

  /// Saves before the ending shows, so nothing there has to be answered.
  Future<void> _completeSession(BuildContext context) async {
    // Saving removes this screen, so hold what outlives it before any await.
    final ActiveSessionNotifier activeSessionNotifier = ref.read(
      activeSessionProvider.notifier,
    );
    final NavigatorState navigator = Navigator.of(context);
    final BuildContext appContext = navigator.context;
    final Session finishing =
        ref.read(activeSessionProvider).value ?? widget.session;
    final SessionFinishAction? action = await SessionFinishSheet.show(context);
    switch (action) {
      case SessionFinishAction.save:
        try {
          await activeSessionNotifier.complete();
        } catch (error, stackTrace) {
          errorBus.add(AppError('Save session', error, stackTrace));
          return;
        }
        if (!navigator.mounted) return;
        await navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => SessionEndingScreen(finishedSession: finishing),
          ),
        );
      case SessionFinishAction.discard:
        if (!appContext.mounted) return;
        final bool confirmed = await confirmDeleteDialog(
          appContext,
          title: 'Discard session?',
          content: 'This session and its logged sets are removed.',
        );
        if (confirmed) await activeSessionNotifier.discard();
      case SessionFinishAction.cancel:
      case null:
        break;
    }
  }
}
