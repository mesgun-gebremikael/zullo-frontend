import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zullo_app/services/account_session.dart';
import 'package:zullo_app/services/auth_storage.dart';
import 'package:zullo_app/services/photo_service.dart';

class _Storage extends AuthStorage {
  final pending = Completer<String?>();
  int reads = 0;
  @override
  Future<String?> getToken() =>
      ++reads == 1 ? pending.future : Future.value('token');
}

void main() {
  setUp(AccountSession.reset);
  for (final upload in [false, true]) {
    testWidgets(
        'photo token deadline rejects late work and explicit retry upload=$upload',
        (tester) async {
      final storage = _Storage();
      final calls = <http.Request>[];
      final photos = PhotoService(
          storage: storage,
          client: MockClient((r) async {
            calls.add(r);
            return http.Response(
                upload
                    ? '{"state":"ready","url":"https://res.cloudinary.com/test/photo.jpg"}'
                    : '{"available":true}',
                200);
          }));
      Future<Object> request() async => upload
          ? await photos.uploadBytes(List.filled(20, 1),
              operationId: 'same-operation')
          : await photos.available();
      final rejected =
          expectLater(request(), throwsA(isA<PhotoUploadException>()));
      await tester.pump(const Duration(seconds: 6));
      await rejected;
      storage.pending.complete('late-token');
      await tester.pump(const Duration(seconds: 3));
      expect(calls, isEmpty);
      expect(storage.reads,
          1); // No upload retry was scheduled for a storage timeout.
      final value = await tester.runAsync(request);
      expect(calls, hasLength(1));
      expect(
          value, upload ? 'https://res.cloudinary.com/test/photo.jpg' : true);
      if (upload) expect(calls.single.url.path, '/me/photos/same-operation');
    });
  }
}
