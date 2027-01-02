import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/services/backend/service_urls.dart';

final symptomLogReaderProvider = Provider<SymptomLogReader>(
  (ref) => SymptomLogReader(
    postgrestUrl: ref.watch(healthPostgrestUrlProvider),
    readOnlyToken: envStringOr('HEALTH_READ_ONLY_TOKEN', ''),
  ),
);

/// Health's log: the copy on this device at once, then what the server holds
/// now. Read again on every return to the app, which is how what was just
/// noted in Health arrives.
final healthLogProvider = StreamProvider<HealthLog>((ref) async* {
  final SymptomLogReader reader = ref.watch(symptomLogReaderProvider);
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  yield await reader.savedCopy();
  final httpClient = http.Client();
  ref.onDispose(httpClient.close);
  yield await reader.read(httpClient);
});
