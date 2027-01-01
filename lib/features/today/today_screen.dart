import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/features/progress/ankle_question.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/today/draft_review_provider.dart';
import 'package:workouts/features/today/draft_review_view.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/body_check_in/body_check_in_sheet.dart';
import 'package:workouts/features/quick_dos/quick_dos_card.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/settings/settings_gear.dart';
import 'package:workouts/features/today/building_session_view.dart';
import 'package:workouts/features/today/request_field.dart';
import 'package:workouts/features/today/run_plan_card.dart';
import 'package:workouts/features/today/session_in_progress_card.dart';
import 'package:workouts/features/today/today_cards.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/context_builder.dart';

/// What should I do now? One typed request becomes one session.
class const TodayScreen({super.key}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState() extends ConsumerState<TodayScreen> {
  static const _singleColumnWidth = 560.0;

  late final TextEditingController _requestController;
  late final AppLifecycleListener _lifecycle;
  String? _locationId;
  String? _readyTemplateId;

  /// The original request is open instead of the draft.
  bool _isStartingOver = false;

  @override
  void initState() {
    super.initState();
    _requestController = TextEditingController(
      text: switch (ref.read(sessionBuildProvider)) {
        SessionBuilding(:final request) ||
        SessionBuildFailed(:final request) => request.words,
        SessionBuildIdle() => '',
      },
    );
    ref.listenManual(
      todayStateProvider,
      (_, next) => _showRequestOfReadySession(next.value),
      fireImmediately: true,
    );
    // The day may have changed while the app was away.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(trainingHistoryProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _requestController.dispose();
    super.dispose();
  }

  /// Fills the field with the words of a newly ready session, and empties it
  /// once that session is no longer waiting. Typing is otherwise left alone.
  void _showRequestOfReadySession(TodayState? today) {
    if (today == null) return;
    final ready = today is TodayReady ? today : null;
    if (ready?.template.id == _readyTemplateId) return;
    _readyTemplateId = ready?.template.id;
    _requestController.text = ready?.request ?? '';
    _isStartingOver = false;
  }

  @override
  Widget build(BuildContext context) {
    final showsDraft = _isDraftInReview(
      ref.watch(todayStateProvider).value,
      ref.watch(sessionBuildProvider),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(
        title: 'Today',
        actions: [
          if (showsDraft)
            IconButton(
              tooltip: 'Start over',
              onPressed: _startOver,
              icon: const Icon(Icons.restart_alt),
            ),
          const SettingsGear(),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: ref
            .watch(todayStateProvider)
            .when(
              skipLoadingOnReload: true,
              data: _content,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Padding(
                padding: ELayout.pagePadding,
                child: Text('Today could not load: $error', style: EText.error),
              ),
            ),
      ),
    );
  }

  Widget _content(TodayState today) {
    final build = ref.watch(sessionBuildProvider);
    if (today is TodayReady && _isDraftInReview(today, build)) {
      return DraftReviewView(today);
    }
    return EPageList(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [_narrow(_column(_cards(today, build)))],
    );
  }

  bool _isDraftInReview(TodayState? today, SessionBuild build) =>
      today is TodayReady && build is! SessionBuilding && !_isStartingOver;

  void _startOver() {
    ref.read(draftReviewProvider.notifier).cancelUpdate();
    setState(() => _isStartingOver = true);
  }

  Widget _narrow(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _singleColumnWidth),
      child: child,
    ),
  );

  Widget _column(List<Widget> cards) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ELayout.spaceMd,
    children: cards,
  );

  List<Widget> _cards(TodayState today, SessionBuild build) {
    return switch (today) {
      TodayInProgress() => [
        SessionInProgressCard(
          today: today,
          onOpened: () => ref
              .read(activeSessionProvider.notifier)
              .resumeExisting(today.session),
        ),
        if (ref.watch(trainingHistoryProvider).value case final history?) ...[
          QuickDosCard(history),
          _botheringEntry(history),
          ?_runCard(),
        ],
      ],
      _ when build is SessionBuilding => [
        BuildingSessionView(
          words: build.request.words,
          onCancelled: ref.read(sessionBuildProvider.notifier).cancel,
        ),
      ],
      TodayReady() => [
        _requestField(build, RequestPrompt.startOver),
        TextButton(
          onPressed: () => setState(() => _isStartingOver = false),
          child: const Text('Back to plan'),
        ),
      ],
      TodayOpen(finishedToday: true) => [
        const DoneForTodayCard(),
        _requestField(build, RequestPrompt.somethingElse),
        QuickDosCard(today.history),
        _botheringEntry(today.history),
        if (today.history.freedom.ask)
          AnkleQuestion(today.history.freedom.yesterday!),
        ?_runCard(),
      ],
      TodayOpen() => [
        if (today.history.returnAfterGap case final gap?) WelcomeBack(gap),
        _requestField(build, RequestPrompt.firstOfTheDay),
        QuickDosCard(today.history),
        _botheringEntry(today.history),
        CardioPointsCard(today.history.cardioPointsPastSevenDays),
        if (today.history.freedom.ask)
          AnkleQuestion(today.history.freedom.yesterday!),
        ?_runCard(),
      ],
    };
  }

  /// Absent until the first answer about today's run is in.
  Widget? _runCard() => switch (ref.watch(runPlanProvider).value) {
    final plan? => RunPlanCard(plan),
    null => null,
  };

  Widget _requestField(SessionBuild build, RequestPrompt prompt) {
    return RequestField(
      prompt: prompt,
      controller: _requestController,
      locations: ref.watch(locationsProvider).value ?? const [],
      selectedLocationId: _locationId,
      onLocationSelected: (locationId) =>
          setState(() => _locationId = locationId),
      onSubmitted: _buildSession,
      failureMessage: build is SessionBuildFailed ? build.message : null,
    );
  }

  /// Today's answer once given; before that the question, with what was last
  /// bothering kept in view.
  Widget _botheringEntry(TrainingHistory history) {
    final latest = history.checkIns.lastOrNull;
    final answeredToday =
        latest != null && history.daysAgo(latest.recordedAt) == 0
        ? latest
        : null;
    return ECard(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BodyCheckInQuestion(
            key: ValueKey(history.now.dayKey),
            answered: answeredToday,
          ),
          if (answeredToday == null && latest != null && !latest.isAllGood) ...[
            ELayout.vSpace.sm,
            Text(history.lastBothering(latest), style: EText.body.small.muted),
          ],
        ],
      ),
    );
  }

  void _buildSession() {
    FocusManager.instance.primaryFocus?.unfocus();
    ref
        .read(sessionBuildProvider.notifier)
        .submit(
          SessionRequest(
            words: _requestController.text.trim(),
            location: ref
                .read(locationsProvider)
                .value
                ?.where((location) => location.id == _locationId)
                .firstOrNull,
          ),
        );
  }
}
