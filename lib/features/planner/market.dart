import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../finance/domain/tools.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/planner.dart';
import '../../shared/widgets/finsight_section_card.dart';

class GoldMarket extends ConsumerStatefulWidget {
  const GoldMarket(this.holding, this.usePrice, {super.key});
  final Holding holding;
  final ValueChanged<int> usePrice;
  @override
  ConsumerState<GoldMarket> createState() => _MarketState();
}

class _MarketState extends ConsumerState<GoldMarket> {
  int purity = 24;
  int? weight = 1000;
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(marketProvider);
    final quote = data.value;
    final holding = widget.holding;
    final price = quote?.price;
    final stamp = quote?.asOf.toLocal().toString().split('.').first;
    return FinsightSectionCard(
      title: 'Gold market · INR',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (data.isLoading)
            const LinearProgressIndicator()
          else if (quote == null || price == null)
            const Text(
              'Market feed unavailable. Your saved valuation is unchanged.',
            )
          else ...[
            Text(
              '${workMoney(price)} / g · 24K',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${quote.stale ? "Delayed quote · do not rely on this price" : "Latest spot quote"}\n$stamp local time · Gold API',
            ),
            Text(
              '24K holding estimate · ${workMoney(goldValue(price, holding.mg))}\nChange from cost · ${workMoney(goldValue(price, holding.mg) - holding.cost)}',
            ),
            const Divider(),
            const Text('Estimate metal value'),
            SegmentedButton<int>(
              segments: [
                for (final k in [24, 22, 18])
                  ButtonSegment(value: k, label: Text("${k}K")),
              ],
              selected: {purity},
              onSelectionChanged: (s) => setState(() => purity = s.first),
            ),
            TextFormField(
              initialValue: '1',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Weight in grams',
                errorText: weight == null
                    ? 'Use 0.001–1000 g, up to 3 decimals'
                    : null,
              ),
              onChanged: (v) => setState(() {
                try {
                  weight = milligrams(v);
                } on ArgumentError {
                  weight = null;
                }
              }),
            ),
            if (weight != null)
              Text(
                'Estimate · ${workMoney(goldValue(price, weight!, karat: purity))}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            const Text(
              'Indicative spot value excludes premiums, duties and making charges. Saved holdings use your recorded price.',
            ),
            if (!quote.stale)
              FilledButton.tonal(
                onPressed: () => widget.usePrice(price),
                child: const Text('Review 24K price for portfolio'),
              ),
          ],
          TextButton.icon(
            onPressed: () => ref.invalidate(marketProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh · 1 min feed cache'),
          ),
        ],
      ),
    );
  }
}
