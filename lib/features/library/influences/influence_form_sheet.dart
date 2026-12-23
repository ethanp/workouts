import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/training_influence.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/influences_repository_powersync.dart';
import 'package:workouts/widgets/connection_gated_widget.dart';

class const InfluenceFormSheet({final TrainingInfluence? existing})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<InfluenceFormSheet> createState() => _InfluenceFormSheetState();
}

class _InfluenceFormSheetState() extends ConsumerState<InfluenceFormSheet> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _principleControllers = <TextEditingController>[];
  bool _generating = false;
  bool _hasFields = false;
  String? _errorMessage;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _nameController.text = widget.existing!.name;
      _descriptionController.text = widget.existing!.description;
      _populatePrinciples(widget.existing!.principles);
      _hasFields = true;
    }
  }

  void _populatePrinciples(List<String> principles) {
    for (final controller in _principleControllers) {
      controller.dispose();
    }
    _principleControllers.clear();
    for (final principle in principles) {
      _principleControllers.add(TextEditingController(text: principle));
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    for (final controller in _principleControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _sheetPanel(child: _sheetContent());
  }

  Widget _sheetPanel({required Widget child}) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ELayout.radiusXl),
        ),
      ),
      child: SafeArea(top: false, child: child),
    );
  }

  Widget _sheetContent() {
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
            _isEditing ? 'Edit influence' : 'Add influence',
            style: EText.sectionTitle,
            textAlign: TextAlign.center,
          ),
          ELayout.vSpace.xl,
          _nameField(),
          ELayout.vSpace.lg,
          if (_hasFields) ...[
            _descriptionField(),
            ELayout.vSpace.lg,
            _principlesFields(),
            ELayout.vSpace.lg,
          ],
          if (_errorMessage != null) ...[_errorBanner(), ELayout.vSpace.lg],
          _actionButtons(),
          ELayout.vSpace.md,
          _cancelButton(),
        ],
      ),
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

  Widget _nameField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Name',
          style: EText.caption.copyWith(
            color: EColors.textTertiary,
            fontWeight: EText.emphasisWeight,
          ),
        ),
        ELayout.vSpace.sm,
        TextField(
          controller: _nameController,
          onChanged: (_) => setState(() {}),
          style: EText.body.medium.copyWith(color: EColors.textPrimary),
          decoration: const InputDecoration(
            hintText: 'e.g., Pavel Tsatsouline, Starting Strength',
          ),
        ),
      ],
    );
  }

  Widget _descriptionField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Description',
          style: EText.caption.copyWith(
            color: EColors.textTertiary,
            fontWeight: EText.emphasisWeight,
          ),
        ),
        ELayout.vSpace.sm,
        TextField(
          controller: _descriptionController,
          maxLines: 2,
          style: EText.body.medium.copyWith(color: EColors.textPrimary),
          decoration: const InputDecoration(
            hintText: 'One-sentence description',
          ),
        ),
      ],
    );
  }

  Widget _principlesFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Key Principles',
              style: EText.caption.copyWith(
                color: EColors.textTertiary,
                fontWeight: EText.emphasisWeight,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Add principle',
              onPressed: _addPrinciple,
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.add_circle_outline,
                size: 20,
                color: EColors.accent,
              ),
            ),
          ],
        ),
        ELayout.vSpace.sm,
        ...List.generate(_principleControllers.length, _principleRow),
      ],
    );
  }

  Widget _principleRow(int principleIndex) {
    return Padding(
      padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: ELayout.spaceMd),
            child: Text(
              '•',
              style: EText.body.medium.copyWith(color: EColors.accent),
            ),
          ),
          ELayout.hSpace.sm,
          Expanded(
            child: TextField(
              controller: _principleControllers[principleIndex],
              maxLines: null,
              style: EText.body.medium.copyWith(color: EColors.textPrimary),
              decoration: const InputDecoration(),
            ),
          ),
          IconButton(
            tooltip: 'Remove principle',
            onPressed: () => _removePrinciple(principleIndex),
            visualDensity: VisualDensity.compact,
            icon: const Icon(
              Icons.remove_circle_outline,
              size: 18,
              color: EColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  void _addPrinciple() {
    setState(() {
      _principleControllers.add(TextEditingController());
    });
  }

  void _removePrinciple(int principleIndex) {
    setState(() {
      _principleControllers[principleIndex].dispose();
      _principleControllers.removeAt(principleIndex);
    });
  }

  Widget _errorBanner() {
    return Container(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: BoxDecoration(
        color: EColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
      ),
      child: Text(
        _errorMessage!,
        style: EText.body.medium.copyWith(color: EColors.danger),
      ),
    );
  }

  Widget _actionButtons() {
    final canGenerate = _nameController.text.trim().isNotEmpty && !_generating;
    final canSave =
        _hasFields &&
        _nameController.text.trim().isNotEmpty &&
        _descriptionController.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_hasFields)
          FilledButton(
            onPressed: canSave ? _save : null,
            child: Text(_isEditing ? 'Save' : 'Add Influence'),
          ),
        if (_hasFields) ELayout.vSpace.sm,
        ConnectionGatedWidget(
          child: _hasFields
              ? TextButton(
                  onPressed: canGenerate ? _generate : null,
                  child: _generateButtonChild(),
                )
              : FilledButton(
                  onPressed: canGenerate ? _generate : null,
                  child: _generateButtonChild(),
                ),
        ),
      ],
    );
  }

  Widget _generateButtonChild() {
    if (_generating) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.auto_awesome, size: 16),
        ELayout.hSpace.xs,
        Text(_hasFields ? 'Revise with AI' : 'Generate with AI'),
      ],
    );
  }

  Widget _cancelButton() {
    return TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text('Cancel', style: TextStyle(color: EColors.textTertiary)),
    );
  }

  List<String> get _currentPrinciples => _principleControllers
      .map((controller) => controller.text.trim())
      .where((text) => text.isNotEmpty)
      .toList();

  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _errorMessage = null;
    });

    try {
      final llm = ref.read(llmServiceProvider);
      final influenceId = widget.existing?.id ?? const Uuid().v4();
      final description = _descriptionController.text.trim();
      final principles = _currentPrinciples;

      final influence = await llm.generateInfluenceDetails(
        id: influenceId,
        name: _nameController.text.trim(),
        currentDescription: description.isNotEmpty ? description : null,
        currentPrinciples: principles.isNotEmpty ? principles : null,
      );
      if (!mounted) return;
      setState(() {
        _descriptionController.text = influence.description;
        _populatePrinciples(influence.principles);
        _hasFields = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = '$error');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final influenceId = widget.existing?.id ?? const Uuid().v4();
    final influence = TrainingInfluence(
      id: influenceId,
      name: _nameController.text.trim(),
      description: _descriptionController.text.trim(),
      principles: _currentPrinciples,
      isActive: widget.existing?.isActive ?? true,
    );

    try {
      final repository = ref.read(influencesRepositoryPowerSyncProvider);
      if (_isEditing) {
        await repository.updateInfluence(influence);
      } else {
        await repository.addInfluence(influence);
      }
      if (navigator.canPop()) navigator.pop();
    } catch (error, stackTrace) {
      errorBus.add(AppError('Save influence', error, stackTrace));
    }
  }
}
