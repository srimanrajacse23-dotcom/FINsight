import 'dart:typed_data';

import 'money.dart';

enum Frequency { once, weekly, monthly, quarterly, yearly }

enum PaymentStatus { pending, successful, failed, cancelled, reversed }

class Payment {
  Payment(
    this.id,
    this.account,
    this.recipient,
    this.description,
    this.amount,
    this.date, {
    this.billId,
    this.entryId,
    this.due,
    this.frequency,
    this.status = PaymentStatus.pending,
  }) {
    if ([id, account, recipient, description].any((s) => s.trim().isEmpty) ||
        amount.minor <= 0) {
      throw ArgumentError('Invalid payment');
    }
  }
  final DateTime? due;
  final Frequency? frequency;
  final String id, account, recipient, description;
  final String? billId, entryId;
  final MonetaryAmount amount;
  final DateTime date;
  final PaymentStatus status;
  Payment withStatus(PaymentStatus value) => Payment(
    id,
    account,
    recipient,
    description,
    amount,
    date,
    billId: billId,
    entryId: entryId,
    due: due,
    frequency: frequency,
    status: value,
  );
}

class SavingsGoal {
  SavingsGoal(
    this.id,
    this.name,
    this.target,
    this.deadline, {
    MonetaryAmount? saved,
    this.archived = false,
  }) : saved = saved ?? MonetaryAmount(0) {
    if (name.trim().isEmpty ||
        id.isEmpty ||
        target.minor <= 0 ||
        this.saved.minor < 0 ||
        this.saved.minor > target.minor) {
      throw ArgumentError('Check the goal and target amount');
    }
  }
  final String id, name;
  final MonetaryAmount target, saved;
  final DateTime deadline;
  final bool archived;
  double get progress => saved.minor / target.minor;
  MonetaryAmount get remaining => target - saved;
}

class Policy {
  Policy({
    this.id,
    required this.provider,
    required this.kind,
    required this.number,
    required this.premium,
    required this.coverage,
    required this.start,
    required this.renewal,
    required this.expiry,
    this.documentId,
    Uint8List? image,
  }) : image = image == null
           ? null
           : Uint8List.fromList(image).asUnmodifiableView() {
    if ([provider, kind, number].any((s) => s.trim().isEmpty) ||
        premium.minor <= 0 ||
        coverage.minor <= 0 ||
        renewal.isBefore(start) ||
        expiry.isBefore(renewal) ||
        !expiry.isAfter(start) ||
        (image != null && (image.isEmpty || image.length > maxBytes))) {
      throw ArgumentError('Check the policy details and date order');
    }
  }
  static const maxBytes = 3 * 1024 * 1024;
  final String? id;
  final String provider, kind, number;
  final MonetaryAmount premium, coverage;
  final DateTime start, renewal, expiry;
  final String? documentId;
  final Uint8List? image;
  String status(DateTime now) {
    final d = DateTime(now.year, now.month, now.day);
    if (d.isBefore(start)) return 'Upcoming';
    if (d.isAfter(expiry)) return 'Expired';
    return d.isBefore(renewal) ? 'Active' : 'Renewal due';
  }

  String get masked =>
      '•••• ${number.length > 4 ? number.substring(number.length - 4) : ''}';
}

class ArchivedBudget {
  const ArchivedBudget(this.start, this.limit, this.allocations);
  final DateTime start;
  final MonetaryAmount limit;
  final Map<String, MonetaryAmount> allocations;
}

class PlanRecords {
  const PlanRecords({
    this.goals = const [],
    this.policies = const [],
    this.payments = const [],
    this.paymentVersion,
    this.archivedLimits = const [],
  });
  final List<SavingsGoal> goals;
  final List<Policy> policies;
  final String? paymentVersion;
  final List<Payment> payments;
  final List<ArchivedBudget> archivedLimits;
  MonetaryAmount get earmarked => goals
      .where((g) => !g.archived)
      .fold(MonetaryAmount(0), (sum, g) => sum + g.saved);
  PlanRecords update({
    Iterable<SavingsGoal>? goals,
    Iterable<Policy>? policies,
    Iterable<Payment>? payments,
    List<ArchivedBudget>? archivedLimits,
  }) => PlanRecords(
    goals: List.unmodifiable(goals ?? this.goals),
    policies: List.unmodifiable(policies ?? this.policies),
    paymentVersion: paymentVersion,
    payments: List.unmodifiable(payments ?? this.payments),
    archivedLimits: List.unmodifiable(archivedLimits ?? this.archivedLimits),
  );
}
