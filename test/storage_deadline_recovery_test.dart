import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zullo_app/services/account_service.dart';
import 'package:zullo_app/services/auth_storage.dart';
import 'package:zullo_app/services/block_service.dart';
import 'package:zullo_app/services/commerce_service.dart';
import 'package:zullo_app/services/known_purchase_recovery.dart';
import 'package:zullo_app/services/pending_store_purchase.dart';

class _Storage extends AuthStorage {
  Completer<String?>? token, owner;
  @override
  Future<String?> getToken() => token?.future ?? Future.value('token');
  @override
  Future<String?> getUserId() => owner?.future ?? Future.value('owner');
}

class _Pending extends PendingPurchaseStorage {
  Completer<PendingStorePurchase?>? pending;
  int clears = 0;
  final value = PendingStorePurchase('zullo_boost_1', DateTime.utc(2026),
      receipt: const StorePurchase('app_store', 'receipt', 'zullo_boost_1'));
  @override
  Future<PendingStorePurchase?> read(String user) =>
      pending?.future ?? Future.value(value);
  @override
  Future<void> clear(String user, {PendingStorePurchase? expected}) async {
    clears++;
  }
}

class _Commerce extends CommerceClient {
  Completer<CommerceState>? pending;
  int syncs = 0;
  @override
  Future<CommerceState> sync() {
    syncs++;
    return pending?.future ?? Future.value(const CommerceState());
  }
}

void main() {
  for (final account in [true, false]) {
    testWidgets(
        'stalled token read times out without late HTTP and supports retry account=$account',
        (tester) async {
      var calls = 0;
      final storage = _Storage()..token = Completer<String?>();
      final lateToken = storage.token!;
      final client = MockClient((r) async {
        calls++;
        return http.Response(account ? '{"paused":true}' : '[]', 200);
      });
      final service = AccountService(storage: storage, client: client);
      final blocks = BlockService(storage: storage, client: client);
      Future<Object> request() async =>
          account ? await service.paused() : await blocks.getBlockedUsers();
      final failed = expectLater(request(), throwsA(isA<TimeoutException>()));
      await tester.pump(const Duration(seconds: 6));
      await failed;
      lateToken.complete('obsolete-token');
      await tester.pump();
      expect(calls, 0);
      storage.token = null;
      final result = await tester.runAsync(request);
      expect(calls, 1);
      expect(result, account ? true : isEmpty);
    });
  }
  for (final stage in ['owner', 'pending', 'provider']) {
    testWidgets(
        'purchase recovery releases stalled $stage and ignores its late completion',
        (tester) async {
      final storage = _Storage();
      final purchases = _Pending();
      final commerce = _Commerce();
      final owner = Completer<String?>();
      final pending = Completer<PendingStorePurchase?>();
      final provider = Completer<CommerceState>();
      if (stage == 'owner') storage.owner = owner;
      if (stage == 'pending') purchases.pending = pending;
      if (stage == 'provider') commerce.pending = provider;
      final recovery = KnownPurchaseRecovery(
          authStorage: storage, purchaseStorage: purchases, commerce: commerce);
      final first = recovery.retry();
      expect(identical(first, recovery.retry()), isTrue);
      await tester.pump();
      await tester.pump(Duration(seconds: stage == 'provider' ? 31 : 6));
      await first;
      storage.owner = null;
      purchases.pending = null;
      commerce.pending = null;
      await recovery.retry();
      final successfulCalls = stage == 'provider' ? 2 : 1;
      expect(commerce.syncs, successfulCalls);
      owner.complete('owner');
      pending.complete(purchases.value);
      provider.complete(const CommerceState());
      await tester.pump();
      expect(commerce.syncs, successfulCalls);
      expect(purchases.clears, 0);
      recovery.dispose();
    });
  }
}
