typedef FundLine = ({
  String key,
  String day,
  String label,
  int amount,
  String category,
  String account,
  String? reference,
});
typedef LimitLine = ({String category, int spent, int limit});
typedef CheckLine = ({String day, int expected, int counted});
typedef TransferLine = ({
  String day,
  String source,
  String destination,
  int amount,
});
typedef Draft = ({
  String label,
  String day,
  int amount,
  String category,
  String kind,
  String? reference,
});

class Funds {
  const Funds(
    this.today,
    this.accounts,
    this.items,
    this.budgets,
    this.checks,
    this.transfers,
  );
  final String today;
  final Map<String, int> accounts;
  final List<FundLine> items;
  final List<LimitLine> budgets;
  final Map<String, CheckLine> checks;
  final List<TransferLine> transfers;
  List<FundLine> possible(String account, Draft row) => items
      .where(
        (x) =>
            x.account == account &&
            x.day == row.day &&
            x.amount == (row.kind == 'income' ? row.amount : -row.amount),
      )
      .toList();
  bool used(String account, Draft row) =>
      row.reference != null &&
      items.any((i) => i.account == account && i.reference == row.reference);
}
