typedef Party = ({String id, String kind, String name, String? contact});
typedef Posting = ({
  String day,
  String label,
  String debit,
  String credit,
  int amount,
});
typedef Trial = ({String account, int debit, int credit, int balance});
typedef History = ({
  String id,
  String day,
  String kind,
  String? method,
  String? reference,
  int? amount,
  String? reason,
});
typedef Document = ({
  String id,
  String? party,
  String number,
  String name,
  String due,
  String? issued,
  String kind,
  int amount,
  int paid,
  int remaining,
  List<String> breakdown,
  int credited,
  List<History> history,
});

class BusinessBooks {
  BusinessBooks({
    required this.today,
    required this.owner,
    required this.parties,
    required this.documents,
    required this.trial,
    required this.journal,
    required this.errors,
    required this.matched,
    required this.months,
  });
  final String today, owner;
  final List<Party> parties;
  final List<Document> documents;
  final List<Trial> trial;
  final List<Posting> journal;
  final List<String> errors;
  final int matched;
  final List<({String month, int revenue, int expenses})> months;
  int balance(String name) =>
      trial.firstWhere((a) => a.account == name).balance;
  int get funds => balance('Bank') + balance('Cash');
  int get revenue => -balance('Revenue');
  int get gross => revenue - balance('Direct costs');
  int get net => gross - balance('Overheads');
  int get expenses => revenue - net;
  int get receipts => trial
      .where((a) => ['Cash', 'Bank'].contains(a.account))
      .fold(0, (n, a) => n + a.debit);
  int get forecastRevenue =>
      months.skip(1).fold<int>(0, (n, m) => n + m.revenue) ~/ 3;
  int get forecastExpenses =>
      months.skip(1).fold<int>(0, (n, m) => n + m.expenses) ~/ 3;
  int? get breakEven => gross <= 0
      ? null
      : ((BigInt.from(balance('Overheads')) * BigInt.from(revenue) +
                    BigInt.from(gross - 1)) ~/
                BigInt.from(gross))
            .toInt();
  bool overdue(Document d) =>
      d.remaining > 0 && d.issued != null && d.due.compareTo(today) < 0;
  Party? party(String? id) => parties.where((p) => p.id == id).firstOrNull;
  Iterable<Document> active(String id) => documents.where(
    (d) => d.party == id && d.issued != null && d.kind != 'cancelled',
  );
}
