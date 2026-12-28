import 'money.dart';
import 'profile.dart';

typedef MonthFlow = ({String month, int incoming, int outgoing, int net});
typedef WorkEntry = ({
  String id,
  String label,
  String kind,
  String day,
  int amount,
  int? remaining,
  String? sale,
});

extension WorkLabels on ProfileType {
  String get title => name[0].toUpperCase() + name.substring(1);
  String get credit => this == ProfileType.merchant ? 'Sale' : 'Receipt';
  String get debit => switch (this) {
    ProfileType.business => 'Payment',
    ProfileType.merchant => 'Refund',
    _ => 'Expense',
  };
  String get focus => switch (this) {
    ProfileType.business => 'Business cash flow',
    ProfileType.freelancer => 'Client receipts',
    ProfileType.merchant => 'Net sales',
    _ => 'Personal',
  };
  String get goal => switch (this) {
    ProfileType.business => 'Net cash flow',
    ProfileType.freelancer => 'Client income',
    _ => 'Net sales',
  };
}

String workMoney(int n) => formatRupees(MonetaryAmount(n));

class WorkBook {
  WorkBook({
    this.more = false,
    required this.profile,
    required this.today,
    required this.daily,
    required this.months,
    required this.entries,
    this.viewer,
    this.target,
    this.shared = const [],
  });
  final bool more;
  final ProfileType profile;
  final String today;
  final int daily;
  final List<MonthFlow> months;
  final List<WorkEntry> entries;
  final String? viewer;
  final int? target;
  final List<(String, int)> shared;
  MonthFlow get current => months.first;
  int get progress =>
      profile == ProfileType.freelancer ? current.incoming : current.net;
  String get goalStatus {
    final amount = target;
    if (amount == null) return 'Open Targets to set a monthly target.';
    final gap = amount - progress;
    return gap > 0
        ? '${workMoney(gap)} remaining to reach ${workMoney(amount)}.'
        : 'Target reached · ${workMoney(-gap)} above ${workMoney(amount)}.';
  }

  String get evidence {
    if (entries.isEmpty) {
      return 'Record your first ${profile.credit.toLowerCase()} to start tracking.';
    }
    final m = current;
    if (profile == ProfileType.freelancer) {
      final receipts = months.skip(1).map((m) => m.incoming).toList()..sort();
      if (receipts.isEmpty || receipts.last == 0) {
        return 'No receipts in the prior five months. Add dated client receipts to compare income.';
      }
      return 'Prior five months · ${workMoney(receipts.first)} to ${workMoney(receipts.last)} in recorded receipts. Months without recorded income · ${receipts.where((v) => v == 0).length}.';
    }
    if (profile == ProfileType.merchant) {
      return 'Today’s net sales are ${workMoney(daily)}. This month, ${workMoney(m.outgoing)} in refunds reduced gross sales of ${workMoney(m.incoming)} to ${workMoney(m.net)}.';
    }
    return 'Receipts of ${workMoney(m.incoming)} less payments of ${workMoney(m.outgoing)} give ${workMoney(m.net)} this month. ${m.net < 0 ? 'Review outgoing payments before adding commitments.' : 'Check outstanding invoices before planning new spending.'}';
  }
}
