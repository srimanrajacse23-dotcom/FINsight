import 'package:flutter/material.dart';

class GroqConsent extends StatelessWidget {
  const GroqConsent({
    super.key,
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: const Text('Groq · GPT-OSS 120B'),
    subtitle: const Text(
      'For this chat, share only your profile type, topic and request type with Groq for an extra explanation. FINsight answers on its own if unavailable.',
    ),
    value: enabled,
    onChanged: onChanged,
  );
}
