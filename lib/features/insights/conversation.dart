import 'dart:async';

import 'coach_beacon.dart';
import '../../finance/domain/work.dart';
import '../../shared/widgets/fin_motion.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/profile.dart';
import '../../finance/state/work.dart';

typedef _Turn = ({
  String question,
  String text,
  String fact,
  String source,
  String? topic,
  bool generated,
});

// Scoped to the signed-in repository. Never persist chat in storage or logs.
final _memory = Provider.family<List<_Turn>, ProfileType>((ref, profile) {
  ref.watch(workRepositoryProvider);
  return [];
}, dependencies: [workRepositoryProvider]);

class OpenConversation extends StatelessWidget {
  const OpenConversation(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.forum_outlined),
    label: const Text('Open Coach chat'),
    onPressed: () => Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute<void>(builder: (_) => CoachConversation(profile))),
  );
}

class CoachConversation extends ConsumerStatefulWidget {
  const CoachConversation(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<CoachConversation> createState() => _ConversationState();
}

class _ConversationState extends ConsumerState<CoachConversation> {
  final input = TextEditingController();
  final scroll = ScrollController();
  Completer<void>? active;
  bool share = false;
  final away = ValueNotifier(false);
  String prompt = '', draft = '', fact = '';
  String? error;
  late final List<_Turn> turns;
  @override
  void initState() {
    super.initState();
    turns = ref.read(_memory(widget.profile));
    scroll.addListener(() {
      away.value = scroll.position.extentAfter > 140;
    });
    if (turns.isNotEmpty) bottom(force: true);
  }

  @override
  void dispose() {
    active?.complete();
    input.dispose();
    scroll.dispose();
    away.dispose();
    super.dispose();
  }

  void stop() {
    active?.complete();
    setState(() {
      active = null;
      input.text = prompt;
      prompt = draft = fact = '';
    });
  }

  void clear() {
    setState(() {
      turns.clear();
      error = null;
      input.clear();
      share = false;
    });
  }

