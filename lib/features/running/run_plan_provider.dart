import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';

/// Today's run suggestion, worked out again whenever the training history is
/// read again, which includes each return to the app.
final runPlanProvider = FutureProvider<RunPlan>((ref) async {
  final llmService = ref.watch(llmServiceProvider);
  final TrainingHistory history = await ref.watch(
    trainingHistoryProvider.future,
  );
  final httpClient = http.Client();
  try {
    return await llmService.planRun(history, httpClient: httpClient);
  } finally {
    httpClient.close();
  }
});
