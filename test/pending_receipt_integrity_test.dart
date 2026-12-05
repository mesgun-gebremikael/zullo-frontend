import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zullo_app/services/pending_store_purchase.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final receipt in [
    const StorePurchase('app_store', 'other-valid-receipt', 'zullo_boost_1'),
    const StorePurchase('app_store', '', 'zullo_superlikes_5'),
    const StorePurchase('unknown', 'receipt', 'zullo_superlikes_5'),
    const StorePurchase('play_store', 'receipt', 'zullo_superlikes_5',
        identifierKind: 'unknown'),
  ]) {
    test('invalid attachment preserves original guard ${receipt.toJson()}',
        () async {
      final storage = PendingPurchaseStorage();
      final pending = await storage.reserve('owner', 'zullo_superlikes_5');
      await expectLater(storage.attachReceipt('owner', pending, receipt),
          throwsFormatException);
      final retained = await storage.read('owner');
      expect(retained?.attemptId, pending.attemptId);
      expect(retained?.receipt, isNull);
      await expectLater(storage.reserve('owner', 'zullo_superlikes_5'),
          throwsA(isA<PendingCheckoutException>()));
    });
    test('corrupt persisted receipt fails closed ${receipt.toJson()}',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final original = jsonEncode(PendingStorePurchase(
              'zullo_superlikes_5', DateTime.utc(2026),
              receipt: receipt)
          .toJson());
      await prefs.setString('zullo.pending_purchase.v1.owner', original);
      final storage = PendingPurchaseStorage();
      await expectLater(storage.read('owner'), throwsFormatException);
      await expectLater(storage.reserve('owner', 'zullo_superlikes_5'),
          throwsFormatException);
      expect(prefs.getString('zullo.pending_purchase.v1.owner'), original);
    });
  }
  test('legacy exact receipts and provider aliases remain readable', () async {
    final storage = PendingPurchaseStorage();
    for (final kind in ['store', 'revenuecat']) {
      final pending = PendingStorePurchase(
          'zullo_superlikes_5', DateTime.utc(2026),
          receipt: StorePurchase('app_store', 'exact', 'zullo_superlikes_5',
              identifierKind: kind));
      await storage.save('owner', pending);
      final restored = await storage.read('owner');
      expect(restored?.attemptId, isNull);
      expect(restored?.receipt?.identifierKind, kind);
    }
  });
}
