import '../../auth/api_client.dart';
import '../domain/profile.dart';

class HouseholdRepository {
  HouseholdRepository(this.api) : owner = api.user?['id'];
  final ApiClient api;
  final Object? owner;
  void check() {
    if (owner == null || owner != api.user?['id']) {
      throw StateError('Account changed. Reopen this screen.');
    }
  }

  Future<Json> request(String path, [Json? body]) async {
    check();
    final result = await api.call(
      path,
      method: body == null ? 'GET' : 'POST',
      body: body,
    );
    check();
    return result;
  }

  Future<Json> load(bool calendar) =>
      request(calendar ? 'household/commitments' : 'household');
  Future<Json> edit(Json plan, String month, String action, Json values) =>
      request('household', {
        ...values,
        'owner': plan['owner'],
        'month': month,
        'action': action,
        'revision': plan['revision'],
      });
  Future<Json> review(Json row, String action, String note) => request(
    'wallet/issue/${Uri.encodeComponent(row["id"])}',
    {'note': note, 'action': action, 'version': row['version']},
  );
  Future<Json> ask(
    ProfileType profile,
    String question,
    int decline,
    int extra,
  ) => request('household/coach/${profile.name}', {
    'question': question,
    'decline': decline,
    'extra': extra,
  });
}
