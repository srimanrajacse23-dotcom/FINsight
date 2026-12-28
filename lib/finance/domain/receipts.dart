import 'dart:typed_data';

import 'money.dart';

typedef ReceiptDraft = ({
  String merchant,
  String category,
  String reason,
  MonetaryAmount? amount,
  DateTime? day,
});

typedef ExpenseFlag = ({
  String id,
  String title,
  String category,
  DateTime date,
  MonetaryAmount amount,
  bool duplicate,
});

typedef ReviewPage = ({List<ExpenseFlag> items, bool more});

abstract interface class ReceiptRepository {
  static const maxBytes = 2000000;
  Future<ReceiptDraft> extract({String? text, Uint8List? image});
  Future<ReviewPage> review(int page);
  Future<String> suggest(String merchant, String description);
  Future<bool> duplicate(
    String merchant,
    String description,
    MonetaryAmount amount,
    DateTime date,
  );
}
