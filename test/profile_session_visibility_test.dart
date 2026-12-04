import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zullo_app/l10n/app_localizations.dart';
import 'package:zullo_app/models/swipe_profile.dart';
import 'package:zullo_app/profile_page.dart';
import 'package:zullo_app/services/account_session.dart';
import 'package:zullo_app/services/relation_changes.dart';
import 'package:zullo_app/widgets/profile_gallery.dart';

void main() {
  final image = MemoryImage(base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='));
  SwipeProfile profile() => SwipeProfile.fromJson({
        'userId': 'peer',
        'displayName': 'Private name',
        'age': 24,
        'photoUrls': ['private-photo'],
        'livePlace': 'Private city',
        'distanceKm': 12.0,
      });

  testWidgets('account reset hides mounted full profile without parent rebuild',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: ProfilePage(profile: profile(), imageProvider: (_) => image)));
    await tester.pumpAndSettle();
    expect(find.text('Private name, 24'), findsOneWidget);
    expect(find.byType(ProfileGallery), findsOneWidget);
    AccountSession.reset();
    await tester.pump();
    expect(find.text('Private name, 24'), findsNothing);
    expect(find.textContaining('Private city'), findsNothing);
    expect(find.byType(ProfileGallery), findsNothing);
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    AccountSession.reset();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('covered profile cannot return after session changes',
      (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        home: ProfilePage(profile: profile(), imageProvider: (_) => image)));
    await tester.pumpAndSettle();
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Another screen'))));
    await tester.pumpAndSettle();
    AccountSession.reset();
    await tester.pump();
    expect(find.text('Another screen'), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileGallery), findsNothing);
    expect(find.text('Private name, 24'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('blocking a covered profile removes only that profile route',
      (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator, home: const Scaffold(body: Text('Home'))));
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) =>
            ProfilePage(profile: profile(), imageProvider: (_) => image)));
    await tester.pumpAndSettle();
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Safety screen'))));
    await tester.pumpAndSettle();
    RelationChanges.notify('peer');
    await tester.pumpAndSettle();
    expect(find.text('Safety screen'), findsOneWidget);
    expect(find.byType(ProfilePage, skipOffstage: false), findsNothing);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final language in ['en', 'ar']) {
    testWidgets('$language gallery controls use app language and remain usable',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
              body: ProfileGallery(
                  photos: const ['first', 'second'],
                  imageProvider: (_) => image))));
      await tester.pumpAndSettle();
      final strings =
          AppLocalizations.of(tester.element(find.byType(ProfileGallery)));
      expect(find.byTooltip(strings.nextPhoto), findsOneWidget);
      expect(find.byTooltip('Nästa bild'), findsNothing);
      await tester.tap(find.byTooltip(strings.nextPhoto));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.byTooltip(strings.previousPhoto), findsOneWidget);
      expect(find.byTooltip('Föregående bild'), findsNothing);
      await tester.tap(find.byTooltip(strings.previousPhoto));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$language distance label is localized and city stays authored',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
          locale: Locale(language),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ProfilePage(profile: profile(), imageProvider: (_) => image)));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(ProfilePage));
      final strings = AppLocalizations.of(context);
      expect(find.text('Private city · ${strings.value0Km('12')}'),
          findsOneWidget);
      expect(find.textContaining('km bort'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
