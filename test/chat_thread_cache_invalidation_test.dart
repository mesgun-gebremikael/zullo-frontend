import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:zullo_app/services/chat_thread_cache_service.dart';

void main() {
  setUp(ChatThreadCacheService.clearAll);
  tearDown(ChatThreadCacheService.clearAll);

  test(
      'revoked thread starts fresh history while the obsolete request remains pending',
      () async {
    final old = Completer<List<dynamic>>();
    final fresh = Completer<List<dynamic>>();
    var oldCalls = 0, freshCalls = 0;
    final original = ChatThreadCacheService.loadOnce('peer', () {
      oldCalls++;
      return old.future;
    });
    await Future<void>.delayed(Duration.zero);
    expect(oldCalls, 1);
    ChatThreadCacheService.setThread('peer', [
      {'text': 'old history'}
    ]);
    ChatThreadCacheService.clearThread('peer');
    expect(ChatThreadCacheService.getThread('peer'), isNull);
    final replacement = ChatThreadCacheService.loadOnce('peer', () {
      freshCalls++;
      return fresh.future;
    });
    await Future<void>.delayed(Duration.zero);
    expect(freshCalls, 1);
    expect(identical(original, replacement), isFalse);
    // Completing old work must not evict the replacement's single-flight entry.
    old.complete([]);
    await original;
    final joined = ChatThreadCacheService.loadOnce(
        'peer', () async => throw StateError('duplicate replacement'));
    expect(identical(joined, replacement), isTrue);
    fresh.complete([
      {'text': 'new history'}
    ]);
    expect((await joined).single['text'], 'new history');
  });

  test('clearing one peer preserves another peer in-flight request', () async {
    final pending = Completer<List<dynamic>>();
    final unrelated =
        ChatThreadCacheService.loadOnce('unrelated', () => pending.future);
    await Future<void>.delayed(Duration.zero);
    ChatThreadCacheService.clearThread('peer');
    final joined = ChatThreadCacheService.loadOnce(
        'unrelated', () async => throw StateError('unnecessary request'));
    expect(identical(joined, unrelated), isTrue);
    pending.complete([]);
    await joined;
  });
}
