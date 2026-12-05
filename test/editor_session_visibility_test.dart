import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zullo_app/edit_profile_page.dart';
import 'package:zullo_app/services/account_session.dart';
import 'package:zullo_app/services/auth_service.dart';
import 'package:zullo_app/services/profile_images.dart';

class _Auth extends AuthService {
  Completer<Map<String, dynamic>>? load;
  final saving = Completer<void>();
  int saves = 0;
  static const photos = [
    'https://images.test/a.png',
    'https://images.test/b.png'
  ];
  @override
  Future<Map<String, dynamic>> getMyProfile() =>
      load?.future ??
      Future.value({
        'displayName': 'Private name',
        'age': 28,
        'gender': 'Kvinna',
        'bio': 'Private biography',
        'photoUrls': photos,
      });
  @override
  Future<void> saveProfile({
    required String displayName,
    required int age,
    required String gender,
    required String bio,
    required List<String> photoUrls,
    required List<String> interests,
    required String intention,
    required String religion,
    required String workout,
    required String smoking,
    required String pets,
    int? heightCm,
    bool clearHeight = false,
    String? promptKey,
    String? promptAnswer,
    List<Map<String, dynamic>>? conversationPrompts,
    double? lat,
    double? lng,
    String? countryCode,
    String? interestedIn,
    int? matchRadiusKm,
    String? relationshipHistory,
    String? zodiacSign,
    String? alcohol,
    String? cannabis,
    String? childrenCount,
    String? wantChildren,
    String? workStatus,
    String? studyPlace,
    String? studySubject,
    String? workPlace,
    String? jobTitle,
    String? livePlace,
    String? originPlace,
  }) async {
    saves++;
    await saving.future;
  }
}

Future<void> prepareImages(WidgetTester tester) async {
  final image = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(Colors.pink, BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(1, 1);
    picture.dispose();
    return image;
  });
  addTearDown(image!.dispose);
  for (final url in _Auth.photos) {
    final key =
        await ProfileImages.thumbnail(url).obtainKey(ImageConfiguration.empty);
    PaintingBinding.instance.imageCache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
            Future.value(ImageInfo(image: image.clone()))));
  }
}

void main() {
  setUp(AccountSession.reset);
  testWidgets(
      'loaded editor hides private controls immediately after account reset',
      (tester) async {
    await prepareImages(tester);
    await tester
        .pumpWidget(MaterialApp(home: EditProfilePage(authService: _Auth())));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
    AccountSession.reset();
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(find.text('Private name'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('late editor load cannot expose previous profile',
      (tester) async {
    final auth = _Auth()..load = Completer<Map<String, dynamic>>();
    await tester
        .pumpWidget(MaterialApp(home: EditProfilePage(authService: auth)));
    AccountSession.reset();
    auth.load!.complete({'displayName': 'Late private name', 'photoUrls': []});
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Late private name'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('old editor save completion cannot pop a new account route',
      (tester) async {
    await prepareImages(tester);
    final auth = _Auth();
    await tester
        .pumpWidget(MaterialApp(home: EditProfilePage(authService: auth)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Spara'));
    await tester.pump();
    expect(auth.saves, 1);
    final context = tester.element(find.byType(EditProfilePage));
    AccountSession.reset();
    unawaited(Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('New account')))));
    await tester.pumpAndSettle();
    auth.saving.complete();
    await tester.pumpAndSettle();
    expect(find.text('New account'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
