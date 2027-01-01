import 'fin_motion.dart';

import 'package:flutter/material.dart';

/// Three primary tools share a row when the labels fit. Larger text
/// and narrow windows get full-width actions instead.
class WorkspaceTools extends StatelessWidget {
  const WorkspaceTools(this.tools, {super.key});
  final List<(String, IconData, VoidCallback)> tools;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final colors = Theme.of(context).colorScheme;
      final style = Theme.of(context).textTheme.labelMedium!
          .copyWith(color: colors.onSecondaryContainer);
      final width = (box.maxWidth - 8 * (tools.length - 1)) / tools.length;
      final stacked =
          tools.length == 1 ||
          tools.any((entry) {
            final painter = TextPainter(
              text: TextSpan(text: entry.$1, style: style),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            final overflow = painter.width + 12 > width;
            painter.dispose();
            return overflow;
          });
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (i, (title, icon, open)) in tools.indexed)
            ActionEntrance(
              i,
              child: FinPress(
                child: SizedBox(
                  width: stacked ? box.maxWidth : width,
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      backgroundColor: colors.surfaceContainerLow,
                      side: BorderSide(color: colors.outlineVariant),
                      foregroundColor: colors.onSecondaryContainer,
                    ),
                    onPressed: open,
                    child: Flex(
                      direction: stacked ? Axis.horizontal : Axis.vertical,
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 6,
                      children: [
                        if (stacked)
                          Icon(icon, size: 23)
                        else
                          ActionEmblem(icon, i),
                        if (stacked)
                          Flexible(child: Text(title))
                        else
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: style,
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
  );
}

class WorkspaceStatus extends StatelessWidget {
  const WorkspaceStatus(this.label, {this.retry, super.key});
  final String label;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: colors.secondaryContainer,
                foregroundColor: colors.onSecondaryContainer,
                child: Icon(
                  retry == null
                      ? Icons.account_balance_wallet_outlined
                      : Icons.cloud_off_rounded,
                ),
              ),
              Text(
                retry == null ? 'Loading $label…' : 'Couldn’t load $label',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (retry == null)
                SizedBox(
                  width: 156,
                  child: LinearProgressIndicator(
                    value: MediaQuery.disableAnimationsOf(context) ? 1 : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: retry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
