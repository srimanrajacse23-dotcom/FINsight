import '../../auth/api_client.dart';
import '../domain/money.dart';
import '../domain/planning.dart';

typedef Payee = ({
  String name,
  String handle,
  String profile,
  bool invoiceOnly,
  String? note,
  int? amount,
  String? expires,
  String? reference,
});
typedef Contact = ({
  String name,
  String handle,
  String label,
  bool favourite,
  int count,
});
typedef RequestCode = ({String code, String handle, String expires});
typedef Offer = ({String name, int amount, String detail});
typedef WalletHome = ({
  List<Contact> contacts,
  List<Contact> recent,
  List<Contact> frequent,
  Map<String, String> keys,
  Map<String, String> updates,
  List<Offer> offers,
  List<String> providers,
  List<String> operators,
});
typedef Receipt = ({
  String id,
  String name,
  String status,
  String note,
  int amount,
  String? account,
  String? entry,
  String? reference,
  List<String> timeline,
  List<String> issues,
});
typedef HistoryPage = ({List<Receipt> items, bool more});

String stamp(String value) =>
    DateTime.parse(value).toLocal().toString().split('.').first;

typedef IncomingPage = ({
  List<({int amount, String date, String reference, String entry})> rows,
  bool more,
});

class WalletRepository {
  Future<IncomingPage> incoming(bool merchant, int page) async {
    final d = await api.call(
      'wallet/incoming/${merchant ? "merchant" : "personal"}?page=$page',
    );
    return (
      rows: [
        for (final r in d['items'])
          (
            amount: r['amount'] as int,
            date: stamp(r['date']),
            reference: r['reference'] as String,
            entry: r['entry'] as String,
          ),
      ],
      more: d['more'] == true,
    );
  }

  WalletRepository(this.api);
  Future<
    ({
      int count,
      String? profile,
      String? revision,
      String build,
      String? lastLogin,
      int androidBuild,
      String? apkSha256,
      String androidVersion,
    })
  >
  pulse() async {
    final d = await api.call('pulse');
    return (
      revision: d['revision'] as String?,
      lastLogin: d['lastLogin'] as String?,
      apkSha256: d['apkSha256'] as String?,
      androidBuild: (d['androidBuild'] as int?) ?? 0,
      androidVersion: (d['androidVersion'] as String?) ?? '',
      count: d['count'] as int,
      profile: d['profile'] as String?,
      build: d['build'] as String,
    );
  }

  Future<String> requestState(String code) async {
    final d = await api.call('wallet/request/${code.split(':').last}');
    return d['state'] as String;
  }

  final ApiClient api;
  Future<Json> post(String path, Json body) =>
      api.call('wallet/$path', method: 'POST', body: body);
  Future<WalletHome> home() async {
    final d = await api.call('wallet/home');
    List<Contact> people(String key) => [
      for (final p in d[key])
        (
          name: p['name'] as String,
          handle: p['handle'] as String,
          label: (p['label'] ?? p['name']) as String,
          favourite: p['favourite'] == true,
          count: (p['count'] ?? 0) as int,
        ),
    ];
    return (
      contacts: people('contacts'),
      recent: people('recent'),
      frequent: people('frequent'),
      keys: {
        for (final a in d['accounts']) a['name'] as String: a['key'] as String,
      },
      updates: {
        for (final a in d['accounts']) a['name'] as String: stamp(a['updated']),
      },
      offers: [
        for (final o in d['plans'])
          (
            name: o['name'] as String,
            amount: o['amount'] as int,
            detail: o['detail'] as String,
          ),
      ],
      providers: (d['categories'] as List).cast<String>(),
      operators: (d['operators'] as List).cast<String>(),
    );
  }

  Future<Payee> lookup(String code) async {
    if (!RegExp(
      r'^(?:FIN1:INR:fin-[a-f0-9]{16}:[a-f0-9]{32}|fin-[a-f0-9]{16})$',
    ).hasMatch(code)) {
      throw StateError(
        'Unsupported code. Use a FINsight ID or FINsight INR request. UPI is unavailable.',
      );
    }
    final d = await post('lookup', {'code': code});
    return (
      name: d['name'] as String,
      handle: d['handle'] as String,
      profile: d['profile'] as String,
      invoiceOnly: d['invoiceOnly'] == true,
      note: d['note'] as String?,
      amount: d['amount'] as int?,
      expires: d['expires'] == null ? null : stamp(d['expires']),
      reference: d['reference'] as String?,
    );
  }

  Future<RequestCode> receive(
    String? key,
    int? amount,
    String note,
    int hours,
  ) async {
    final d = await post('receive', {
      'profile': key == null ? 'merchant' : 'personal',
      'account': key,
      'amount': amount,
      'note': note,
      'hours': hours,
    });
    return (
      code: d['code'] as String,
      handle: d['handle'] as String,
      expires: stamp(d['expires']),
    );
  }

  Future<void> contact(String id, String label, String action) async {
    await post('contact', {'handle': id, 'label': label, 'action': action});
  }

  Future<Payment> review(
    WalletHome home,
    String id,
    String account,
    int amount, {
    String? code,
    String? note,
    String? provider,
    String? customer,
    String? plan,
    String? service,
    DateTime? due,
  }) async {
    final row = await post('review', {
      'id': id,
      'account': home.keys[account]!,
      'amount': amount,
      'kind': code != null
          ? 'recipient'
          : plan != null
          ? 'recharge'
          : 'bill',
      'code': code ?? '',
      'note': note ?? 'Payment',
      'provider': provider,
      'customer': customer ?? '',
      'plan': plan,
      'service': service,
      'due': due == null
          ? null
          : '${due.toIso8601String().split("T").first}T00:00:00+05:30',
    });
    if (row['status'] != 'pending') {
      throw StateError('Already processed. Check payment history.');
    }
    return Payment(
      row['id'],
      account,
      row['recipient'],
      row['description'],
      MonetaryAmount(row['amount']),
      DateTime.parse(row['created']),
      billId: row['bill'],
    );
  }

  Receipt readReceipt(Json d) => (
    id: d['id'] as String,
    name: d['name'] as String,
    note: d['note'] as String,
    amount: d['amount'] as int,
    status: d['status'] as String,
    account: d['account'] as String?,
    entry: d['entry'] as String?,
    reference: d['reference'] as String?,
    issues: [
      for (final e in d['issues'] ?? [])
        '${e["status"]} · ${stamp(e["date"])} · ${e["note"]}',
    ],
    timeline: [
      for (final e in d['timeline'] ?? [])
        '${e["status"]} · ${stamp(e["date"])}',
    ],
  );
  Future<Json> caps() => api.call('wallet/limits');
  Future<Receipt> receipt(String id) async =>
      readReceipt(await api.call('wallet/receipt/$id'));
  Future<HistoryPage> history(String term, String status, int page) async {
    final d = await api.call(
      Uri(
        path: 'wallet/history',
        queryParameters: {'term': term, 'status': status, 'page': '$page'},
      ).toString(),
    );
    return (
      items: [for (final e in d['items']) readReceipt(e)],
      more: d['more'] == true,
    );
  }
}
