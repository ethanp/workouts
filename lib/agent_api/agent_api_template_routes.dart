import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/workout_template_edit.dart';
import 'package:workouts/models/workout_template_spec.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

/// Create, read, update and delete workout templates, and choose which one is
/// today's workout. Writes go through [TemplateRepositoryPowerSync], so they
/// sync like an in-app edit.
class AgentApiTemplateRoutes({required final ProviderContainer container}) {
  static const defaultPort = 8793;
  static const _uuid = Uuid();

  void mount(Router router) {
    router
      ..get('/templates', _listTemplates)
      ..post('/templates', _createTemplate)
      ..get('/templates/<templateId>', _readTemplate)
      ..put('/templates/<templateId>', _replaceTemplate)
      ..patch('/templates/<templateId>', _editTemplate)
      ..delete('/templates/<templateId>', _deleteTemplate)
      ..get('/today', _readToday)
      ..put('/today', _chooseToday)
      ..delete('/today', _clearToday);
  }

  TemplateRepositoryPowerSync get _repository =>
      container.read(templateRepositoryPowerSyncProvider);

  Future<WorkoutTemplate?> _find(String templateId) async {
    final templates = await _repository.fetchTemplates();
    return templates.where((template) => template.id == templateId).firstOrNull;
  }

  Future<Response> _listTemplates(Request request) async {
    final templates = await _repository.fetchTemplates();
    return jsonOk({
      'templates': [
        for (final template in templates)
          if (!template.isFromRequest) _summary(template),
      ],
    });
  }

  Future<Response> _readTemplate(Request request, String templateId) async {
    final template = await _find(templateId);
    if (template == null) return _missing(templateId);
    return jsonOk(_full(template));
  }

  Future<Response> _createTemplate(Request request) async {
    final template = WorkoutTemplateSpec.decode(
      await request.readJsonObject(),
      templateId: _uuid.v4(),
    );
    await _repository.saveTemplate(template);
    return jsonOk(_full(template));
  }

  Future<Response> _replaceTemplate(Request request, String templateId) async {
    final existing = await _find(templateId);
    if (existing == null) return _missing(templateId);
    final template = WorkoutTemplateSpec.decode(
      await request.readJsonObject(),
      templateId: templateId,
      createdAt: existing.createdAt,
    );
    await _repository.saveTemplate(template);
    return jsonOk(_full(template));
  }

  /// Applies the request's operations to the stored template and saves the
  /// result. An operation that cannot apply, or a result that is not a valid
  /// template, is a 400 and saves nothing.
  Future<Response> _editTemplate(Request request, String templateId) async {
    final existing = await _find(templateId);
    if (existing == null) return _missing(templateId);
    final edit = WorkoutTemplateEdit.fromJson(await request.readJsonObject());
    final template = WorkoutTemplateSpec.decode(
      edit.applyTo(WorkoutTemplateSpec.encode(existing)),
      templateId: templateId,
      createdAt: existing.createdAt,
    );
    await _repository.saveTemplate(template);
    return jsonOk(_full(template));
  }

  Future<Response> _deleteTemplate(Request request, String templateId) async {
    if (await _find(templateId) == null) return _missing(templateId);
    await _repository.deleteTemplate(templateId);
    return jsonOk({'deleted': templateId});
  }

  Future<Response> _readToday(Request request) async {
    final reference = await _repository.fetchTodaysWorkout();
    if (reference == null || !reference.isForToday) {
      return jsonOk({'template': null});
    }
    final template = await _find(reference.templateId);
    if (template == null) return jsonOk({'template': null});
    return jsonOk({
      'template': _summary(template),
      'request': reference.request,
      'reason': reference.reason,
    });
  }

  /// Requires the person's `request`; a missing or blank one is a 400.
  Future<Response> _chooseToday(Request request) async {
    final Map<String, dynamic> body = await request.readJsonObject();
    final String templateId = body.requiredString('templateId');
    final String requested = body.requiredString('request');
    final template = await _find(templateId);
    if (template == null) return _missing(templateId);
    final String reason = body['reason'] as String? ?? '';
    await _repository.chooseTodaysWorkout(
      templateId,
      request: requested,
      reason: reason,
    );
    return jsonOk({
      'template': _summary(template),
      'request': requested,
      'reason': reason,
    });
  }

  Future<Response> _clearToday(Request request) async {
    await _repository.clearTodaysWorkout();
    return jsonOk({'template': null});
  }

  Map<String, dynamic> _summary(WorkoutTemplate template) => {
    'id': template.id,
    'name': template.name,
    'goal': template.goal,
    'blockCount': template.blocks.length,
    'exerciseCount': template.blocks.fold<int>(
      0,
      (count, block) => count + block.exercises.length,
    ),
    'minutes': template.minutes,
  };

  Map<String, dynamic> _full(WorkoutTemplate template) => {
    'id': template.id,
    ...WorkoutTemplateSpec.encode(template),
  };

  Response _missing(String templateId) =>
      jsonError('No template with id $templateId', status: 404);
}
