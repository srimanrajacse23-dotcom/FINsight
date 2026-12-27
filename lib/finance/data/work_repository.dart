import '../../auth/api_client.dart';
import '../domain/work.dart';
import '../domain/profile.dart';

class WorkRepository {
  WorkRepository(this.api);
  final ApiClient api;
  Future<({List<WorkEntry> items, bool more})> lookup(
    String term,
    int page,
  ) async {
    final data = await api.call(
      'work/merchant/lookup',
      method: 'POST',
      body: {'term': term, 'page': page},
    );
    return (
      more: data['more'] as bool,
      items: [
        for (final r in data['items'])
          (
            id: r['id'] as String,
            label: r['label'] as String,
            kind: 'sale',
            day: r['day'] as String,
            amount: r['amount'] as int,
            remaining: r['remaining'] as int?,
            sale: null,
          ),
      ],
    );
  }

  Future<WorkBook> load(ProfileType profile, {int page = 0}) async {
    final data = await api.call('work/${profile.name}?page=$page');
    return WorkBook(
      more: data['more'] == true,
      profile: profile,
      today: data['today'],
      daily: data['daily'],
      target: data['target'],
      viewer: data['viewer'],
      shared: [
        for (final r in data['shared']) (r['name'] as String, r['net'] as int),
      ],
      months: [
        for (final m in data['months'])
          (
            month: m['month'] as String,
            incoming: m['incoming'] as int,
            outgoing: m['outgoing'] as int,
            net: m['net'] as int,
          ),
      ],
      entries: [
        for (final r in data['entries'])
          (
            id: r['id'] as String,
            kind: r['kind'] as String,
            label: r['label'] as String,
            day: r['day'] as String,
            amount: r['amount'] as int,
            remaining: r['remaining'] as int?,
            sale: r['sale'] as String?,
          ),
      ],
    );
  }

  Future<void> post(
    ProfileType profile,
    String id,
    String kind,
    String label,
    int amount,
    String day,
    String? sale,
  ) async {
    await api.call(
      'work/${profile.name}/entries',
      method: 'POST',
      body: {
        'id': id,
        'kind': kind,
        'label': label,
        'amount': amount,
        'day': day,
        'sale': sale,
      },
    );
  }

  Future<void> target(ProfileType profile, int amount) async {
    await api.call(
      'work/${profile.name}/target',
      method: 'POST',
      body: {'amount': amount},
    );
  }

  Future<void> viewer(String? email) async {
    await api.call(
      'work/business/viewer',
      method: 'POST',
      body: {'email': email},
    );
  }
}
