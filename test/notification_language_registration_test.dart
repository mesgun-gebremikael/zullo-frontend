import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zullo_app/l10n/locale_controller.dart';
import 'package:zullo_app/services/auth_service.dart';
import 'package:zullo_app/services/auth_storage.dart';

class LanguageStorage extends AuthStorage {
  @override
  Future<String?> getToken() async => 'account-token';
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await LocaleController.instance.load();
    await LocaleController.instance.select(null);
  });
  tearDown(() {
    binding.platformDispatcher.clearLocalesTestValue();
  });
  for (final (phone, selected, expected) in [
    (const Locale('es'), null, 'system'),
    (const Locale('es'), const Locale('de'), 'de'),
    (const Locale('xx'), null, 'system'),
    (const Locale('zh', 'TW'), null, 'system'),
  ]) {
    test('push registration uses resolved language $phone $selected', () async {
      binding.platformDispatcher.localesTestValue = [phone];
      await LocaleController.instance.select(selected);
      final registrations = <Map<String, dynamic>>[];
      final auth = AuthService(
          storage: LanguageStorage(),
          client: MockClient((r) async {
            registrations.add(jsonDecode(r.body) as Map<String, dynamic>);
            return http.Response(
                '{}', r.url.path.endsWith('/register') ? 400 : 200);
          }));
      await auth.saveDeviceToken('device-token');
      expect(registrations.single['locale'], expected);
      expect(
          LocaleController.instance.resolvedCode,
          selected?.languageCode ??
              (phone.languageCode == 'xx'
                  ? 'en'
                  : phone.languageCode == 'zh'
                      ? 'zh_Hant'
                      : phone.languageCode));
      expect(registrations.single['token'], 'device-token');
      await expectLater(
          auth.register(
              name: '', email: 'person@example.test', password: 'password123'),
          throwsA(isA<AuthRequestException>()));
      expect(
          registrations.last['locale'], LocaleController.instance.resolvedCode);
      expect(registrations.last['email'], 'person@example.test');
    });
  }
}
