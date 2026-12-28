import '../../auth/api_client.dart';
import '../domain/profile.dart';
import '../domain/operations.dart';

class OperationsRepository {
  OperationsRepository(this.api, ProfileType p) : path = 'operations/${p.name}';
  final ApiClient api;
  final String path;
  Future<Office> load() async {
    final d = await api.call(path);
    return (
      today: d['today'] as String,
      version: d['version'] as String,
      cards: <WorkCard>[
        for (final Json c in d['cards'])
          (
            section: c['section'] as String,
            title: c['title'] as String,
            lines: List<String>.from(c['lines']),
            parent: c['parent'] as String?,
            actions: <Operation>[
              for (final Json a in c['actions'])
                (
                  kind: a['kind'] as String,
                  title: a['title'] as String,
                  fields: <InputSpec>[
                    for (final Json f in a['fields'])
                      (
                        key: f['key'] as String,
                        label: f['label'] as String,
                        type: f['type'] as String,
                      ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Future<void> submit(
    String id,
    String version,
    String kind,
    String? parent,
    Map<String, String> values,
  ) async {
    await api.call(
      path,
      method: 'POST',
      body: {
        'id': id,
        'version': version,
        'kind': kind,
        'parent': parent,
        'values': values,
      },
    );
  }
}
