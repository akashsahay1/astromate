import 'package:flutter_test/flutter_test.dart';
import 'package:astromate/models/transaction.dart';
import 'package:astromate/screens/wallet/transaction_history.dart';

Transaction tx(String d) => Transaction.fromJson({'id': '1', 'type': 'debit', 'amount': 80, 'description': d, 'created_at': '2026-12-05T09:00:00Z', 'status': 'completed'});

void main() {
  test('wallet row titles are short and readable', () {
    expect(txShortTitle(tx('Payment for video_call session (1 minutes)')), 'Video call · 1 min');
    expect(txShortTitle(tx('Payment for chat session (7 minutes)')), 'Chat · 7 min');
    expect(txShortTitle(tx('Refund: chat never reached the expert (duplicate session bug, 2026-12-03)')), 'Refund');
    expect(txShortTitle(tx('Video call · 1 min')), 'Video call · 1 min');
    expect(txTitle(tx('Payment for voice_call session (1 minutes)')), 'Payment for voice call session (1 minute)');
  });
}
