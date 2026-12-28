import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../../auth/api_client.dart';
import '../domain/profile.dart';
import '../domain/funds.dart';

class FundsRepository {
  FundsRepository(this.api, ProfileType profile)
    : path = 'treasury/${profile.name}';
  final ApiClient api;
  final String path;
  Future<Funds> load() async {
    final d = await api.call(path);
    return Funds(
      d['today'],
      Map<String, int>.from(d['accounts']),
      [
        for (final Json i in d['items'])
          (
            key: i['key'] as String,
            day: i['day'] as String,
            label: i['label'] as String,
            amount: i['amount'] as int,
            category: i['category'] as String,
            account: i['account'] as String,
            reference: i['reference'] as String?,
          ),
      ],
      [
        for (final Json b in d['budgets'])
          (
            category: b['category'] as String,
            limit: b['limit'] as int,
            spent: b['spent'] as int,
          ),
      ],
      {
        for (final e in (d['checks'] as Json).entries)
          e.key: (
            day: e.value['day'] as String,
            expected: e.value['expected'] as int,
            counted: e.value['counted'] as int,
          ),
      },
      [
        for (final Json t in d['transfers'])
          (
            source: t['source'] as String,
            destination: t['destination'] as String,
            day: t['day'] as String,
            amount: t['amount'] as int,
          ),
      ],
    );
  }

  Future<Draft> scan(Uint8List image, String today) async {
    final d = await api.call(
      '$path/extract',
      method: 'POST',
      body: {'image': base64Encode(image)},
    );
    return (
      label: d['label'] as String,
      category: d['category'] as String,
      day: (d['day'] ?? today) as String,
      kind: 'expense',
      amount: (d['amount'] ?? 0) as int,
      reference: null,
    );
  }

  Future<void> save(
    String op,
    String account, {
    int amount = 0,
    String? target,
    String category = 'Other',
    Draft? row,
    bool confirm = false,
  }) async {
    final random = Random.secure();
    await api.call(
      path,
      method: 'POST',
      body: {
        'id': List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join(),
        'action': op,
        'account': account,
        'amount': amount,
        'category': category,
        'target': target,
        'confirm': confirm,
        if (row != null)
          'row': {
            'account': account,
            'category': row.category,
            'day': row.day,
            'label': row.label,
            'amount': row.amount,
            'kind': row.kind,
            'reference': row.reference,
          },
      },
    );
  }
}
