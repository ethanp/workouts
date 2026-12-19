import 'package:ethan_utils/ethan_utils.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';
import 'package:workouts/theme/workout_block_type_palette.dart';

class TemplateDetailScreen extends ConsumerStatefulWidget {
  const new({required this.templateId}) : draft = null;
  new draft(WorkoutTemplate this.draft) : templateId = draft.id;

  final String templateId;
  final WorkoutTemplate? draft;

  @override
  ConsumerState<TemplateDetailScreen> createState() =>
      _TemplateDetailScreenState();
}

class _TemplateDetailScreenState() extends ConsumerState<TemplateDetailScreen> {
  final Set<String> _expandedBlockIds = {};
  bool _initializedExpanded = false;
  bool _startingDraft = false;

  @override
  Widget build(BuildContext context) {
    final WorkoutTemplate? template =
        widget.draft ?? ref.watch(templateByIdProvider(widget.templateId));
    if (template == null) return _missingTemplateScaffold();
    _ensureFirstBlockExpanded(template);
    return SelectionArea(child: _scaffold(template));
  }

  void _ensureFirstBlockExpanded(WorkoutTemplate template) {
    if (_initializedExpanded || template.blocks.isEmpty) return;
    _expandedBlockIds.add(template.blocks.first.id);
    _initializedExpanded = true;
  }

  Widget _missingTemplateScaffold() => const Scaffold(
    backgroundColor: Colors.transparent,
    appBar: EAppHeader(title: 'Template'),
    body: SafeArea(child: Center(child: CircularProgressIndicator())),
  );

