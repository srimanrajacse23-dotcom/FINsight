import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/private_cache.dart';
import '../../auth/session.dart';
import '../../finance/domain/profile.dart';

class CoachNotebook extends ConsumerStatefulWidget {
  const CoachNotebook(this.profile, this.question, this.answer, {super.key});
  final ProfileType profile;
  final String? question, answer;
  @override
  ConsumerState<CoachNotebook> createState() => _NotebookState();
}

class _NotebookState extends ConsumerState<CoachNotebook> {
  late final store = PrivateCache(
    ref.read(apiProvider).user!['id'],
    'coach.${widget.profile.name}',
  );
  List<Map<String, dynamic>> rows = [];
  bool busy = true;
  bool automatic = false;
  @override
  void didUpdateWidget(covariant CoachNotebook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.question != widget.question ||
        oldWidget.answer != widget.answer) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) remember();
      });
    }
  }

  void remember() {
    final q = widget.question, a = widget.answer;
    if (!automatic ||
        busy ||
        q == null ||
        a == null ||
        rows.any((r) => r['question'] == q && r['answer'] == a)) {
      return;
    }
    save([
      {
        'question': q,
        'answer': a,
        'day': DateTime.now().toString().substring(0, 16),
      },
      ...rows.take(19),
    ]);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await store.read();
      if (mounted) {
        automatic = data?['automatic'] == true;
        setState(
          () => rows = (data?['rows'] as List? ?? [])
              .cast<Map<String, dynamic>>(),
        );
      }
    } on Exception {
      if (mounted) notice();
    } finally {
      if (mounted) {
        setState(() => busy = false);
        remember();
      }
    }
  }

  void notice() => ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Could not access saved replies.')),
  );
  Future<void> save(List<Map<String, dynamic>> next, {bool? auto}) async {
    if (busy) return;
    setState(() => busy = true);
    final enabled = auto ?? automatic;
    final ok = await store.save(
      next.isEmpty && !enabled ? null : {'rows': next, 'automatic': enabled},
    );
    if (!mounted) return;
    if (!ok) notice();
    setState(() {
      if (ok) {
        rows = next;
        automatic = enabled;
      }
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.question, a = widget.answer;
    final stored = rows.any((r) => r['question'] == q && r['answer'] == a);
    return ExpansionTile(
      title: Text('Saved replies · ${rows.length}'),
      subtitle: const Text(
        'Last 20 saves on this device. Ratings stay private.',
      ),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Keep future replies on this phone'),
          subtitle: const Text(
            'Includes questions. Turn off to stop saving. Remove saved replies below.',
          ),
          value: automatic,
          onChanged: busy ? null : (v) => save(rows, auto: v),
        ),
        if (rows.isNotEmpty)
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    final clear = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Clear saved replies?'),
                        content: const Text(
                          'Deletes the history and ratings for this profile on this phone and stops automatic saving.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (mounted && clear == true) await save([], auto: false);
                  },
            child: const Text('Clear saved history'),
          ),
        if (q != null && a != null)
          TextButton.icon(
            icon: const Icon(Icons.bookmark_border),
            label: Text(stored ? 'Reply saved' : 'Save latest answer'),
            onPressed: busy || stored
                ? null
                : () => save([
                    {
                      'question': q,
                      'answer': a,
                      'day': DateTime.now().toString().substring(0, 16),
                    },
                    ...rows.take(19),
                  ]),
          ),
        for (final r in rows)
          ListTile(
            title: Text(r['question']),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r['day']),
                Text(r['answer']),
                Wrap(
                  children: [
                    for (final good in [true, false])
                      IconButton(
                        tooltip: good ? 'Helpful' : 'Needs improvement',
                        isSelected: r['liked'] == good,
                        icon: Icon(
                          good
                              ? Icons.thumb_up_outlined
                              : Icons.thumb_down_outlined,
                        ),
                        onPressed: busy
                            ? null
                            : () => save([
                                for (final item in rows)
                                  if (item == r)
                                    {...item, 'liked': good}
                                  else
                                    item,
                              ]),
                      ),
                    IconButton(
                      tooltip: 'Remove saved answer',
                      onPressed: busy ? null : () => save([...rows]..remove(r)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}
