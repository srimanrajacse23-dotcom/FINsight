import '../shared/widgets/fin_feedback.dart';
import 'router.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../finance/state/business.dart';
import '../finance/state/centre.dart';
import '../finance/state/finance.dart';
import '../finance/state/funds.dart';
import '../finance/state/intelligence.dart';
import '../finance/state/operations.dart';
import '../finance/state/planner.dart';
import '../finance/state/studio.dart';
import '../finance/state/wallet.dart';
import '../finance/state/work.dart';
import 'reload_stub.dart' if (dart.library.js_interop) 'reload_web.dart';

class LiveDemo extends ConsumerStatefulWidget {
  const LiveDemo({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<LiveDemo> createState() => _LiveDemoState();
}

class _LiveDemoState extends ConsumerState<LiveDemo> {
  int? count;
  String? version;
  bool update = false;
  String status = 'Connecting…';
  void refresh() {
    ref.invalidate(snapshotProvider);
    ref.invalidate(workProvider);
    ref.invalidate(workPageProvider);
    ref.invalidate(centreProvider);
    ref.invalidate(reviewProvider);
    ref.invalidate(searchProvider);
    ref.invalidate(businessBooksProvider);
    ref.invalidate(officeProvider);
    ref.invalidate(fundsProvider);
    ref.invalidate(studioProvider);
    ref.invalidate(bookProvider);
    ref.invalidate(reportProvider);
    ref.invalidate(walletHomeProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pulseProvider, (_, value) {
      final pulse = value.value;
      if (pulse == null) {
        setState(() => status = 'Offline · Retrying…');
        return;
      }
      final previous = count;
      count = pulse.count;
      version ??= pulse.build;
      final changed = previous != null && previous != count;
      if (changed || status.startsWith('Offline')) refresh();
      setState(() {
        update = kIsWeb && pulse.build.isNotEmpty && pulse.build != version;
        if (changed) {
          status = 'Payment received · ${pulse.profile}';
        } else if (!status.startsWith('Payment')) {
          status = 'Connected';
        }
      });
    });
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.primary,
          child: SafeArea(
            bottom: false,
            child: InkWell(
              onTap: () {
                final nav = ref
                    .read(goRouterProvider)
                    .routerDelegate
                    .navigatorKey
                    .currentState
                    ?.overlay;
                if (nav == null) return;
                final joinUrl = kIsWeb
                    ? Uri.base.origin
                    : const String.fromEnvironment('API_URL');
                showDialog<void>(
                  context: nav.context,
                  animationStyle: finModalMotion(nav.context),
                  builder: (ctx) => AlertDialog(
                    scrollable: true,
                    title: const Text('Shared demo'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (update)
                          const Text(
                            'Save any edits before reloading the new version.',
                          ),
                        const Text(
                          'Scan to open FINsight in a browser. Sign in separately. Only fictional money moves.',
                        ),
                        SizedBox.square(
                          dimension: 185,
                          child: QrImageView(
                            data: joinUrl,
                            size: 185,
                            backgroundColor: Colors.white,
                          ),
                        ),
                        SelectableText(joinUrl),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                      if (update)
                        FilledButton(
                          onPressed: reloadDemo,
                          child: const Text('Reload now'),
                        ),
                    ],
                  ),
                );
              },
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    update
                        ? 'Demo · Update available · Tap to reload'
                        : 'Demo · $status  ▦',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