  Widget _scaffold(WorkoutTemplate template) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(title: template.name),
      body: SafeArea(bottom: false, child: _body(template)),
    );
  }

  Widget _body(WorkoutTemplate template) {
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: ELayout.spaceLg,
        vertical: ELayout.spaceMd,
      ).plusBottomInset(context),
      children: [
        _templateHeader(template),
        ELayout.vSpace.lg,
        _blocksSection(template),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _templateHeader(WorkoutTemplate template) {
    return Container(
      padding: const EdgeInsets.all(ELayout.spaceLg),
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.border),
      ),
      child: _headerContent(template),
    );
  }

  Widget _headerContent(WorkoutTemplate template) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(template.name, style: EText.sectionTitle),
        if (template.goal.isNotEmpty) ...[
          ELayout.vSpace.sm,
          Text(
            template.goal,
            style: EText.body.medium.copyWith(color: EColors.textTertiary),
          ),
        ],
        ELayout.vSpace.md,
        _headerStatsRow(template),
        if (template.notes != null && template.notes!.isNotEmpty) ...[
          ELayout.vSpace.md,
          _headerNotesBox(template),
        ],
        ELayout.vSpace.md,
        _startWorkoutButton(template),
      ],
    );
  }

  Widget _startWorkoutButton(WorkoutTemplate template) {
    final isDraft = widget.draft != null;
    final active = isDraft ? ref.watch(activeSessionProvider) : null;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed:
            _startingDraft ||
                (active != null && (!active.hasValue || active.value != null))
            ? null
            : isDraft
            ? () => _startDraft(template)
            : () => ref.read(activeSessionProvider.notifier).start(template.id),
        child: Text(
          active?.value != null
              ? 'Workout already in progress'
              : _startingDraft
              ? 'Starting…'
              : 'Start workout',
        ),
      ),
    );
  }

  Future<void> _startDraft(WorkoutTemplate draft) async {
    final session = ref.read(activeSessionProvider.notifier);
    final repository = ref.read(templateRepositoryPowerSyncProvider);
    setState(() => _startingDraft = true);
    try {
      await repository.saveTemplate(draft, importDraft: true);
      if (!mounted) return;
      await session.start(draft.id);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t start the workout. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _startingDraft = false);
    }
  }

  Widget _headerStatsRow(WorkoutTemplate template) {
    final totalBlocks = template.blocks.length;
    final totalExercises = template.blocks
        .expand((block) => block.exercises)
        .length;
    return Row(
      children: [
        _metaStat(
          icon: Icons.layers,
          label: '$totalBlocks ${totalBlocks == 1 ? 'block' : 'blocks'}',
        ),
        ELayout.hSpace.lg,
        _metaStat(
          icon: Icons.format_list_bulleted,
          label:
              '$totalExercises ${totalExercises == 1 ? 'exercise' : 'exercises'}',
        ),
      ],
    );
  }

  Widget _headerNotesBox(WorkoutTemplate template) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: BoxDecoration(
        color: EColors.surface,
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
      ),
      child: Text(
        template.notes!,
        style: EText.caption.copyWith(color: EColors.textTertiary),
      ),
    );
  }

  Widget _metaStat({required IconData icon, required String label}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: EColors.textMuted),
        ELayout.hSpace.xs,
        Text(label, style: EText.caption.copyWith(color: EColors.textMuted)),
      ],
    );
  }

  Widget _blocksSection(WorkoutTemplate template) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.layers, size: 12, color: EColors.textMuted),
            ELayout.hSpace.xs,
            Text('Blocks', style: EText.sectionTitle),
          ],
        ),
        ELayout.vSpace.sm,
        ...template.blocks.map(_blockCard),
      ],
    );
  }

  Widget _blockCard(WorkoutBlock block) {
    final isExpanded = _expandedBlockIds.contains(block.id);
    final durationMinutes = block.targetDuration.inMinutes;
    final durationLabel = durationMinutes > 0 ? '${durationMinutes}m' : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
      child: Container(
        decoration: BoxDecoration(
          color: EColors.backgroundLift,
          borderRadius: BorderRadius.circular(ELayout.radiusMd),
          border: Border.all(color: EColors.border),
        ),
        child: Column(
          children: [
            _blockHeader(block, isExpanded, durationLabel),
            if (isExpanded) ...[
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: ELayout.spaceMd),
                color: EColors.border,
              ),
              ...block.exercises.map(
                (exercise) => _exerciseRow(block, exercise),
              ),
              ELayout.vSpace.xs,
            ],
          ],
        ),
      ),
    );
  }

  Widget _blockHeader(
    WorkoutBlock block,
    bool isExpanded,
    String? durationLabel,
  ) {
    return GestureDetector(
      onTap: () => _toggleBlock(block, isExpanded),
      child: Padding(
        padding: const EdgeInsets.all(ELayout.spaceMd),
        child: Row(
          children: [
            _BlockTypeBadge(type: block.type),
            ELayout.hSpace.md,
            Expanded(child: _blockTitleColumn(block, durationLabel)),
            Icon(
              isExpanded ? Icons.expand_less : Icons.expand_more,
              size: 14,
              color: EColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  void _toggleBlock(WorkoutBlock block, bool isExpanded) {
    setState(() {
      if (isExpanded) {
        _expandedBlockIds.remove(block.id);
      } else {
        _expandedBlockIds.add(block.id);
      }
    });
  }

  Widget _blockTitleColumn(WorkoutBlock block, String? durationLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          block.title,
          style: EText.body.medium.copyWith(
            color: EColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        _blockMetaRow(block, durationLabel),
      ],
    );
  }

  Widget _blockMetaRow(WorkoutBlock block, String? durationLabel) {
    return Row(
      children: [
        if (durationLabel != null) ...[
          Text(
            durationLabel,
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
          ELayout.hSpace.sm,
          _dotSeparator(),
          ELayout.hSpace.sm,
        ],
        if (block.rounds > 1) ...[
          Text(
            '${block.rounds} rounds',
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
          ELayout.hSpace.sm,
          _dotSeparator(),
          ELayout.hSpace.sm,
        ],
        Text(
          '${block.exercises.length} ${block.exercises.length == 1 ? 'exercise' : 'exercises'}',
          style: EText.caption.copyWith(color: EColors.textMuted),
        ),
      ],
    );
  }

  Widget _dotSeparator() => Container(
    width: 3,
    height: 3,
    decoration: const BoxDecoration(
      color: EColors.textMuted,
      shape: BoxShape.circle,
    ),
  );

  Widget _exerciseRow(WorkoutBlock block, WorkoutExercise exercise) {
    final warmupSets = WarmupSets(
      plannedSets: exercise.plannedSets,
      exercise: exercise,
      loggedSetCount: 0,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceMd,
        vertical: ELayout.spaceSm,
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 3,
            margin: const EdgeInsets.only(right: ELayout.spaceMd, left: 2),
            decoration: const BoxDecoration(
              color: EColors.textMuted,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              exercise.name,
              style: EText.body.small.copyWith(color: EColors.textSecondary),
            ),
          ),
          if (exercise.prescriptionLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: ELayout.spaceSm),
              child: Text(
                exercise.prescriptionLabel,
                style: EText.caption.copyWith(
                  color: EColors.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          if (widget.draft == null && warmupSets.canRemove)
            _warmupChip(
              icon: Icons.remove_circle_outline,
              onTap: () => _removeWarmupSet(block.id, exercise),
            ),
          if (widget.draft == null && warmupSets.canAdd)
            _warmupChip(
              icon: Icons.add_circle_outline,
              onTap: () => _addWarmupSet(block.id, exercise),
            ),
        ],
      ),
    );
  }

  Widget _warmupChip({required IconData icon, required VoidCallback onTap}) =>
      IconButton(
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceXs),
        icon: Icon(icon, size: 18, color: EColors.textTertiary),
      );

  Future<void> _addWarmupSet(String blockId, WorkoutExercise exercise) {
    return ref
        .read(templateRepositoryPowerSyncProvider)
        .addWarmupSet(
          templateId: widget.templateId,
          blockId: blockId,
          exercise: exercise,
        );
  }

  Future<void> _removeWarmupSet(String blockId, WorkoutExercise exercise) {
    return ref
        .read(templateRepositoryPowerSyncProvider)
        .removeWarmupSet(
          templateId: widget.templateId,
          blockId: blockId,
          exercise: exercise,
        );
  }
}

class const _BlockTypeBadge({required final WorkoutBlockType type})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceSm,
        vertical: ELayout.spaceXs,
      ),
      decoration: BoxDecoration(
        color: type.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
      ),
      child: Text(
        type.name.capitalize,
        style: EText.label.small.copyWith(
          color: type.color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
