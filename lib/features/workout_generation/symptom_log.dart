import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/balance/training_history.dart';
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
}) {
  static final _legOrFootWords = RegExp(
    r'\b(ankles?|achilles|foot|feet|toes?|heels?|arch|sole|plantar|shins?|'
    r'calf|calves|soleus|peroneals?|tibial\w*|knees?|legs?|thighs?|'
    r'hamstrings?|quads?|hips?|groin|glutes?|it band)\b',
    caseSensitive: false,
  );

  bool get isInLegOrFoot => _legOrFootWords.hasMatch(name);
}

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

  /// A symptom is current when noted today or on the 2 days before.
  static const _daysCurrent = 3;

  /// The most lately noted first when there are several.
  LoggedSymptom? currentLegOrFootSymptom(TrainingHistory history) => symptoms
      .where(
        (symptom) =>
            symptom.isInLegOrFoot &&
            history.daysAgo(symptom.latestAt) < _daysCurrent,
      )
      .sortedBy<DateTime>((symptom) => symptom.latestAt)
      .lastOrNull;

  /// The log as the coach reads it, dated back from [history]'s today.
  List<String> coachLines(TrainingHistory history) {
    String ago(DateTime moment) => switch (history.daysAgo(moment)) {
      0 => 'today',
      1 => 'yesterday',
      final days => '$days days ago',
    };
    return [
      for (final condition in conditions)
        '- Condition: ${condition.name}, '
            '${condition.resolvedAt == null ? 'ongoing since ${condition.startedAt.toLocal().mdyy}' : 'resolved ${ago(condition.resolvedAt!)}'}, '
            '${condition.lastNotedAt == null ? 'nothing logged against it lately' : 'last logged ${ago(condition.lastNotedAt!)}'}',
      for (final symptom in symptoms)
        '- ${symptom.name}: ${symptom.latestSeverity}/10 ${ago(symptom.latestAt)}'
            '${symptom.timesNoted == 1 ? '' : ', noted ${symptom.timesNoted} times, worst ${symptom.worstSeverity}/10'}'
            '${symptom.remarks.isEmpty ? '' : '. Notes: ${symptom.remarks.join('; ')}'}',
    ];
  }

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

/// Reads Health's server, which the Health app on the phone syncs to, and keeps
/// a copy of what it read on this device.
class SymptomLogReader({required final String postgrestUrl}) {
  static const _patience = Duration(seconds: 8);
  static const _copyKey = 'health_log_copy';

  /// When the server cannot be read, the copy from the last time it could, cut
  /// to the last [SymptomLog.days]. Empty when there is no copy either, so that
  /// a session can still be built.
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
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        _copyKey,
        jsonEncode({'notes': noteRows, 'conditions': conditionRows}),
      );
      return SymptomLog.fromRows(
        noteRows: noteRows,
        conditionRows: conditionRows,
      );
    } catch (error, stackTrace) {
      final preferences = await SharedPreferences.getInstance();
      final copy = preferences.getString(_copyKey);
      if (copy == null) {
        _log.warn('Going without the Health log: $error');
        error.offerReport('Health log', stackTrace);
        return const SymptomLog();
      }
      _log.warn('Using the copy of the Health log: $error');
      return _fromCopy(jsonDecode(copy) as Map<String, dynamic>, since: since);
    }
  }

  SymptomLog _fromCopy(Map<String, dynamic> copy, {required String since}) {
    bool isSince(Object? date) =>
        date != null && (date as String).compareTo(since) >= 0;
    return SymptomLog.fromRows(
      noteRows: [
        for (final Map<String, dynamic> note in (copy['notes'] as List).cast())
          if (isSince(note['date_time'])) note,
      ],
      conditionRows: [
        for (final Map<String, dynamic> condition
            in (copy['conditions'] as List).cast())
          if (condition['condition_status'] == 'active' ||
              isSince(condition['end_date']))
            condition,
      ],
    );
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
