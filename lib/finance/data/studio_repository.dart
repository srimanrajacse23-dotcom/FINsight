import '../../auth/api_client.dart';
import '../domain/studio.dart';
import '../domain/profile.dart';

class StudioRepository {
  StudioRepository(this.api, this.profile);
  final ApiClient api;
  final ProfileType profile;
  Future<StudioBook> load() async =>
      StudioBook(await api.call('studio/${profile.name}'));
  Future<void> save(String id, String kind, Json fields) async {
    final path = ['product', 'project', 'expense', 'restock'].contains(kind)
        ? 'planner'
        : 'studio';
    await api.call(
      '$path/${profile.name}',
      method: 'POST',
      body: {'id': id, 'kind': kind, ...fields},
    );
  }

  Future<String> qr(StudioRow doc) async =>
      (await api.call(
            'wallet/receive',
            method: 'POST',
            body: {
              'profile': profile.name,
              'invoice': doc.id,
              'amount': doc.due,
              'note': doc.text('number'),
            },
          ))['code']
          as String;
}
