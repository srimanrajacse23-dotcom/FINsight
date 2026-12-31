import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/preferences.dart';
import '../../auth/api_client.dart';
import '../../finance/data/household_repository.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/centre.dart';
import '../../finance/state/work.dart';
import '../business/print_stub.dart'
    if (dart.library.js_interop) '../business/print_web.dart';

String local(BuildContext c, String en, String ms) =>
    PrefScope.of(c)?.bahasa == true ? ms : en;
String heading(BuildContext c, ProfileType p) => switch (p) {
  ProfileType.personal => local(
    c,
    'Portfolio & markets',
    'Portfolio dan pasaran',
  ),
  ProfileType.business => local(
    c,
    'Financial year & GST',
    'Tahun kewangan dan GST',
  ),
  ProfileType.freelancer => local(
    c,
    'Contract signatures',
    'Tandatangan kontrak',
  ),
  _ => local(c, 'Document warranty', 'Waranti dokumen'),
};

class ReviewLink extends StatelessWidget {
  const ReviewLink(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.fact_check_outlined),
    title: Text(heading(context, profile)),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReviewTools(profile)),
    ),
  );
}

class ReviewTools extends ConsumerStatefulWidget {
  const ReviewTools(this.profile, {super.key, this.document});
  final ProfileType profile;
  final String? document;
  @override
  ConsumerState<ReviewTools> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<ReviewTools> {
  late final repo = HouseholdRepository(ref.read(workRepositoryProvider).api);
  final today = DateTime.now().toUtc().add(
    const Duration(hours: 5, minutes: 30),
  );
  late final current = today.year - (today.month < 4 ? 1 : 0);
  late int year = current;
  Json? data, fields;
  bool busy = false;
  String? error, expiry;
  final source = TextEditingController();
  String get key => '${widget.profile.name}/${widget.document}';
  String get path => widget.document != null
      ? 'warranty/$key'
      : switch (widget.profile) {
          ProfileType.business => 'year/$year',
          ProfileType.freelancer => 'contracts',
          _ => 'portfolio',
        };
  String t(String en, String ms) => local(context, en, ms);
  String money(dynamic n) => workMoney(n as int);
  String pct(dynamic n) => '${(n / 100).toStringAsFixed(2)}%';
  @override
  void initState() {
    super.initState();
    run();
  }

  @override
  void dispose() {
    source.dispose();
    super.dispose();
  }

  Future<void> run([Json? body, bool extract = false]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (extract) {
        final result = await repo.request('review-tools/extract/$key', body);
        fields = result;
        expiry = result['expiry'] ?? expiry;
      } else {
        if (body != null) {
          await repo.request('review-tools/$path', body);
          if (!mounted) return;
          ref.invalidate(centreProvider(widget.profile));
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(t('Saved', 'Disimpan'))));
        }
        data = await repo.request('review-tools/$path');
        expiry = data!['expiry'];
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Future<void> confirm(
    String title,
    Json values, {
    bool offer = false,
    bool note = false,
  }) async {
    String name = '', member = '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!note)
              Text(
                t(
                  'This records your decision on the displayed terms with the other account. No certified identity check.',
                  'Keputusan anda direkodkan bersama akaun lain. Identiti tidak disahkan.',
                ),
              ),
            if (offer)
              TextField(
                onChanged: (v) => member = v.trim(),
                decoration: InputDecoration(
                  labelText: t(
                    'Recipient signing ID',
                    'ID tandatangan penerima',
                  ),
                ),
              ),
            TextField(
              onChanged: (v) => name = v.trim(),
              maxLength: 80,
              decoration: InputDecoration(
                labelText: note
                    ? t('Reason', 'Sebab')
                    : t('Type your full name', 'Nama penuh anda'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(t('Cancel', 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(title),
          ),
        ],
      ),
    );
    if (yes == true && mounted) {
      if (name.isEmpty || (offer && member.isEmpty)) {
        setState(
          () => error = t('Complete all fields', 'Lengkapkan semua medan'),
        );
        return;
      }
      await run({
        ...values,
        if (offer) 'member': member,
        if (note) 'note': name else 'name': name,
      });
    }
  }

  Widget panel(
    String title,
    List<String> lines, [
    List<Widget> actions = const [],
  ]) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SelectableText(line),
            ),
          Wrap(
            spacing: 8,
            children: [
              ...actions,
              if (canPrint && lines.isNotEmpty)
                TextButton(
                  onPressed: () => printSheet(title, lines),
                  child: Text(t('Print / PDF', 'Cetak / PDF')),
                ),
            ],
          ),
        ],
      ),
    ),
  );
  List<Widget> portfolio(Json d) {
    final q = d['quote'];
    return [
      panel(t('Investment worksheets', 'Lembaran pelaburan'), [
        '${t("Value", "Nilai")}  ${money(d["value"])}',
        '${t("Cost", "Kos")}  ${money(d["cost"])}   ·   ${t("Gain", "Untung")}  ${money(d["gain"])}',
        if (d['largest'] > 5000)
          t(
            'Over half the value is in one asset.',
            'Lebih separuh nilai dalam satu aset.',
          ),
        for (final a in d['assets'])
          '${a["name"]} · ${pct(a["weight"])} · ${money(a["value"])} · Δ ${money(a["value"] - a["cost"])}',
        t(
          'Manual values. Add assets and benchmarks in worksheets.',
          'Nilai manual. Tambah aset dan penanda aras di lembaran.',
        ),
        for (final b in d['benchmarks'])
          '${b["name"]} · ${t("vs benchmark", "berbanding penanda aras")} ${money(b["excess"])}',
      ]),
      panel('Gold API · INR/g · ${q["status"]}', [
        if (q['price'] != null) '${money(q["price"])} · ${q["asOf"]}',
        if (d['ranges'].isEmpty)
          t(
            'Waiting for more observed prices.',
            'Menunggu lebih banyak rekod harga.',
          ),
        for (final r in d['ranges'])
          '${r["days"]}d · ${r["count"]} ${t("observations", "rekod")} · ${money(r["low"])} – ${money(r["high"])} · Δ ${money(r["change"])} · ${t("max drawdown", "susut maksimum")} ${pct(r["drawdown"])}',
      ]),
    ];
  }

  List<Widget> books(Json d) {
    final closed = d['closed'] == true;
    final action = closed
        ? t('Reopen', 'Buka semula')
        : t('Close statement', 'Tutup penyata');
    return [
      if (d['changed'])
        Text(
          t(
            'Records changed after close. Compare both statements.',
            'Rekod berubah selepas penutupan. Bandingkan kedua-dua penyata.',
          ),
        ),
      for (final Json r in [
        if (closed) d['archived'],
        if (!closed || d['changed']) d['report'],
      ])
        panel('${r == d["archived"] ? t("Closed", "Ditutup") : t("Current", "Semasa")} · Apr $year – Mar ${year + 1}', [
          '${t("Profit", "Untung")} ${money(r["profit"])} · ${t("Assets", "Aset")} ${money(r["assets"])} · ${t("Liabilities", "Liabiliti")} ${money(r["liabilities"])}',
          t(
            'Opening / debit / credit / closing (credit balances negative)',
            'Awal / debit / kredit / akhir (baki kredit negatif)',
          ),
          for (final a in r['accounts'])
            '${a["name"]}\n${money(a["opening"])} / ${money(a["debit"])} / ${money(a["credit"])} / ${money(a["closing"])}',
          ...List<String>.from(r['errors']),
          'GST · ${money(r["taxNet"])}',
          t(
            'By worksheet creation month. Taxable / output / credit / net. Estimate only.',
            'Mengikut bulan catatan. Bercukai / output / kredit / bersih. Anggaran sahaja.',
          ),
          for (final a in r['tax'])
            '${a["month"]} · ${pct(a["rate"])}\n${money(a["base"])} / ${money(a["output"])} / ${money(a["credit"])} / ${money(a["net"])}',
        ]),
      panel(
        t('Review history', 'Sejarah semakan'),
        [
          t(
            'Closing saves a snapshot. The ledger stays editable.',
            'Penutupan menyimpan salinan. Lejar masih boleh diedit.',
          ),
          for (final h in d['history'])
            '${h["at"]} · ${h["action"]} · ${h["note"]}',
        ],
        [
          if (closed ||
              d['complete'] &&
                  d['report']['errors'].isEmpty &&
                  (d['report']['accounts'].length > 1 ||
                      d['report']['tax'].isNotEmpty))
            FilledButton(
              onPressed: () => confirm(action, {
                'action': closed ? 'reopen' : 'close',
                'version': d['version'],
                'report': d['report'],
              }, note: true),
              child: Text(action),
            ),
        ],
      ),
    ];
  }

  Widget contract(Json d, Json row, bool mine) {
    final Json a = mine ? (row['agreement'] ?? <String, dynamic>{}) : row;
    final v = row['terms'];
    final owner = mine ? d['id'] : row['owner'];
    Widget act(String id, String label) => FilledButton.tonal(
      onPressed: () => confirm(label, {
        'owner': owner,
        'id': row['id'],
        'version': a['version'] ?? 0,
        'action': id,
      }, offer: id == 'offer'),
      child: Text(label),
    );
    return panel(
      '${v[0]} · ${a["status"] ?? row["status"]}',
      [
        '${v[1]} – ${v[2]}',
        '${t("Fee", "Yuran")} ${money(v[3])} · Deposit ${money(v[4])}',
        'ID ${row["id"]} · $owner',
        if (a.isNotEmpty) '${a["sender"]} · ${a["offered"]} → ${a["member"]}',
        if (a['responded'] != null) '${a["responder"]} · ${a["responded"]}',
        if (a.isEmpty)
          t('No counterparty signature', 'Tiada tandatangan pihak kedua'),
      ],
      [
        if (a['status'] == 'pending') ...[
          if (mine)
            act('withdraw', t('Withdraw', 'Tarik balik'))
          else ...[
            act('sign', t('Accept & sign', 'Terima dan tandatangan')),
            act('decline', t('Decline', 'Tolak')),
          ],
        ] else if (mine && ['Saved', 'Sent'].contains(row['status']))
          act('offer', t('Sign & send', 'Tandatangan dan hantar')),
      ],
    );
  }

  List<Widget> warranty(Json d) => [
    TextField(
      controller: source,
      maxLines: 4,
      maxLength: 12000,
      decoration: InputDecoration(
        labelText: t(
          'Paste text or leave blank to scan image',
          'Tampal teks atau kosongkan untuk imbas imej',
        ),
      ),
    ),
    OutlinedButton(
      onPressed: () =>
          run({if (source.text.trim().isNotEmpty) 'text': source.text}, true),
      child: Text(t('Extract details', 'Ekstrak butiran')),
    ),
    if (fields != null)
      panel(t('Check extracted details', 'Semak butiran'), [
        '${fields!["merchant"] ?? "—"} · ${fields!["purchase"] ?? "—"}',
        if (fields!['amount'] != null) money(fields!['amount']),
        if (fields!['expiry'] == null)
          t('No clear expiry found', 'Tarikh luput tidak jelas'),
      ]),
    ListTile(
      title: Text(t('Warranty expiry', 'Tamat waranti')),
      subtitle: Text(expiry ?? '—'),
      trailing: const Icon(Icons.date_range),
      onTap: () async {
        final day = await showDatePicker(
          context: context,
          initialDate: DateTime.tryParse(expiry ?? '') ?? today,
          firstDate: DateTime(1900),
          lastDate: DateTime(2200, 12, 31),
        );
        if (day != null && mounted) {
          setState(() => expiry = day.toIso8601String().substring(0, 10));
        }
      },
    ),
    if (expiry != null)
      FilledButton(
        onPressed: () => run({'expiry': expiry, 'previous': d['expiry']}),
        child: Text(t('Save to calendar', 'Simpan ke kalendar')),
      ),
    if (d['expiry'] != null)
      TextButton(
        onPressed: () => run({'expiry': null, 'previous': d['expiry']}),
        child: Text(t('Remove reminder', 'Padam peringatan')),
      ),
  ];
  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          heading(
            context,
            widget.document == null ? widget.profile : ProfileType.merchant,
          ),
        ),
        actions: [
          IconButton(
            tooltip: t('Refresh', 'Muat semula'),
            onPressed: busy ? null : () => run(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (path.startsWith('year/'))
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final n in [-1, 1])
                      IconButton(
                        tooltip: n < 0
                            ? t('Previous year', 'Tahun lepas')
                            : t('Next year', 'Tahun depan'),
                        onPressed: year + n > current || year + n < 1900
                            ? null
                            : () {
                                year += n;
                                data = null;
                                run();
                              },
                        icon: Icon(
                          n < 0 ? Icons.chevron_left : Icons.chevron_right,
                        ),
                      ),
                  ],
                ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (d != null) ...[
                if (widget.document != null)
                  ...warranty(d)
                else if (path == 'portfolio')
                  ...portfolio(d)
                else if (path == 'contracts') ...[
                  panel(t('Your signing ID', 'ID tandatangan anda'), [
                    d['id'],
                    t(
                      'Create a Contracts worksheet to invite another account. Typed acceptance only.',
                      'Buat lembaran kontrak untuk menjemput akaun lain. Penerimaan ditaip sahaja.',
                    ),
                  ]),
                  for (final a in d['incoming']) contract(d, a, false),
                  for (final a in d['own']) contract(d, a, true),
                ] else
                  ...books(d),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
