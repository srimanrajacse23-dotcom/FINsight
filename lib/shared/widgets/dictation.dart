import 'package:flutter/material.dart';

import 'dictation_stub.dart' if (dart.library.js_interop) 'dictation_web.dart';

class Dictation extends StatefulWidget {
  const Dictation(this.input, this.limit, {super.key});
  final TextEditingController input;
  final int limit;
  @override
  State<Dictation> createState() => _DictationState();
}

class _DictationState extends State<Dictation> {
  bool busy = false;
  Future<void> start() async {
    final before = widget.input.text;
    setState(() => busy = true);
    String text = '';
    try {
      text = await listen();
    } catch (_) {
      text = '';
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (widget.input.text != before ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No local transcript. Check permissions and offline language support, or type instead.',
          ),
        ),
      );
      return;
    }
    widget.input.text = ('$before $text')
        .trim()
        .characters
        .take(widget.limit)
        .toString();
  }

  @override
  Widget build(BuildContext context) => canDictate
      ? IconButton(
          tooltip: 'Dictate on device · review before sending',
          onPressed: busy ? null : start,
          icon: Icon(busy ? Icons.graphic_eq : Icons.mic_none),
        )
      : const SizedBox.shrink();
}
