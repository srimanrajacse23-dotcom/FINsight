import 'dart:async';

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
  String prompt = '', draft = '', fact = '';
  String? error;
  late final List<_Turn> turns;
  @override
  void initState() {
    super.initState();
    turns = ref.read(_memory(widget.profile));
  }

  @override
  void dispose() {
    active?.complete();
    input.dispose();
    scroll.dispose();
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
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: mine ? colors.primary : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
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

  @override
  Widget build(BuildContext context) {
    final busy = active != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Coach chat'),
        actions: [
          IconButton(
            tooltip: 'Clear chat',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: busy ? null : clear,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                children: [
                  Text(
                    '${widget.profile.name.toUpperCase()} · Session history',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const Text(
                    'Last 20 exchanges kept until sign-out or Clear chat. AI can make mistakes. Check the figures in your records.',
                  ),
                  if (turns.isEmpty && !busy) ...[
                    const SizedBox(height: 24),
                    Text(
                      'What would you like to work on?',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final suggestion in [
                          'What is my forecast?',
                          'Help me plan a cash buffer',
                          'Explain my cash flow',
                        ])
                          ActionChip(
                            label: Text(suggestion),
                            onPressed: () => send(suggestion),
                          ),
                      ],
                    ),
                  ],
                  for (final t in turns) ...[
                    bubble(t.question, mine: true),
                    if (t.fact.isNotEmpty) Text('FINsight records · ${t.fact}'),
                    bubble(t.text),
                    Text(
                      t.source,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (busy) ...[
                    bubble(prompt, mine: true),
                    if (fact.isNotEmpty) Text('FINsight records · $fact'),
                    if (draft.isNotEmpty) bubble(draft),
                    const LinearProgressIndicator(
                      semanticsLabel: 'Coach is replying',
                    ),
                  ],
                  if (error != null) Text(error!),
                ],
              ),
            ),
            SwitchListTile.adaptive(
              title: const Text('Chat with Groq'),
              subtitle: Text(
                share
                    ? 'Groq receives your wording and up to six recent cloud exchanges.'
                    : 'Off uses Hybrid Coach. Enabling sends your wording and recent Groq chat to Groq. Omit private details.',
              ),
              value: share,
              onChanged: busy ? null : (v) => setState(() => share = v),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: 200,
                      readOnly: busy,
                      textInputAction: TextInputAction.send,
                      onSubmitted: send,
                      decoration: const InputDecoration(
                        hintText: 'Ask a follow-up…',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: busy ? 'Stop reply' : 'Send question',
                    onPressed: busy ? stop : () => send(input.text),
                    icon: Icon(
                      busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
