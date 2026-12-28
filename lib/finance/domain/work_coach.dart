import 'money.dart';
import 'studio.dart';

typedef WorkAdvice = ({
  String month,
  int income,
  int expenses,
  String health,
  String forecast,
  String topic,
  String source,
  String reply,
});

int scenarioNet(WorkAdvice data, String incoming, String outgoing) {
  final change = zeroAmount(incoming.trim()) - zeroAmount(outgoing.trim());
  return MonetaryAmount(data.income - data.expenses + change).minor;
}
