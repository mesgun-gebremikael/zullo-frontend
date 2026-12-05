import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart' show StoreTransaction;
import 'package:zullo_app/services/commerce_service.dart';

void main() {
  test('native consumable result retains exact store transaction identity', () {
    final receipt = RevenueCatBilling.checkoutReceipt(
        const StoreTransaction(
            'native-exact-id', 'zullo_superlikes_5', '2026-11-29T12:00:00Z'),
        store: 'app_store',
        expectedProduct: 'zullo_superlikes_5',
        nativeProduct: 'zullo_superlikes_5');
    expect(receipt.transactionId, 'native-exact-id');
    expect(receipt.identifierKind, 'store');
    expect(receipt.productId, 'zullo_superlikes_5');
  });

  test(
      'Google base-product callback accepts selected canonical subscription package',
      () {
    final receipt = RevenueCatBilling.checkoutReceipt(
        const StoreTransaction(
            'google-order', 'zullo_premium', '2026-11-29T12:00:00Z'),
        store: 'play_store',
        expectedProduct: 'zullo_premium_monthly',
        nativeProduct: 'zullo_premium:monthly',
        subscriptionPeriod: 'P1M');
    expect(receipt.productId, 'zullo_premium_monthly');
  });

  for (final (id, product, store, expected, native, period) in [
    (
      'id',
      'zullo_premium:annual',
      'play_store',
      'zullo_premium_monthly',
      'zullo_premium:monthly',
      'P1M'
    ),
    (
      'id',
      'zullo_boost_1',
      'app_store',
      'zullo_superlikes_5',
      'zullo_superlikes_5',
      null
    ),
    (
      '',
      'zullo_superlikes_5',
      'app_store',
      'zullo_superlikes_5',
      'zullo_superlikes_5',
      null
    ),
    (
      '   ',
      'zullo_superlikes_5',
      'app_store',
      'zullo_superlikes_5',
      'zullo_superlikes_5',
      null
    ),
    (
      'id',
      'unknown_product',
      'app_store',
      'unknown_product',
      'unknown_product',
      null
    ),
    (
      'id',
      'zullo_superlikes_5',
      'unknown_store',
      'zullo_superlikes_5',
      'zullo_superlikes_5',
      null
    ),
    (
      'id',
      'zullo_premium',
      'play_store',
      'zullo_premium_annual',
      'zullo_premium:monthly',
      'P1M'
    ),
  ]) {
    test(
        'inconsistent native result is rejected: $id $product $store $expected',
        () {
      expect(
          () => RevenueCatBilling.checkoutReceipt(
              StoreTransaction(id, product, '2026-11-29T12:00:00Z'),
              store: store,
              expectedProduct: expected,
              nativeProduct: native,
              subscriptionPeriod: period),
          throwsStateError);
    });
  }
}
