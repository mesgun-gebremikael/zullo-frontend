import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zullo_app/services/account_session.dart';
import 'package:zullo_app/services/auth_storage.dart';
import 'package:zullo_app/services/messages_service.dart';

class DelayedMessageStorage extends AuthStorage {
  final token = Completer<String?>();
  final user = Completer<String?>();
  int tokenReads = 0;
  @override
  Future<String?> getToken() =>
      ++tokenReads == 1 ? token.future : Future.value('recovered-token');
  @override
  Future<String?> getUserId() => user.future;
}

class ReadyMessageStorage extends AuthStorage {
  @override
  Future<String?> getToken() async => 'token';
}

Future<dynamic> request(MessagesService service, String action) =>
    switch (action) {
      'page' => service.getThreadPage('peer'),
      'thread' => service.getThread('peer'),
      'read' => service.markRead('peer'),
      _ => service.sendMessage(
          toUserId: 'peer', text: 'hello', clientMessageId: 'stable-id'),
    };

http.Response response(http.Request r) => http.Response(
    r.url.path.endsWith('/thread-page')
        ? '{"messages":[],"hasMore":false}'
        : r.url.path.endsWith('/thread')
            ? '[]'
            : '{}',
    200);

void main() {
  setUp(AccountSession.reset);
  for (final action in ['page', 'thread', 'send', 'read']) {
    testWidgets(
        '$action storage timeout stops late work and explicit retry succeeds',
        (tester) async {
      final storage = DelayedMessageStorage();
      final calls = <http.Request>[];
      final service =
          MessagesService('http://test', storage, client: MockClient((r) async {
        calls.add(r);
        return response(r);
      }));
      final first = request(service, action);
      final timedOut = expectLater(first, throwsA(isA<TimeoutException>()));
      await tester.pump(const Duration(seconds: 6));
      await timedOut;
      expect(calls, isEmpty);
      storage.token.complete('late-token');
      await tester.pump();
      expect(calls, isEmpty);
      await tester.runAsync(() => request(service, action));
      expect(calls, hasLength(1));
      expect(calls.single.headers['Authorization'], 'Bearer recovered-token');
      if (action == 'send') {
        expect(jsonDecode(calls.single.body), {
          'toUserId': 'peer',
          'text': 'hello',
          'clientMessageId': 'stable-id'
        });
      }
    });
    testWidgets('$action old account waiting on token cannot make a request',
        (tester) async {
      final storage = DelayedMessageStorage();
      var calls = 0;
      final service =
          MessagesService('http://test', storage, client: MockClient((r) async {
        calls++;
        return response(r);
      }));
      final first = request(service, action);
      final stale = expectLater(first, throwsA(isA<SessionChangedException>()));
      AccountSession.reset();
      storage.token.complete('old-token');
      await tester.pump();
      await stale;
      expect(calls, 0);
    });
  }
  for (final action in ['thread', 'read']) {
    testWidgets(
        '$action network stall releases caller and ignores late completion',
        (tester) async {
      final pending = Completer<http.Response>();
      final service = MessagesService('http://test', ReadyMessageStorage(),
          client: MockClient((_) => pending.future));
      final result = request(service, action);
      final timedOut = expectLater(result, throwsA(isA<TimeoutException>()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 16));
      await timedOut;
      pending.complete(http.Response(action == 'thread' ? '[]' : '{}', 200));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('identity storage is bounded and rejects a different account',
      (tester) async {
    final storage = DelayedMessageStorage();
    final service = MessagesService('http://test', storage);
    final first = service.getMeUserId();
    final timedOut = expectLater(first, throwsA(isA<TimeoutException>()));
    await tester.pump(const Duration(seconds: 6));
    await timedOut;
    final later = service.getMeUserId();
    final stale = expectLater(later, throwsA(isA<SessionChangedException>()));
    AccountSession.reset();
    storage.user.complete('new-account');
    await tester.pump();
    await stale;
  });
}
