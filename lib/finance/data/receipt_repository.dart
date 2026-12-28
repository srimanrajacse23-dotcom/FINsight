import 'dart:convert';
import 'dart:typed_data';

import '../../auth/api_client.dart';
import '../domain/money.dart';
import '../domain/receipts.dart';

class RemoteReceiptRepository implements ReceiptRepository {
  RemoteReceiptRepository(this.api);
  final ApiClient api;

  @override
  Future<ReceiptDraft> extract({String? text, Uint8List? image}) async {
    if ((text == null) == (image == null) ||
        (image != null && image.length > ReceiptRepository.maxBytes)) {
      throw const FormatException();
    }
    final result = await api.call(
      'receipts/extract',
      method: 'POST',
      body: {'text': ?text, if (image != null) 'image': base64Encode(image)},
    );
    final day = DateTime.tryParse(result['day'] ?? '');
    return (
      merchant: result['merchant'] as String,
      category: result['category'] as String,
      reason: result['reason'] as String,
      day: day != null && !day.isAfter(DateTime.now()) ? day : null,
      amount: result['amount'] == null
          ? null
          : MonetaryAmount(result['amount']),
    );
  }

  @override
  Future<ReviewPage> review(int page) async {
    final result = await api.call('receipts/review?page=$page');
    return (
      more: result['more'] == true,
      items: [
        for (final item in result['items'])
          (
            id: item['id'] as String,
            title: item['description'] as String,
            category: item['category'] as String,
            amount: MonetaryAmount(item['amount']),
            date: DateTime.parse(item['day']),
            duplicate: item['duplicate'] == true,
          ),
      ],
    );
  }

  @override
  Future<String> suggest(String merchant, String description) async {
    final result = await api.call(
      'receipts/suggest',
      method: 'POST',
      body: {
        'merchant': merchant.trim(),
        'description': description.trim().isEmpty
            ? merchant.trim()
            : description.trim(),
      },
    );
    return result['category'] as String;
  }

  @override
  Future<bool> duplicate(
    String merchant,
    String description,
    MonetaryAmount amount,
    DateTime date,
  ) async {
    final result = await api.call(
      'receipts/check',
      method: 'POST',
      body: {
        'merchant': merchant.trim(),
        'description': description.trim(),
        'amount': amount.minor,
        'date': date.toUtc().toIso8601String(),
      },
    );
    return result['duplicate'] as bool;
  }
}
