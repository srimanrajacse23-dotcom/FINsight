import '../../app/preferences.dart';
import '../../app/android_tools.dart';
import '../../finance/domain/money.dart';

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
          if (androidTools) const _Watch(),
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
            if (holding.mg > 0 && holding.cost > 0)
              Text(
                'Average cost per gram · ${workMoney(averageGoldCost(holding.cost, holding.mg))}',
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
            if (weight != null)
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  for (final k in [24, 22, 18])
                    Text(
                      '${k}K · ${workMoney(goldValue(price, weight!, karat: k))}',
                    ),
                ],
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
          if (PrefScope.of(context) != null) _PriceTools(quote),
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

class _PriceTools extends ConsumerStatefulWidget {
  const _PriceTools(this.quote);
  final GoldQuote? quote;
  @override
  ConsumerState<_PriceTools> createState() => _PriceToolsState();
}

class _PriceToolsState extends ConsumerState<_PriceTools> {
  bool above = true;
  String input = '';
  bool expanded = false;
  int visible = 12;
  bool market = false;
  @override
  Widget build(BuildContext context) {
    final prefs = PrefScope.of(context)!;
    final amount = parseAmount(input);
    final quote = widget.quote;
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Alerts & price history'),
      subtitle: Text(
        prefs.hit != null
            ? 'Target reached · ${workMoney(prefs.hit!)} / g'
            : prefs.target == null
            ? 'Compare saved prices and set a target'
            : 'Watching ${prefs.above ? "≥" : "≤"} ${workMoney(prefs.target!)} / g',
      ),
      onExpansionChanged: (v) => setState(() => expanded = v),
      children: [
        const Text(
          'Alerts use recent 24K quotes while Personal is open. Delayed quotes do not trigger alerts.',
        ),
        SwitchListTile(
          value: above,
          title: Text(above ? 'At or above' : 'At or below'),
          onChanged: (v) => setState(() => above = v),
        ),
        TextField(
          decoration: const InputDecoration(labelText: 'Target ₹ per gram'),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (v) => setState(() => input = v),
        ),
        Wrap(
          children: [
            FilledButton(
              onPressed: amount == null
                  ? null
                  : () {
                      prefs.setTarget(amount.minor, above);
                      prefs.observe(quote);
                    },
              child: const Text('Set price alert'),
            ),
            if (prefs.target != null)
              TextButton(
                onPressed: () => prefs.setTarget(null, true),
                child: const Text('Clear alert'),
              ),
          ],
        ),
        if (expanded)
          ref
              .watch(priceHistoryProvider)
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(priceHistoryProvider),
                  child: const Text('Reload history'),
                ),
                data: (list) => Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Daily market observations'),
                      value: market,
                      onChanged: (v) => setState(() {
                        market = v;
                        visible = 12;
                      }),
                    ),
                    Text(
                      market
                          ? 'Latest recent quote observed per UTC day · up to 365 days. Missing days have no quote.'
                          : 'Recorded transactions and valuations · not market history',
                    ),
                    if (!list.any(
                      (r) => r.kind.startsWith('Gold API') == market,
                    ))
                      const Text('No recorded gold prices yet.'),
                    for (final row
                        in list
                            .where(
                              (r) => r.kind.startsWith('Gold API') == market,
                            )
                            .take(visible))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${row.time.toString().split(" ").first} · ${row.kind}',
                        ),
                        subtitle: Text('${workMoney(row.price)} / g'),
                        trailing: quote == null || quote.stale
                            ? null
                            : Text(
                                '${quote.price > row.price ? "+" : ""}${workMoney(quote.price - row.price)}',
                              ),
                      ),
                    if (list
                            .where(
                              (r) => r.kind.startsWith('Gold API') == market,
                            )
                            .length >
                        visible)
                      TextButton(
                        onPressed: () => setState(() {
                          visible += 30;
                        }),
                        child: const Text('Show older prices'),
                      ),
                    if (quote != null && !quote.stale)
                      const Text(
                        'Change per gram from each recorded price to the latest quote.',
                      ),
                  ],
                ),
              ),
      ],
    );
  }
}

class _Watch extends StatefulWidget {
  const _Watch();
  @override
  State<_Watch> createState() => _WatchState();
}

class _WatchState extends State<_Watch> {
  bool above = true, busy = false;
  int? target;
  late Future<int?> current = goldTarget();
  Future<void> setTarget(int value) async {
    setState(() => busy = true);
    final ok =
        (value == 0 || await deviceAction('enable')) &&
        await deviceAction('goldWatch', {'target': value, 'above': above});
    if (!mounted) return;
    setState(() {
      busy = false;
      current = goldTarget();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? (value == 0 ? 'Alert cleared' : 'Price alert scheduled') : 'Check notification permission. Alerts require Android 8 or later.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    onExpansionChanged: (open) {
      if (open) setState(() => current = goldTarget());
    },
    title: const Text('Gold price alert'),
    subtitle: FutureBuilder<int?>(
      future: current,
      builder: (c, s) {
        final v = s.data ?? 0;
        return Text(
          v == 0
              ? 'One-time alert on this phone'
              : '${v > 0 ? "At or above" : "At or below"} ${workMoney(v.abs())} / g',
        );
      },
    ),
    children: [
      const Text(
        'Device-wide, even after sign-out. Android checks Gold API directly about every 30 minutes for fresh 24K quotes. Checks can be delayed or miss brief changes. Ends after notification, cancellation or reboot.',
      ),
      SwitchListTile(
        title: Text(above ? 'At or above' : 'At or below'),
        value: above,
        onChanged: (v) => setState(() => above = v),
      ),
      TextField(
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Target INR per gram'),
        onChanged: (v) => setState(() => target = parseAmount(v)?.minor),
      ),
      Wrap(
        children: [
          FilledButton.tonal(
            onPressed: busy || target == null ? null : () => setTarget(target!),
            child: const Text('Set or replace alert'),
          ),
          TextButton(
            onPressed: busy ? null : () => setTarget(0),
            child: const Text('Clear alert'),
          ),
        ],
      ),
    ],
  );
}
