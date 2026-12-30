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
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await store.read();
      if (mounted) {
        setState(
          () => rows = (data?['rows'] as List? ?? [])
              .cast<Map<String, dynamic>>(),
        );
      }
    } on Exception {
      if (mounted) notice();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void notice() => ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Could not access saved replies.')),
  );
  Future<void> save(List<Map<String, dynamic>> next) async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await store.save(next.isEmpty ? null : {'rows': next});
    if (!mounted) return;
    if (!ok) notice();
    setState(() {
      if (ok) rows = next;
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
