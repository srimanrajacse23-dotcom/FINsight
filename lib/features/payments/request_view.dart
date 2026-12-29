import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../finance/state/wallet.dart';

class RequestView extends ConsumerWidget {
  const RequestView(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(requestStatus(code)).value;
    if (state == 'paid' || state == 'expired') {
      return Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              state == 'paid' ? Icons.check_circle : Icons.timer_off,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            Text(
              state == 'paid' ? 'Payment received' : 'Request expired',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('This request can no longer be used.'),
          ],
        ),
      );
    }
    return SizedBox(
      width: 230,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 208,
            child: QrImageView(
              data: code,
              size: 208,
              backgroundColor: Colors.white,
              semanticsLabel: 'FINsight payment request',
            ),
          ),
          Text(
            state == 'offline'
                ? 'Unable to verify · Retrying…'
                : 'Waiting for payment',
          ),
          ExpansionTile(
            title: const Text('Copy request code'),
            children: [SelectableText(code)],
          ),
        ],
      ),
    );
  }
}
