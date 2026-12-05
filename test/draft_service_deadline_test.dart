import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zullo_app/services/auth_storage.dart';
import 'package:zullo_app/services/onboarding_draft_service.dart';

class DelayedDraftStorage extends AuthStorage {
  Completer<String?>? pending = Completer<String?>();
  @override
  Future<String?> getToken() => pending?.future ?? Future.value('token');
}

void main() {
  for (final save in [false, true]) {
    testWidgets('draft storage stall allows retry without late HTTP save=$save',
        (tester) async {
      var calls = 0;
      final storage = DelayedDraftStorage();
      final original = storage.pending!;
      final service = OnboardingDraftService(
          storage: storage,
          client: MockClient((r) async {
            calls++;
            return http.Response('{"revision":1,"step":0,"data":{}}', 200);
          }));
      Future<DraftSnapshot?> request() =>
          save ? service.save(0, 0, {}) : service.load();
      final first = expectLater(request(), throwsA(isA<TimeoutException>()));
      await tester.pump(const Duration(seconds: 6));
      await first;
      original.complete('late-token');
      await tester.pump();
      expect(calls, 0);
      storage.pending = null;
      final restored = await tester.runAsync(request);
      expect(restored?.revision, 1);
      expect(calls, 1);
      service.close();
    });
  }
  test('draft revision captures nested answers before credentials finish',
      () async {
    final storage = DelayedDraftStorage();
    Map<String, dynamic>? sent;
    final service = OnboardingDraftService(
        storage: storage,
        client: MockClient((r) async {
          sent = jsonDecode(r.body) as Map<String, dynamic>;
          return http.Response('{"revision":3,"step":4,"data":{}}', 200);
        }));
    final answers = <String, dynamic>{
      'displayName': 'First',
      'photoUrls': ['first'],
      'conversationPrompts': [
        {'key': 'question', 'answer': 'Original'}
      ]
    };
    final saving = service.save(2, 4, answers);
    answers['displayName'] = 'Second';
    (answers['photoUrls'] as List).add('second');
    ((answers['conversationPrompts'] as List).first as Map)['answer'] =
        'Changed';
    storage.pending!.complete('token');
    await saving;
    expect(sent, {
      'revision': 2,
      'step': 4,
      'data': {
        'displayName': 'First',
        'photoUrls': ['first'],
        'conversationPrompts': [
          {'key': 'question', 'answer': 'Original'}
        ]
      }
    });
    service.close();
  });
}
