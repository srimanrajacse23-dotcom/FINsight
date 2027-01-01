import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'session.dart';
import 'presentation.dart';

class Guide extends ConsumerWidget {
  const Guide(this.demo, {super.key});
  final bool demo;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ExpansionTile(
    leading: const Icon(Icons.explore_outlined),
    title: Text(demo ? 'Demo guide & health check' : 'Explore FINsight'),
    children: [
      if (demo)
        FilledButton.icon(
          icon: const Icon(Icons.slideshow),
          label: const Text('Present all four profiles'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const DemoPresentation()),
          ),
        ),
      if (demo)
        ref
            .watch(demoCheckProvider)
            .when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => TextButton(
                onPressed: () => ref.invalidate(demoCheckProvider),
                child: const Text('Retry simulation check'),
              ),
              data: (d) => Column(
                children: [
                  Text('Personal history · ${d.period}'),
                  Text(
                    [
                          'personal',
                          'business',
                          'freelancer',
                          'merchant',
                        ].every((p) => (d.counts[p] ?? 0) > 0)
                        ? 'Activity present in all four demo profiles'
                        : 'Some profiles have no activity',
                  ),
                  for (final e in d.counts.entries)
                    Text('${e.key} · ${e.value} records'),
                  if (d.code != null) ...[
                    QrImageView(
                      data: d.code!,
                      size: 160,
                      backgroundColor: Colors.white,
                      semanticsLabel: 'Demonstration recipient',
                    ),
                    SelectableText(d.code!),
                    const Text(
                      'In the same simulation, open Pay anyone. Paste this handle or scan it from a second screen. Verify Kiran, enter a sample amount and review. No external payment occurs.',
                    ),
                  ],
                ],
              ),
            ),
      for (final item in [
        (
          '1  •  Start at Home',
          'Switch profiles with the arrows. Open Financial review from the graph icon or Alt+R. Star a tool and drag a card to personalise the review.',
        ),
        (
          '2  •  Investigate a change',
          'Choose Dates, tap an activity tile, then use Ctrl+K to find matching entries. Try “show transactions last month”.',
        ),
        (
          '3  •  Explain and share',
          'Use Coach to review the evidence. Preview the cash statement in Financial review before saving a PDF. Cross-profile comparison requires your confirmation in Reports.',
        ),
        (
          'Privacy & permissions',
          'Scanning uses the camera on request. Use manual entry if unavailable. On supported Android devices and browsers, optional dictation requires microphone access and an installed local language pack. Manage permissions on your device. The review mask covers this review only.',
        ),
        (
          'About FINsight · 1.6.0+8',
          'Flutter and Riverpod connect to FastAPI and PostgreSQL. Amounts use integer paise and Indian calendar dates. Personal refunds reduce spending. Transfers are excluded. Merchant outflows include refunds and operating costs. Cash flow differs from accounting profit.',
        ),
        (
          'Methods & limitations',
          'Coach calculates figures from records. Hybrid Coach uses FLAN-T5 on the FINsight server for guided next steps and falls back to built-in explanations. Local servers can use Ollama. Short histories weaken forecasts. Demo records are fictional. Estimates are for exploration only.',
        ),
      ])
        ListTile(title: Text(item.$1), subtitle: Text(item.$2)),
    ],
  );
}
