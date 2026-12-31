import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

class const NewTemplateSheet() extends ConsumerStatefulWidget {
  @override
  ConsumerState<NewTemplateSheet> createState() => _NewTemplateSheetState();
}

class _NewTemplateSheetState() extends ConsumerState<NewTemplateSheet> {
  final _nameController = TextEditingController();
  final _goalController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _goalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ELayout.radiusXl),
        ),
      ),
      child: SafeArea(top: false, child: _sheetScrollContent(context)),
    );
  }

  Widget _sheetScrollContent(BuildContext context) {
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(ELayout.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _dragHandle(),
          ELayout.vSpace.lg,
          Text(
            'New template',
            style: EText.sectionTitle,
            textAlign: TextAlign.center,
          ),
          ELayout.vSpace.xl,
          _nameFormField(),
          ELayout.vSpace.lg,
          _goalFormField(),
          ELayout.vSpace.xl,
          _createButton(context),
          ELayout.vSpace.md,
          _cancelButton(context),
        ],
      ),
    );
  }

  Widget _nameFormField() {
    return _formField(
      label: 'Name',
      child: TextField(
        controller: _nameController,
        onChanged: (_) => setState(() {}),
        style: EText.body.medium.copyWith(color: EColors.textPrimary),
        decoration: const InputDecoration(hintText: 'e.g., Upper Body Push'),
      ),
    );
  }

  Widget _goalFormField() {
    return _formField(
      label: 'Goal (optional)',
      child: TextField(
        controller: _goalController,
        maxLines: 2,
        style: EText.body.medium.copyWith(color: EColors.textPrimary),
        decoration: const InputDecoration(
          hintText: 'e.g., Build pressing strength',
        ),
      ),
    );
  }

  Widget _createButton(BuildContext context) {
    return FilledButton(
      onPressed: _nameController.text.trim().isEmpty
          ? null
          : () => _create(context),
      child: const Text('Create Template'),
    );
  }

  Widget _cancelButton(BuildContext context) {
    return TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text('Cancel', style: TextStyle(color: EColors.textTertiary)),
    );
  }

  Widget _dragHandle() => Center(
    child: Container(
      width: 36,
      height: 4,
      decoration: BoxDecoration(
        color: EColors.borderStrong,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );

  Widget _formField({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: EText.caption.copyWith(
            color: EColors.textTertiary,
            fontWeight: EText.emphasisWeight,
          ),
        ),
        ELayout.vSpace.sm,
        child,
      ],
    );
  }

  Future<void> _create(BuildContext context) async {
    final navigator = Navigator.of(context);
    final repository = ref.read(templateRepositoryPowerSyncProvider);
    final template = WorkoutTemplate(
      id: const Uuid().v4(),
      name: _nameController.text.trim(),
      goal: _goalController.text.trim(),
      blocks: const [],
      createdAt: clock.now(),
      updatedAt: clock.now(),
    );
    await repository.saveTemplate(template);
    if (navigator.canPop()) navigator.pop();
  }
}
