import 'dart:convert';
import 'dart:typed_data';

import '../../auth/api_client.dart';
import '../../app/private_cache.dart';
import '../../app/android_tools.dart';
import '../domain/centre.dart';
import '../domain/profile.dart';

List<Notice> _entries(List rows) => [
  for (final Json row in rows)
    (
      id: row['id'] as String,
      day: row['day'] as String,
      kind: row['kind'] as String,
      title: row['title'] as String,
      detail: row['detail'] as String,
      amount: row['amount'] as int?,
      read: row['read'] == true,
    ),
];

ProfileReport _report(Json data) => (
  profile: ProfileType.values.byName(data['profile']),
  months: [
    for (final Json row in data['months'])
      (
        month: row['month'] as String,
        incoming: row['income'] as int,
        outgoing: row['expenses'] as int,
        net: row['net'] as int,
      ),
  ],
  forecastIncome: data['totals']['forecastIncome'] as int?,
  forecastExpenses: data['totals']['forecastExpenses'] as int?,
);

class CentreRepository {
  CentreRepository(this._api);
  final ApiClient _api;
  Future<
    ({
      String saved,
      ProfileReport report,
      List<Notice> alerts,
      List<Notice> calendar,
      List<Answer> coach,
    })?
  >
  cached(ProfileType profile) async {
    if (!androidTools) return null;
    final id = _api.user?['id'];
    if (id == null) return null;
    final data = await PrivateCache(id, 'overview.${profile.name}').read();
    if (data == null ||
        id != _api.user?['id'] ||
        data['profile'] != profile.name) {
      return null;
    }
    return (
      saved: (data['saved'] as String).substring(0, 16).replaceFirst('T', ' '),
      report: _report(data),
      alerts: _entries(data['alerts'] ?? []),
      calendar: _entries(data['calendar'] ?? []),
      coach: <Answer>[
        for (final Json row in data['coach'] ?? [])
          (
            question: row['question'] as String,
            answer: row['answer'] as String,
            evidence: List<String>.from(row['evidence']),
          ),
      ],
    );
  }

  Future<CentreOverview> overview(ProfileType profile) async {
    final id = androidTools ? (_api.user?['id']) : null;
    final data = await _api.call('insights/${profile.name}');
    final report = _report(data);
    if (profile != report.profile) throw StateError('Profile mismatch');
    if (id != null && id == _api.user?['id']) {
      await PrivateCache(id, 'overview.${profile.name}').save({
        'saved': DateTime.now().toIso8601String(),
        'months': data['months'],
        for (final name in ['alerts', 'calendar', 'coach'])
          name: (data[name] as List).take(40).toList(),
        'profile': profile.name,
        'totals': data['totals'],
      });
    }
    return (
      today: data['today'] as String,
      report: report,
      alerts: _entries(data['alerts']),
      calendar: _entries(data['calendar']),
      coach: [
        for (final Json row in data['coach'])
          (
            question: row['question'] as String,
            answer: row['answer'] as String,
            evidence: List<String>.from(row['evidence']),
          ),
      ],
    );
  }

  Future<void> markRead(ProfileType profile, String id) async {
    await _api.call(
      'insights/${profile.name}/read',
      method: 'POST',
      body: {'id': id},
    );
  }

  Future<Matches> find(Lookup query) async {
    final result = await _api.call(
      'insights/${query.profile.name}/search',
      method: 'POST',
      body: {'term': query.term, 'page': query.page, 'audit': query.audit},
    );
    return (items: _entries(result['items']), more: result['more'] == true);
  }

  Future<List<ProfileReport>> compare() async {
    final result = await _api.call(
      'insights/compare',
      method: 'POST',
      body: {'includeAll': true},
    );
    return [for (final Json data in result['profiles']) _report(data)];
  }

  Future<List<VaultItem>> list(ProfileType profile) async {
    final result = await _api.call('vault/${profile.name}');
    return [
      for (final Json item in result['items'])
        (
          id: item['id'] as String,
          title: item['title'] as String,
          day: item['day'] as String,
        ),
    ];
  }

  Future<void> store(ProfileType profile, String title, Uint8List image) async {
    await _api.call(
      'vault/${profile.name}',
      method: 'POST',
      body: {'title': title, 'image': base64Encode(image)},
    );
  }

  Future<Uint8List> load(ProfileType profile, String id) async =>
      base64Decode((await _api.call('vault/${profile.name}/$id'))['image']);

  Future<void> remove(ProfileType profile, String id) async {
    await _api.call('vault/${profile.name}/$id', method: 'DELETE');
  }
}

extension ReviewReader on CentreRepository {
  Future<Review> review(ReviewQuery q) async {
    final v = await _api.call(
      'insights/${q.profile.name}/review?start=${q.start}&end=${q.end}',
    );
    return Review(
      {
        for (final e in (v['days'] as Json).entries)
          e.key: (
            incoming: e.value[0] as int,
            outgoing: e.value[1] as int,
            count: e.value[2] as int,
          ),
      },
      (v['groups'] as Json).cast<String, int>(),
      (v['hours'] as Json).cast<String, int>(),
      v['previous'],
      v['prior'][0],
      v['prior'][1],
      List<String>.from(v['facts']),
      List<String>.from(v['repeats']),
      departments: Map<String, int>.from(v['inputs']['costs'] ?? {}),
      gap: v['inputs']['gap'] as int?,
    );
  }
}
