import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/body_check_in/body_check_in_sheet.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/providers/training_history_provider.dart';

/// What follows saving a session. The session is already saved, so leaving in
/// any way, answered or not, loses nothing.
class const SessionEndingScreen({
  required final Session finishedSession,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: const EAppHeader(
      title: 'Session saved',
      automaticallyImplyLeading: false,
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: ELayout.feedContentMaxWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _afterthoughts(ref)),
              _wayOut(context, ref),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _afterthoughts(WidgetRef ref) => ListView(
    padding: ELayout.pagePadding,
    children: [
      ..._improvements(ref.watch(trainingHistoryProvider)),
      BodyCheckInQuestion(sessionId: finishedSession.id),
    ],
  );

  /// Nothing at all when nothing improved.
  List<Widget> _improvements(AsyncValue<TrainingHistory> history) {
    if (history.hasError) {
      return [
        Text(
          "Couldn't compare with earlier sessions: ${history.error}",
          style: EText.error,
        ),
        ELayout.vSpace.xl,
      ];
    }
    final List<String> improvements =
        history.value?.improvementsIn(finishedSession) ?? const [];
    if (improvements.isEmpty) return const [];
    return [
      Text('What improved', style: EText.sectionTitle),
      ELayout.vSpace.sm,
      for (final improvement in improvements)
        Padding(
          padding: const EdgeInsets.only(bottom: ELayout.spaceXs),
          child: Text(improvement, style: EText.body.small),
        ),
      ELayout.vSpace.xl,
    ];
  }

  Widget _wayOut(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(
      ELayout.spaceLg,
      ELayout.spaceSm,
      ELayout.spaceLg,
      ELayout.spaceMd,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ref.watch(trainingHistoryProvider).value?.hasSoreAnkle ?? false
              ? 'Cardio next? Pick something easy on the ankle, and start it '
                    'on your Watch.'
              : 'Cardio next? Start it on your Watch.',
          style: EText.caption,
          textAlign: TextAlign.center,
        ),
        ELayout.vSpace.md,
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
