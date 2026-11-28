import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zullo_app/l10n/app_localizations.dart';
import 'package:zullo_app/l10n/localization.dart';
import 'package:zullo_app/premium_page.dart';
import 'package:zullo_app/services/auth_storage.dart';
import 'package:zullo_app/services/commerce_service.dart';

class _RejectedBoost extends CommerceClient {
  @override
  Future<CommerceState> state() async => const CommerceState(boosts: 1);
  @override
  Future<CommerceState> boost() async => throw const CommerceException(503,
      'Internal upstream billing diagnostic: Kundens saldo kunde inte läsas.');
}

void main() {
  testWidgets(
      'all app locales safely localize unknown errors without changing user text',
      (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      late AppLocalizations strings;
      late String unknown, mapped, authored;
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(builder: (context) {
          strings = context.l10n;
          unknown = context.tr('Raw backend diagnostic, SQL 42P01',
              fallback: strings.yourRequestCouldNotBeConfirmedTryAgain);
          mapped = context.tr('Avbryt',
              fallback: strings.yourRequestCouldNotBeConfirmedTryAgain);
          authored = context.tr('Mi texto personal sin traducción automática');
          return const SizedBox();
        }),
      ));
      await tester.pumpAndSettle();
      expect(unknown, strings.yourRequestCouldNotBeConfirmedTryAgain,
          reason: locale.toLanguageTag());
      expect(mapped, strings.cancel, reason: locale.toLanguageTag());
      for (final source in [
        'Nätverksfel: SQL secret',
        'Kunde inte blockera: upstream password',
        'Kunde inte rapportera: raw body',
        'Kunde inte skicka: HttpException'
      ]) {
        final context = tester.element(find.byType(Builder).last);
        expect(
            context.tr(source,
                fallback: strings.yourRequestCouldNotBeConfirmedTryAgain),
            strings.yourRequestCouldNotBeConfirmedTryAgain);
      }
      expect(authored, 'Mi texto personal sin traducción automática');
    }
  });

  testWidgets(
      'Spanish payment page never displays unrecognized server-language diagnostics',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthStorage().clearAuth();
    await AuthStorage().saveAuth(token: 'token', userId: 'account');
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final commerce = _RejectedBoost();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: PremiumPage(commerce: commerce),
    ));
    await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PremiumPage));
    final strings = context.l10n;
    await tester.ensureVisible(find.text(strings.activateBoost30Minutes));
    await tester.tap(find.text(strings.activateBoost30Minutes));
    await tester.pumpAndSettle();
    expect(find.text(strings.yourRequestCouldNotBeConfirmedTryAgain),
        findsOneWidget);
    expect(find.textContaining('Internal upstream'), findsNothing);
    expect(find.textContaining('Kundens saldo'), findsNothing);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('de'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: PremiumPage(commerce: commerce),
    ));
    await tester.pumpAndSettle();
    final german = tester.element(find.byType(PremiumPage)).l10n;
    expect(find.text(german.yourRequestCouldNotBeConfirmedTryAgain),
        findsOneWidget);
    expect(find.text(strings.yourRequestCouldNotBeConfirmedTryAgain),
        findsNothing);
  });
}
