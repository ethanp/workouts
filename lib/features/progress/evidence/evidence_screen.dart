import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/progress/answer_verdict_mark.dart';
import 'package:workouts/providers/training_history_provider.dart';

/// The page behind one answer: the verdict and sentence again, then what they
/// rest on. It follows the data while it is open.
class const EvidenceScreen<A extends ProgressAnswer>({
  required final A Function(TrainingHistory history) answerOf,
  required final List<Widget> Function(TrainingHistory history, A answer)
  evidenceOf,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(trainingHistoryProvider);
    final TrainingHistory? history = historyAsync.value;
    final A? answer = history == null ? null : answerOf(history);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(title: answer?.title ?? ''),
      body: SafeArea(
        bottom: false,
        child: answer == null
            ? Center(
                child: historyAsync.hasError
                    ? Text(
                        'Unable to read your progress: ${historyAsync.error}',
                        style: EText.error,
                      )
                    : const CircularProgressIndicator(),
              )
            : SingleChildScrollView(
                padding: ELayout.pagePadding.plusBottomInset(context),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: ELayout.contentMaxWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: ELayout.spaceMd,
                      children: [
                        _verdict(answer),
                        ...evidenceOf(history!, answer),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _verdict(A answer) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnswerVerdictMark(answer.verdict),
        ELayout.vSpace.xs,
        Text(answer.sentence, style: EText.body.medium),
      ],
    );
  }
}
