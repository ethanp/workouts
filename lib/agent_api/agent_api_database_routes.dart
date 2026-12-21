import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:powersync/powersync.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:sqlite3/common.dart';

/// Read-only SQL over the app's local database: every synced table, so an
/// agent can answer questions the template routes do not cover (sessions,
/// history, today's workout as stored).
class AgentApiDatabaseRoutes({required final ProviderContainer container}) {
  static const maxRows = 500;

  static final _readOnlyStatement = RegExp(
    r'^\s*(select|with)\b',
    caseSensitive: false,
  );

  void mount(Router router) {
    router
      ..post('/query', _query)
      ..get('/schema', _schema);
  }

  Future<PowerSyncDatabase> get _database =>
      container.read(powerSyncDatabaseProvider.future);

  /// Runs one SELECT (or WITH ... SELECT) and returns at most [maxRows] rows.
  /// `params` fill `?` placeholders. The statement runs on a read connection,
  /// so SQLite itself refuses writes; the keyword check only turns the
  /// obvious misuse into a clear message.
  Future<Response> _query(Request request) async {
    final Map<String, dynamic> body = await request.readJsonObject();
    final String sql = body.requiredString('sql');
    if (!_readOnlyStatement.hasMatch(sql)) {
      throw ArgumentError('Only SELECT or WITH queries are allowed.');
    }
    if (sql.trim().replaceFirst(RegExp(r';\s*$'), '').contains(';')) {
      throw ArgumentError('Send one statement.');
    }
    final List<Object?> params = (body['params'] as List<dynamic>?) ?? const [];
    final PowerSyncDatabase database = await _database;
    final resultSet = await _rejectingBadSql(
      () => database.getAll(sql, params),
    );
    final bool truncated = resultSet.length > maxRows;
    return jsonOk({
      'columns': resultSet.columnNames,
      'rows': [
        for (final row in resultSet.take(maxRows))
          [for (final column in resultSet.columnNames) _jsonSafe(row[column])],
      ],
      'rowCount': resultSet.length,
      'truncated': truncated,
    });
  }

  /// SQLite refusing the statement (a write, a typo) is the caller's mistake,
  /// so it surfaces as a 400 rather than an app error.
  Future<T> _rejectingBadSql<T>(Future<T> Function() runQuery) async {
    try {
      return await runQuery();
    } on SqliteException catch (error) {
      throw ArgumentError(error.message);
    }
  }

  /// Table and column names, so a query can be written without guessing.
  Future<Response> _schema(Request request) async {
    final PowerSyncDatabase database = await _database;
    final tableRows = await database.getAll(
      "SELECT name FROM sqlite_master WHERE type = 'view' "
      "AND name NOT LIKE 'ps_%' ORDER BY name",
    );
    final Map<String, List<String>> columnsByTable = {};
    for (final tableRow in tableRows) {
      final String tableName = tableRow['name'] as String;
      final columnRows = await database.getAll(
        'SELECT name FROM pragma_table_info(?)',
        [tableName],
      );
      columnsByTable[tableName] = [
        for (final columnRow in columnRows) columnRow['name'] as String,
      ];
    }
    return jsonOk({'tables': columnsByTable});
  }

  Object? _jsonSafe(Object? cellValue) =>
      cellValue is List<int> ? '<${cellValue.length} bytes>' : cellValue;
}
