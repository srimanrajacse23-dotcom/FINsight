import '../../auth/api_client.dart';
import '../domain/profile.dart';
import '../domain/work_coach.dart';

class WorkCoachRepository {
  const WorkCoachRepository(this.api);
  final ApiClient api;
  Future<List<String>> installed() async {
    final d = await api.call('work-coach/models/local');
    if (d['online'] != true) {
      throw StateError('Offline');
    }
    return List<String>.from(d['models']);
  }

  Future<WorkAdvice> ask(
    ProfileType p,
    String text,
    String? previous,
    bool local, [
    String? model,
    bool groq = false,
  ]) async {
    final d = await api.call(
      'work-coach/${p.name}',
      method: 'POST',
      body: {
        'question': text,
        'local': local,
        if (groq && local && text.trim().isNotEmpty) 'groq': true,
        'previous': previous,
        'model': ?model,
      },
    );
    return (
      month: d['month'] as String,
      income: d['income'] as int,
      expenses: d['expenses'] as int,
      health: d['health'] as String,
      forecast: d['forecast'] as String,
      topic: d['topic'] as String,
      source: d['source'] as String,
      reply: d['reply'] as String,
    );
  }
}
