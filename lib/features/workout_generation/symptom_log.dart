import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:http/http.dart' as http;
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';

const _log = ELogger('SymptomLog');

/// One symptom over [SymptomLog.days], however often it was noted.
class const LoggedSymptom({
  required final String name,
  required final int timesNoted,
  required final int worstSeverity,
  required final int latestSeverity,
  required final DateTime latestAt,

  /// What was written with it, newest first.
  final List<String> remarks = const [],
});

/// A condition that is ongoing, or ended within [SymptomLog.days].
class const LoggedCondition({
  required final String name,
  required final DateTime startedAt,
  final DateTime? resolvedAt,

  /// Null when no symptom was logged against it within [SymptomLog.days].
  final DateTime? lastNotedAt,
});

/// What the Health app holds that bears on today's session. The coach is an
/// outside service, so free notes, condition notes, medications, doses and
/// check-ins are not read.
class const SymptomLog({
  final List<LoggedSymptom> symptoms = const [],
  final List<LoggedCondition> conditions = const [],
}) {
  static const days = 14;

  /// From the `health_notes` and `conditions` rows of Health's server, deleted
  /// ones already left out.
  factory fromRows({
    required List<Map<String, dynamic>> noteRows,
    required List<Map<String, dynamic>> conditionRows,
  }) {
    final newestNotes = noteRows.sortedBy<DateTime>(_writtenAt).reversed;
    final entries = [
      for (final note in newestNotes)
        for (final Map<String, dynamic> symptom
            in (jsonDecode(note['symptoms_list'] as String) as List).cast())
          if ((symptom['major_component'] as String).trim().isNotEmpty)
            (at: _writtenAt(note), symptom: symptom),
    ];
    // Spellings that differ only in case are one symptom, as in Health.
    final bySymptom = groupBy(
      entries,
      (entry) => _nameOf(entry.symptom).toLowerCase(),
    );
    return SymptomLog(
      symptoms: [
        for (final noted in bySymptom.values)
          LoggedSymptom(
            name: _nameOf(noted.first.symptom),
            timesNoted: noted.length,
            worstSeverity: noted
                .map((entry) => entry.symptom['severity_level'] as int)
                .max,
            latestSeverity: noted.first.symptom['severity_level'] as int,
            latestAt: noted.first.at,
            remarks: {
              for (final entry in noted)
                (entry.symptom['additional_notes'] as String? ?? '').trim(),
            }.where((words) => words.isNotEmpty).toList(),
          ),
      ],
      conditions: [
        for (final row in conditionRows)
          LoggedCondition(
            name: row['name'] as String,
            startedAt: (row['start_date'] as String).asLocalDateTime,
            resolvedAt: row['condition_status'] == 'resolved'
                ? (row['end_date'] as String?)?.asLocalDateTime
                : null,
            lastNotedAt: entries
                .firstWhereOrNull(
                  (entry) => entry.symptom['condition_id'] == row['id'],
                )
                ?.at,
          ),
      ],
    );
  }

  static DateTime _writtenAt(Map<String, dynamic> note) =>
      (note['date_time'] as String).asLocalDateTime;

  static String _nameOf(Map<String, dynamic> symptom) {
    final major = (symptom['major_component'] as String).trim();
    final minor = (symptom['minor_component'] as String? ?? '').trim();
    return minor.isEmpty ? major : '$major ($minor)';
  }
}

/// Reads Health's server, which the Health app on the phone syncs to.
class SymptomLogReader({required final String postgrestUrl}) {
  static const _patience = Duration(seconds: 8);

  /// Empty when it cannot be read, so that a session can still be built.
  Future<SymptomLog> read(http.Client httpClient, {DateTime? now}) async {
    final since = (now ?? clock.now())
        .subtract(const Duration(days: SymptomLog.days))
        .toIso8601String()
        .substring(0, 10);
    try {
      final [noteRows, conditionRows] = await Future.wait([
        _rows(httpClient, 'health_notes', {
          'select': 'date_time,symptoms_list',
          'date_time': 'gte.$since',
        }),
        _rows(httpClient, 'conditions', {
          'select': 'id,name,start_date,end_date,condition_status',
          'or': '(condition_status.eq.active,end_date.gte.$since)',
        }),
      ]);
      return SymptomLog.fromRows(
        noteRows: noteRows,
        conditionRows: conditionRows,
      );
    } catch (error, stackTrace) {
      _log.warn('Building without the Health log: $error');
      error.offerReport('Health log', stackTrace);
      return const SymptomLog();
    }
  }

  Future<List<Map<String, dynamic>>> _rows(
    http.Client httpClient,
    String table,
    Map<String, String> query,
  ) async {
    final response = await httpClient
        .get(
          Uri.parse('$postgrestUrl/$table')
              .replace(queryParameters: {...query, 'is_deleted': 'eq.0'}),
        )
        .timeout(_patience);
    if (response.statusCode != 200) {
      throw http.ClientException(
        'Health $table: ${response.statusCode} ${response.body}',
      );
    }
    return (jsonDecode(utf8.decode(response.bodyBytes)) as List).cast();
  }
}
