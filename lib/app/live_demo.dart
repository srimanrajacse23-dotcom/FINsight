import '../shared/widgets/fin_feedback.dart';
import 'router.dart';
import 'android_tools.dart';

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
  const LiveDemo({super.key, this.simulation = false, required this.child});
  final bool simulation;
  final Widget child;
  @override
  ConsumerState<LiveDemo> createState() => _LiveDemoState();
}

class _LiveDemoState extends ConsumerState<LiveDemo> {
  int? count;
  String? lastLogin;
  bool loginAlert = false;
  String? revision;
  String? version;
  String? newer, hash, attempted;
  int nextBuild = 0;
  bool downloading = false, saved = false;
  Future<void> fetchUpdate(bool automatic) async {
    if (downloading || newer == null || hash == null) return;
    final digest = hash!;
    setState(() => downloading = true);
    final result = await downloadUpdate(
      newer!,
      nextBuild,
      digest,
      automatic: automatic,
    );
    if (!mounted) return;
    setState(() {
      downloading = false;
      if (hash == digest) saved = result == 'saved';
    });
    if (!automatic && !saved) {
      final context = ref
          .read(goRouterProvider)
          .routerDelegate
          .navigatorKey
          .currentContext;
      if (context != null && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Could not verify or save the update. Request the signed APK from your organiser.',
            ),
          ),
        );
      }
    }
  }

  static const installed = int.fromEnvironment('ANDROID_BUILD');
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
      if (lastLogin != null &&
          pulse.lastLogin != null &&
          pulse.lastLogin!.compareTo(lastLogin!) > 0) {
        loginAlert = true;
      }
      lastLogin = pulse.lastLogin;
      final previous = count;
      count = pulse.count;
      version ??= pulse.build;
      final changed = previous != null && previous != count;
      final edited = revision != null && revision != pulse.revision;
      revision = pulse.revision;
      if (edited || changed || status.startsWith('Offline')) refresh();
      setState(() {
        newer = installed > 0 && pulse.androidBuild > installed
            ? pulse.androidVersion
            : null;
        if (hash != pulse.apkSha256) {
          saved = false;
        }
        hash = pulse.apkSha256;
        nextBuild = pulse.androidBuild;
        update = kIsWeb && pulse.build.isNotEmpty && pulse.build != version;
        if (changed && pulse.count > previous) {
          status =
              'Received ${pulse.count - previous} · Latest in ${pulse.profile}';
        } else {
          status = 'Connected';
        }
      });
      if (androidTools &&
          newer != null &&
          hash != null &&
          attempted != hash &&
          !downloading) {
        attempted = hash;
        fetchUpdate(true);
      }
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
                final alert = loginAlert;
                if (alert) {
                  setState(() {
                    loginAlert = false;
                  });
                }
                showDialog<void>(
                  context: nav.context,
                  animationStyle: finModalMotion(nav.context),
                  builder: (ctx) => AlertDialog(
                    scrollable: true,
                    title: Text(
                      widget.simulation ? 'Simulation group' : 'Shared demo',
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (alert)
                          const Text(
                            'Another sign-in occurred. If you do not recognise it, open Account settings to review active sessions and change your password.',
                          ),
                        if (newer != null)
                          Text(
                            saved
                                ? 'FINsight $newer is saved. Open the APK in Downloads to install it.'
                                : hash == null
                                ? 'FINsight $newer is available. Get the signed APK from your demo organiser and install it over your current version.'
                                : 'FINsight $newer is available. Download the signed APK from GitHub. Data charges may apply.',
                          ),
                        if (update)
                          const Text(
                            'Save any edits before reloading the new version.',
                          ),
                        if (widget.simulation)
                          const Text(
                            'Invite other phones from Account settings. Only fictional money moves. Leave or clear the group there to restore your original account.',
                          )
                        else ...[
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
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'),
                      ),
                      if (newer != null && androidTools && hash != null)
                        FilledButton(
                          onPressed: downloading
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  fetchUpdate(false);
                                },
                          child: Text(
                            saved ? 'Download again' : 'Download APK',
                          ),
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
                    loginAlert
                        ? 'New sign-in · Tap to review'
                        : newer != null
                        ? (saved
                              ? 'Update saved · Open Downloads'
                              : downloading
                              ? 'Verifying update…'
                              : 'Update available · $newer')
                        : update
                        ? 'Demo · Update available · Tap to reload'
                        : widget.simulation
                        ? 'Simulation · $status'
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
