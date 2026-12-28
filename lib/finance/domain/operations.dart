import 'studio.dart';

typedef InputSpec = ({String key, String label, String type});
typedef Operation = ({String kind, String title, List<InputSpec> fields});
typedef WorkCard = ({
  String section,
  String title,
  List<String> lines,
  String? parent,
  List<Operation> actions,
});
typedef Office = ({String today, String version, List<WorkCard> cards});

String encodeInput(InputSpec spec, String value) {
  switch (spec.type) {
    case 'money':
    case 'zero':
    case 'percent':
      final n = zeroAmount(value);
      if (spec.type == 'money' && n == 0) {
        throw ArgumentError('Enter a positive amount');
      }
      if (spec.type == 'percent' && n > 10000) {
        throw ArgumentError('Use a percentage from 0 to 100');
      }
      return n.toString();
    case 'number':
      return whole(value).toString();
    default:
      return value;
  }
}