  void bottom({bool force = false}) {
    if (!force && scroll.hasClients && scroll.position.extentAfter > 100) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.jumpTo(scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> send(String value) async {
    final q = value.trim();
    if (active != null || q.isEmpty) return;
    final cancel = Completer<void>();
    setState(() {
      active = cancel;
      prompt = q;
      draft = fact = '';
      error = null;
      input.clear();
    });
    bottom(force: true);
    try {
      final history = turns.reversed
          .take(6)
          .where((t) => t.generated)
          .toList()
          .reversed;
      final events = ref.read(workRepositoryProvider).api.conversation({
        'profile': widget.profile.name,
        'question': q,
        'consent': share,
        'previous': turns.lastOrNull?.topic,
        if (share)
          'history': [
            for (final t in history) {'question': t.question, 'reply': t.text},
          ],
      }, cancel.future);
      String? topic;
      await for (final event in events) {
        if (!mounted || active != cancel) return;
        switch (event['kind']) {
          case 'start':
            topic = event['topic'] as String?;
            setState(() => fact = event['fact'] as String);
          case 'delta':
            setState(() => draft += event['text'] as String);
          case 'done':
          case 'fallback':
            final generated = event['kind'] == 'done';
            final reply = generated ? draft : event['text'] as String;
            if (reply.trim().isEmpty) throw const FormatException();
            setState(() {
              turns.add((
                question: q,
                text: reply,
                fact: generated ? fact : '',
                source: event['source'] as String,
                topic: generated ? topic : event['topic'] as String?,
                generated: generated,
              ));
              if (turns.length > 20) turns.removeAt(0);
              active = null;
              prompt = draft = fact = '';
            });
            bottom();
            return;
          default:
            throw const FormatException();
        }
        bottom();
      }
      throw const FormatException();
    } catch (_) {
      if (mounted && active == cancel) {
        stop();
        setState(
          () => error =
              'The connection stopped. Your question is ready to retry.',
        );
      }
    }
  }

  Widget bubble(String text, {bool mine = false}) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.fromLTRB(mine ? 36 : 0, 8, mine ? 0 : 18, 6),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: mine ? colors.primary : colors.surface,
          border: mine ? null : Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(21).copyWith(
            topLeft: Radius.circular(mine ? 21 : 5),
            bottomRight: Radius.circular(mine ? 5 : 21),
          ),
        ),
        child: SelectableText(
          text,
          style: TextStyle(
            height: 1.45,
            color: mine ? colors.onPrimary : colors.onSurface,
          ),
        ),
      ),
    );
  }

  Widget evidence(String value) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.fact_check_outlined,
          size: 18,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'FINsight records · $value',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final busy = active != null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final empty = turns.isEmpty && !busy;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final prompts = [
      (Icons.show_chart_rounded, 'What is my forecast?'),
      (Icons.savings_outlined, 'Help me plan a cash buffer'),
      (Icons.swap_vert_rounded, 'Explain my cash flow'),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Coach chat'),
            Text(
              widget.profile.title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Session privacy',
            icon: const Icon(Icons.privacy_tip_outlined),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Session privacy'),
                content: const Text(
                  'FINsight keeps the last 20 exchanges in this profile until sign-out or Clear chat. If you enable Groq, your question and up to six recent Groq exchanges are sent to Groq. Leave out private details. AI can make mistakes. Check figures against your records.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Clear chat',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: busy ? null : clear,
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: LayoutBuilder(
              builder: (context, box) {
                final compact =
                    box.maxHeight < 440 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20;
                return Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          ListView(
                            controller: scroll,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                            children: [
                              if (empty) ...[
                                const SizedBox(height: 10),
                                const Center(child: CoachBeacon(size: 94)),
                                const SizedBox(height: 12),
                                Text(
                                  'What would you like to work on?',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -.6,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Ask about your ${widget.profile.title.toLowerCase()} records. Check important figures before acting.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                for (final (i, (icon, label))
                                    in prompts.indexed)
                                  ActionEntrance(
                                    i,
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Align(
                                        alignment: Alignment.center,
                                        child: ActionChip(
                                          avatar: Icon(
                                            icon,
                                            size: 19,
                                            color: colors.primary,
                                          ),
                                          label: Text(label, maxLines: 3),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                          backgroundColor: colors.surface,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                          ),
                                          onPressed: () => send(label),
                                        ),
                                      ),
                                    ),
                                  ),
                              ] else
                                Text(
                                  'Session history · Up to 20 exchanges',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall,
                                ),
                              for (final t in turns) ...[
                                bubble(t.question, mine: true),
                                if (t.fact.isNotEmpty) evidence(t.fact),
                                bubble(t.text),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 14,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        t.source,
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                              ],
                              if (busy) ...[
                                bubble(prompt, mine: true),
                                if (fact.isNotEmpty) evidence(fact),
                                if (draft.isNotEmpty) bubble(draft),
                                Row(
                                  children: [
                                    const CoachBeacon(size: 36, replying: true),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Coach is replying',
                                        style: theme.textTheme.labelMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (error != null)
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    error!,
                                    style: TextStyle(color: colors.error),
                                  ),
                                ),
                            ],
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: away,
                            builder: (_, show, _) => show && !empty
                                ? Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: FilledButton.tonalIcon(
                                        icon: const Icon(
                                          Icons.arrow_downward_rounded,
                                          size: 18,
                                        ),
                                        label: const Text('Latest reply'),
                                        onPressed: () {
                                          if (reduced) {
                                            bottom(force: true);
                                          } else {
                                            scroll.animateTo(
                                              scroll.position.maxScrollExtent,
                                              duration: const Duration(
                                                milliseconds: 280,
                                              ),
                                              curve: Curves.easeOutCubic,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * (compact ? .52 : .46),
                      ),
                      child: Material(
                        color: colors.surface,
                        elevation: 5,
                        shadowColor: Colors.black26,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(26),
                        ),
                        child: SingleChildScrollView(
                          reverse: true,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SwitchListTile.adaptive(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  title: Text(
                                    'Chat with Groq',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  subtitle: Text(
                                    share
                                        ? 'Groq receives this question and up to six recent Groq exchanges.'
                                        : 'Hybrid Coach is active. Switching on shares your questions and recent Groq history with Groq.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  value: share,
                                  onChanged: busy
                                      ? null
                                      : (v) => setState(() => share = v),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: input,
                                        minLines: 1,
                                        maxLines: compact ? 1 : 3,
                                        maxLength: 200,
                                        readOnly: busy,
                                        textInputAction: TextInputAction.send,
                                        onSubmitted: send,
                                        buildCounter:
                                            (
                                              _, {
                                              required currentLength,
                                              required isFocused,
                                              required maxLength,
                                            }) => currentLength < 160
                                            ? null
                                            : Text(
                                                '$currentLength / $maxLength',
                                              ),
                                        decoration: InputDecoration(
                                          hintText: empty
                                              ? 'Ask FINsight…'
                                              : 'Ask a follow-up…',
                                          filled: true,
                                          fillColor: colors.surfaceContainerLow,
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            borderSide: BorderSide(
                                              color: colors.outlineVariant,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            borderSide: BorderSide(
                                              color: colors.primary,
                                              width: 1.6,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FinPress(
                                      child: IconButton.filled(
                                        style: IconButton.styleFrom(
                                          minimumSize: const Size.square(48),
                                        ),
                                        tooltip: busy
                                            ? 'Stop reply'
                                            : 'Send question',
                                        onPressed: busy
                                            ? stop
                                            : () => send(input.text),
                                        icon: AnimatedSwitcher(
                                          duration: reduced
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 180,
                                                ),
                                          child: Icon(
                                            busy
                                                ? Icons.stop_rounded
                                                : Icons.arrow_upward_rounded,
                                            key: ValueKey(busy),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
