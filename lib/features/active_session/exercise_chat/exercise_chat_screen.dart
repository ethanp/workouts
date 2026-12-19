import 'dart:async';

import 'package:ethan_ui/ethan_ui.dart';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:workouts/features/active_session/exercise_chat/exercise_chat_prompt.dart';
import 'package:workouts/models/chat_message.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';

const _log = ELogger('ExerciseChat');

class const ExerciseChatScreen({required final WorkoutExercise exercise})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<ExerciseChatScreen> createState() => _ExerciseChatScreenState();
}

class _ExerciseChatScreenState() extends ConsumerState<ExerciseChatScreen> {
  final List<ChatMessage> _messages = [];
  String? _streamingDraft;
  String? _streamError;
  bool _updatingCue = false;

  final TextEditingController _composer = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final http.Client _httpClient = http.Client();
  StreamSubscription<String>? _streamSubscription;

  @override
  void dispose() {
    _streamSubscription?.cancel();
    _httpClient.close();
    _composer.dispose();
    _composerFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _isStreaming => _streamingDraft != null;
  bool get _isBusy => _isStreaming || _updatingCue;

  @override
  Widget build(BuildContext context) {
    final List<String>? cues = ref
        .watch(exerciseCuesProvider(widget.exercise.id))
        .value;
    final WorkoutExercise exercise = cues == null
        ? widget.exercise
        : widget.exercise.copyWith(cues: cues);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(title: 'Ask about: ${widget.exercise.name}'),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _conversation()),
            _composerRow(exercise),
          ],
        ),
      ),
    );
  }

  Widget _conversation() {
    if (_messages.isEmpty && !_isStreaming && _streamError == null) {
      return _emptyState();
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(ELayout.spaceMd),
      itemCount: _conversationItemCount,
      itemBuilder: (context, index) => _conversationItem(index),
    );
  }

  int get _conversationItemCount {
    var count = _messages.length;
    if (_isStreaming) count += 1;
    if (_streamError != null) count += 1;
    return count;
  }

  Widget _conversationItem(int index) {
    if (index < _messages.length) return _bubble(_messages[index]);
    if (_isStreaming) return _streamingBubble();
    return _errorBubble();
  }

  Widget _emptyState() => Padding(
    padding: const EdgeInsets.all(ELayout.spaceLg),
    child: Center(
      child: Text(
        "Ask about form, benefits, modifications, or any aches you're feeling.",
        textAlign: TextAlign.center,
        style: EText.body.medium.copyWith(color: EColors.textTertiary),
      ),
    ),
  );

  Widget _bubble(ChatMessage message) {
    final isUser = message.role == ChatRole.user;
    return Padding(
      padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Flexible(child: _bubbleContainer(message.content, isUser: isUser)),
        ],
      ),
    );
  }

  Widget _streamingBubble() => Padding(
    padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Flexible(
          child: _bubbleContainer(
            _streamingDraft!.isEmpty ? '…' : _streamingDraft!,
            isUser: false,
          ),
        ),
      ],
    ),
  );

  Widget _errorBubble() => Padding(
    padding: const EdgeInsets.only(bottom: ELayout.spaceSm),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: ELayout.spaceMd,
              vertical: ELayout.spaceSm,
            ),
            decoration: BoxDecoration(
              color: EColors.danger.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ELayout.radiusMd),
              border: Border.all(color: EColors.danger.withValues(alpha: 0.4)),
            ),
            child: Text(
              _streamError!,
              style: EText.body.medium.copyWith(color: EColors.danger),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bubbleContainer(String text, {required bool isUser}) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: ELayout.spaceMd,
      vertical: ELayout.spaceSm,
    ),
    decoration: BoxDecoration(
      color: isUser ? EColors.accent : EColors.backgroundLift,
      borderRadius: BorderRadius.circular(ELayout.radiusMd),
      border: isUser ? null : Border.all(color: EColors.border),
    ),
    child: Text(
      text,
      style: EText.body.medium.copyWith(
        color: isUser ? Colors.white : EColors.textPrimary,
      ),
    ),
  );

  Widget _composerRow(WorkoutExercise exercise) => Container(
    padding: const EdgeInsets.all(ELayout.spaceMd),
    decoration: BoxDecoration(
      color: EColors.backgroundLift,
      border: Border(top: BorderSide(color: EColors.border)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: _composer,
            focusNode: _composerFocus,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(exercise),
            style: EText.body.medium.copyWith(color: EColors.textPrimary),
            decoration: EInput.filledMd(hintText: 'Ask anything…'),
          ),
        ),
        ELayout.hSpace.sm,
        IconButton(
          onPressed: _isBusy ? null : () => _send(exercise),
          icon: Icon(
            Icons.arrow_circle_up,
            size: 32,
            color: _isBusy ? EColors.textMuted : EColors.accent,
          ),
        ),
      ],
    ),
  );

  void _send(WorkoutExercise exercise) {
    final text = _composer.text.trim();
    if (text.isEmpty || _isBusy) return;

    final llmService = ref.read(llmServiceProvider);
    final cueStore = ref.read(libraryExerciseStoreProvider);

    setState(() {
      _messages.add(ChatMessage(role: ChatRole.user, content: text));
      _composer.clear();
      _streamingDraft = '';
      _streamError = null;
    });
    _scrollToBottom();

    final draftBuffer = StringBuffer();

    _streamSubscription = llmService
        .streamChat(
          systemPrompt: const ExerciseChatPromptBuilder().buildSystemPrompt(
            exercise,
          ),
          history: List.unmodifiable(_messages),
          httpClient: _httpClient,
        )
        .listen(
          (token) {
            if (!mounted) return;
            draftBuffer.write(token);
            setState(() => _streamingDraft = draftBuffer.toString());
            _scrollToBottom();
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _streamingDraft = null;
              _streamError = 'Could not reach the assistant: $error';
            });
            _scrollToBottom();
          },
          onDone: () => unawaited(
            _completeReply(
              draftBuffer.toString().trim(),
              exercise: exercise,
              llmService: llmService,
              cueStore: cueStore,
            ),
          ),
          cancelOnError: true,
        );
  }

  Future<void> _completeReply(
    String answer, {
    required WorkoutExercise exercise,
    required LlmService llmService,
    required LibraryExerciseStore? cueStore,
  }) async {
    if (!mounted) return;
    setState(() {
      _streamingDraft = null;
      if (answer.isNotEmpty) {
        _messages.add(ChatMessage(role: ChatRole.assistant, content: answer));
        _updatingCue = cueStore != null;
      }
    });
    _scrollToBottom();
    if (!_updatingCue || cueStore == null) return;

    try {
      final edit = await llmService.suggestFormCue(
        exercise: exercise,
        conversation: List.unmodifiable(_messages),
      );
      if (edit == null) return;
      final bool saved = await cueStore.applyCueEdit(exercise.id, edit);
      if (!saved || !mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Form cue updated')));
    } catch (error, stackTrace) {
      _log.error('Could not update the exercise cue', error, stackTrace);
      if (!mounted) return;
      setState(() => _streamError = 'Couldn’t update the form cues.');
      _scrollToBottom();
    } finally {
      if (mounted) setState(() => _updatingCue = false);
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: EMotion.fast,
        curve: EMotion.curve,
      );
    });
  }
}
