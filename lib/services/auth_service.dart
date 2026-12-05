import 'push_installation_binding.dart';
import '../l10n/locale_controller.dart';
import '../models/email_address_validation.dart';
import 'onboarding_draft_service.dart';
import '../models/received_likes_summary.dart';
import 'commerce_service.dart';
import 'relation_changes.dart';
import 'api_config.dart';
import 'push_token_service.dart';
import 'matches_cache_service.dart';
import '../onboarding/onboarding_data.dart';
import 'dart:async';
import 'account_session.dart';
import 'session_http_client.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'auth_storage.dart';
import '../models/swipe_profile.dart';

class ProfileSessionExpiredException implements Exception {
  @override
  String toString() => 'Din session har gått ut. Logga in igen.';
}

class AuthRateLimitException implements Exception {
  final int retryAfterSeconds;
  AuthRateLimitException(this.retryAfterSeconds);

  @override
  String toString() =>
      'För många försök. Vänta $retryAfterSeconds sekunder och försök igen.';
}

class AuthRequestException implements Exception {
  final String message;
  AuthRequestException(this.message);
  @override
  String toString() => message;
}

class EmailVerificationChallenge {
  final String id, email;
  final DateTime expiresAtUtc, nextSendAtUtc;
  const EmailVerificationChallenge(
      {required this.id,
      required this.email,
      required this.expiresAtUtc,
      required this.nextSendAtUtc});
  factory EmailVerificationChallenge.fromJson(Map<String, dynamic> value) =>
      EmailVerificationChallenge(
          id: value['challengeId'] as String,
          email: value['email'] as String,
          expiresAtUtc: DateTime.parse(value['expiresAtUtc'] as String).toUtc(),
          nextSendAtUtc:
              DateTime.parse(value['nextSendAtUtc'] as String).toUtc());
}

class EmailVerificationRequired implements Exception {
  final EmailVerificationChallenge challenge;
  const EmailVerificationRequired(this.challenge);
}

class EmailDomainTypoException extends AuthRequestException {
  final String suggestion;
  EmailDomainTypoException(this.suggestion)
      : super('Kontrollera domänen i din e-postadress.');
}

class AuthService {
  static final String baseApiUrl = ApiConfig.baseUrl;
  static final String baseAuthUrl = '$baseApiUrl/api/auth';

  final AuthStorage _storage;
  final PushInstallationBinding _pushInstallation;
  static final http.Client _sharedTransport = http.Client();
  final http.Client _transport;
  int _generation = AccountSession.generation;
  late final http.Client _client =
      SessionHttpClient(_transport, generation: () => _generation);
  final Future<String?> Function() _pushTokenLoader;
  AuthService(
      {http.Client? client,
      AuthStorage? storage,
      PushInstallationBinding? pushInstallation,
      Future<String?> Function()? pushTokenLoader})
      : _storage = storage ?? AuthStorage(),
        _pushInstallation = pushInstallation ?? PushInstallationBinding(),
        _transport = client ?? _sharedTransport,
        _pushTokenLoader = pushTokenLoader ?? PushTokenService.currentToken;

  Future<String?> _readSessionToken() async {
    // A sign-in may reuse this service while secure storage is awaiting. Bind
    // token retrieval to the original account, not the service's later epoch.
    final generation = _generation;
    AccountSession.check(generation);
    final token = await _storage.getToken().timeout(const Duration(seconds: 5));
    AccountSession.check(generation);
    return token;
  }

  OnboardingDraftService get onboardingDrafts =>
      OnboardingDraftService(client: _transport, storage: _storage);

  Future<void> _acceptAuth(http.Response response) async {
    final decoded = jsonDecode(response.body);
    final token = (decoded['token'] ?? '').toString();
    final userId = (decoded['userId'] ?? '').toString();
    if (token.isEmpty || userId.isEmpty) {
      throw StateError('Authentication response is missing token or userId');
    }
    await _storage.saveAuth(token: token, userId: userId);
    _generation = AccountSession.generation;
    unawaited(syncPushToken());
  }

  /// Best effort after both sign-in paths and resume. Never delays navigation.
  Future<void> syncPushToken() async {
    final generation = _generation;
    try {
      AccountSession.check(generation);
      final token =
          await _pushTokenLoader().timeout(const Duration(seconds: 5));
      AccountSession.check(generation);
      if (token != null && token.isNotEmpty) {
        await saveDeviceToken(token).timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Token refresh and app resume retry without blocking authentication.
    }
  }

  void _checkRateLimit(http.Response response) {
    if (response.statusCode == 429) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '') ?? 60;
      throw AuthRateLimitException(seconds.clamp(1, 3600).toInt());
    }
  }

  void _validateEmail(String email, {bool suggest = false}) {
    if (!EmailAddressValidation.isValid(email)) {
      throw AuthRequestException('Ange en giltig e-postadress.');
    }
    final suggestion = EmailAddressValidation.suggestedAddress(email);
    if (suggest && suggestion != null) {
      throw EmailDomainTypoException(suggestion);
    }
  }

  void _verificationPending(http.Response response) {
    if (response.statusCode == 202) {
      throw EmailVerificationRequired(EmailVerificationChallenge.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>));
    }
  }

  Never _authFailure(http.Response response) {
    String code = '';
    try {
      code = (jsonDecode(response.body)['code'] ?? '').toString();
    } catch (_) {/* generic public message below */}
    if (code == 'email_domain_typo') {
      final suggestion = jsonDecode(response.body)['suggestion'];
      if (suggestion is String) throw EmailDomainTypoException(suggestion);
    }
    if (code == 'email_in_use' ||
        response.body.contains('User already exists')) {
      throw AuthRequestException(
          'E-postadressen används redan. Logga in i stället.');
    }
    if (code == 'verification_unavailable' ||
        code == 'verification_delivery_failed') {
      throw AuthRequestException(
          'E-postverifiering är inte tillgänglig just nu. Försök igen senare.');
    }
    if (code == 'verification_invalid') {
      throw AuthRequestException(
          'Koden är felaktig eller har gått ut. Begär en ny kod.');
    }
    throw AuthRequestException(
        'Kunde inte bekräfta e-postadressen. Försök igen.');
  }

  // ---------- AUTH ----------

  Future<void> login({
    required String email,
    required String password,
  }) async {
    _validateEmail(email);
    final generation = AccountSession.generation;
    final url = Uri.parse('$baseAuthUrl/login');

    final response = await _transport
        .post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(const Duration(seconds: 90));

    AccountSession.check(generation);
    _checkRateLimit(response);
    _verificationPending(response);
    if (response.statusCode == 200) {
      await _acceptAuth(response);

      return;
    }

    throw AuthRequestException('Fel e-postadress eller lösenord.');
  }

  Future<void> registerAndLogin(
      {String name = '',
      required String email,
      required String password}) async {
    final response =
        await _register(name: name, email: email, password: password);
    _verificationPending(response);
    await _acceptAuth(response);
  }

  Future<void> register(
      {required String name,
      required String email,
      required String password}) async {
    final response =
        await _register(name: name, email: email, password: password);
    _verificationPending(response);
  }

  Future<http.Response> _register({
    required String name,
    required String email,
    required String password,
  }) async {
    _validateEmail(email, suggest: true);
    final generation = _generation;
    await LocaleController.instance.load();
    AccountSession.check(generation);
    final locale = LocaleController.instance.resolvedCode;
    final url = Uri.parse('$baseAuthUrl/register');

    final response = await _client
        .post(
          url,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            if (name.trim().isNotEmpty) 'name': name,
            'email': email,
            'password': password,
            'locale': locale,
          }),
        )
        .timeout(const Duration(seconds: 90));

    _checkRateLimit(response);
    if (response.statusCode == 200 ||
        response.statusCode == 201 ||
        response.statusCode == 202) {
      return response;
    }

    _authFailure(response);
  }

  Future<void> verifyEmail(
      EmailVerificationChallenge challenge, String code) async {
    final generation = AccountSession.generation;
    final response = await _transport
        .post(Uri.parse('$baseAuthUrl/verify-email'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'challengeId': challenge.id, 'code': code}))
        .timeout(const Duration(seconds: 30));
    AccountSession.check(generation);
    _checkRateLimit(response);
    if (response.statusCode != 200) _authFailure(response);
    await _acceptAuth(response);
  }

  Future<EmailVerificationChallenge> resendVerification(
      EmailVerificationChallenge challenge) async {
    final generation = AccountSession.generation;
    await LocaleController.instance.load();
    AccountSession.check(generation);
    final locale = LocaleController.instance.resolvedCode;
    final response = await _transport
        .post(Uri.parse('$baseAuthUrl/resend-verification'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'challengeId': challenge.id, 'locale': locale}))
        .timeout(const Duration(seconds: 30));
    AccountSession.check(generation);
    _checkRateLimit(response);
    if (response.statusCode != 202) _authFailure(response);
    return EmailVerificationChallenge.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<void> logout() async {
    AccountSession.check(_generation);
    final generation = AccountSession.generation;
    // Reserve intent order before any await; a later account's claim must always
    // have a higher version even if this logout's storage/network work is slow.
    final unlink = _pushInstallation.reserve();
    final authToken = await _readSessionToken();
    AccountSession.check(generation);
    // Invalidate local work before waiting for the network. Only the old JWT is used.
    await _storage.clearAuth();
    if (authToken != null && authToken.isNotEmpty) {
      unawaited(_clearDeviceToken(authToken, unlink));
    }
  }

  Future<void> _clearDeviceToken(
      String oldToken, Future<PushInstallationReservation> reservation) async {
    try {
      final metadata = await reservation;
      await _transport
          .post(
            Uri.parse('$baseApiUrl/me/device-token/clear'),
            headers: {
              'Authorization': 'Bearer $oldToken',
              'Content-Type': 'application/json'
            },
            body: jsonEncode(metadata.toJson()),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Local logout remains complete even when offline.
    }
  }

  // ---------- PROFILE CHECK ----------

  Future<bool> hasProfile() async {
    final token = await _readSessionToken();

    final res = await _client.get(
      Uri.parse('$baseApiUrl/me/profile'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 30));

    if (res.statusCode == 200) return true;
    if (res.statusCode == 404) return false;
    if (res.statusCode == 401) throw ProfileSessionExpiredException();
    throw Exception('Kunde inte kontrollera profilen. Försök igen.');
  }

  Future<Map<String, dynamic>> getMyProfile() async {
    final token = await _readSessionToken();

    final res = await _client.get(
      Uri.parse('$baseApiUrl/me/profile'),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 30));

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      return decoded;
    }

    throw Exception('Get my profile failed: ${res.statusCode} ${res.body}');
  }

  // ---------- SWIPE FEED ----------

  Future<Map<String, dynamic>> discoverySettings(
      {Map<String, dynamic>? update}) async {
    final encodedUpdate = update == null ? null : jsonEncode(update);
    final token = await _readSessionToken().timeout(const Duration(seconds: 5));
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json'
    };
    final url = Uri.parse('$baseApiUrl/me/discovery-settings');
    final response = await (update == null
            ? _client.get(url, headers: headers)
            : _client.patch(url, headers: headers, body: encodedUpdate))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Kunde inte läsa eller spara upptäcktsvalen.');
    }
    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  Future<SwipeProfile> getMatchedProfile(String userId) async {
    final revision = RelationChanges.revision;
    final token = await _readSessionToken().timeout(const Duration(seconds: 5));
    final response = await _client.get(
        Uri.parse('$baseApiUrl/profiles/${Uri.encodeComponent(userId)}'),
        headers: {
          'Authorization': 'Bearer $token'
        }).timeout(const Duration(seconds: 20));
    if (revision != RelationChanges.revision) {
      throw StateError('Relation changed');
    }
    if (response.statusCode != 200) {
      throw Exception('Profilen är inte tillgänglig.');
    }
    return SwipeProfile.fromJson(
        Map<String, dynamic>.from(jsonDecode(response.body) as Map));
  }

  Future<Map<String, dynamic>> getSwipeFeed({
    int minAge = 18,
    int maxAge = 99,
  }) async {
    final token = await _readSessionToken();

    final response = await _client.get(
      Uri.parse(
        '$baseApiUrl/swipe/feed?minAge=$minAge&maxAge=$maxAge',
      ),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 30));

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);

      final radiusKm = (decoded['radiusKm'] ?? 50) as num;

      final List profilesJson = (decoded['profiles'] ?? []) as List;

      final profiles =
          profilesJson.map((j) => SwipeProfile.fromJson(j)).toList();

      return {
        'radiusKm': radiusKm.toDouble(),
        'isPaused': decoded['isPaused'] == true,
        'profiles': profiles,
      };
    }

    if (response.statusCode == 204) {
      return {
        'radiusKm': 50.0,
        'profiles': <SwipeProfile>[],
      };
    }

    throw Exception(
        'Failed to load swipe feed: ${response.statusCode} ${response.body}');
  }

  // ---------- LIKE / SKIP ----------

  Future<bool> like(String targetUserId, {bool superLike = false}) async {
    final generation = AccountSession.generation;
    final token = await _readSessionToken();
    AccountSession.check(generation);

    final res = await _client
        .post(
          Uri.parse('$baseApiUrl/swipe/like'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode(
              {'targetUserId': targetUserId, if (superLike) 'superLike': true}),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return decoded['matched'] == true;
    }

    if (res.statusCode == 429 || res.statusCode == 402) {
      throw CommerceException(
          res.statusCode,
          res.statusCode == 402
              ? 'Du har inga Superlikes kvar.'
              : 'Du har nått din like-gräns.');
    }

    throw Exception('Like failed: ${res.statusCode} ${res.body}');
  }

  Future<void> skip(String targetUserId) async {
    final generation = AccountSession.generation;
    final token = await _readSessionToken();
    AccountSession.check(generation);

    final res = await _client
        .post(
          Uri.parse('$baseApiUrl/swipe/skip'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({'targetUserId': targetUserId}),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode != 200) {
      throw Exception('Skip failed: ${res.statusCode} ${res.body}');
    }
  }

  // ---------- MATCHES ----------

  Future<List<dynamic>> getMatches() async {
    AccountSession.check(_generation);
    return MatchesCacheService.loadMatches(_generation, () async {
      final revision = RelationChanges.revision;
      final url = Uri.parse('$baseApiUrl/matches');
      final token = await _readSessionToken();

      final res = await _client.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 15));

      if (revision != RelationChanges.revision) {
        throw StateError('Relation changed during refresh');
      }
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        return (decoded as List).cast<dynamic>();
      }

      throw Exception('Matches failed: ${res.statusCode}');
    });
  }

  Future<ReceivedLikesSummary> getReceivedLikesSummary() async {
    AccountSession.check(_generation);
    final revision = RelationChanges.revision;
    final token = await _readSessionToken();
    final response = await _client
        .get(Uri.parse('$baseApiUrl/likes/received/summary'), headers: {
      if (token != null) 'Authorization': 'Bearer $token',
    }).timeout(const Duration(seconds: 15));
    AccountSession.check(_generation);
    if (revision != RelationChanges.revision) {
      throw StateError('Relation changed during refresh');
    }
    if (response.statusCode != 200) {
      throw StateError('Could not load received likes summary');
    }
    return ReceivedLikesSummary.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>);
  }

  Future<List<dynamic>> getLikesReceived() async {
    AccountSession.check(_generation);
    return MatchesCacheService.loadLikes(_generation, () async {
      final revision = RelationChanges.revision;
      final url = Uri.parse('$baseApiUrl/likes/received');
      final token = await _readSessionToken();

      final res = await _client.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 15));

      if (revision != RelationChanges.revision) {
        throw StateError('Relation changed during refresh');
      }
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        return (decoded as List).cast<dynamic>();
      }

      throw Exception('Likes received failed: ${res.statusCode}');
    });
  }

//-------------------------------------------------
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
    final body = {
      'displayName': displayName,
      'age': age,
      'gender': gender,
      'bio': bio,
      if (promptKey != null) 'promptKey': promptKey,
      if (promptAnswer != null) 'promptAnswer': promptAnswer,
      if (conversationPrompts != null)
        'conversationPrompts': conversationPrompts,
      'photoUrls': photoUrls,
      'interests': interests,
      'intention': intention,
      'religion': religion,
      'workout': workout,
      'smoking': smoking,
      'pets': pets,
      if (heightCm != null || clearHeight) 'heightCm': heightCm,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (countryCode != null) 'countryCode': countryCode,
      if (interestedIn != null) 'interestedIn': interestedIn,
      if (matchRadiusKm != null) 'matchRadiusKm': matchRadiusKm,
      if (relationshipHistory != null)
        'relationshipHistory': relationshipHistory,
      if (zodiacSign != null) 'zodiacSign': zodiacSign,
      if (alcohol != null) 'alcohol': alcohol,
      if (cannabis != null) 'cannabis': cannabis,
      if (childrenCount != null) 'childrenCount': childrenCount,
      if (wantChildren != null) 'wantChildren': wantChildren,
      if (workStatus != null) 'workStatus': workStatus,
      if (studyPlace != null) 'studyPlace': studyPlace,
      if (studySubject != null) 'studySubject': studySubject,
      if (workPlace != null) 'workPlace': workPlace,
      if (jobTitle != null) 'jobTitle': jobTitle,
      if (livePlace != null) 'livePlace': livePlace,
      if (originPlace != null) 'originPlace': originPlace,
    };

    await _saveProfileBody(body);
  }

  Future<void> saveOnboardingProfile(OnboardingData data, {DateTime? today}) =>
      _saveProfileBody(data.toProfileUpdate(today: today));

  Future<void> _saveProfileBody(Map<String, dynamic> body) async {
    // Capture the submitted form before secure storage yields. Callers may keep
    // editing their lists while authentication or the network is pending.
    final encodedBody = jsonEncode(body);
    final token = await _readSessionToken();
    if (token == null || token.isEmpty) throw StateError('Logga in igen.');
    final url = Uri.parse('$baseApiUrl/me/profile');
    final res = await _client
        .post(
          url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: encodedBody,
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode == 200 || res.statusCode == 201) return;

    throw Exception('Save profile failed: ${res.statusCode} ${res.body}');
  }

  Future<void> reportUser({
    required String reportedUserId,
    required String reason,
  }) async {
    final token = await _readSessionToken();

    final res = await _client
        .post(
          Uri.parse('$baseApiUrl/reports'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'reportedUserId': reportedUserId,
            'reason': reason,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode != 200) {
      throw Exception('Report failed: ${res.statusCode} ${res.body}');
    }
  }

  Future<int> updateRadius(int km) async {
    final token = await _readSessionToken();

    final res = await _client
        .post(
          Uri.parse('$baseApiUrl/me/radius'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'matchRadiusKm': km,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      return (decoded['matchRadiusKm'] ?? km) as int;
    }

    throw Exception('Update radius failed: ${res.statusCode} ${res.body}');
  }

  Future<Map<String, dynamic>> getMyAccount() async {
    final token = await _readSessionToken();
    final res = await _client.get(Uri.parse('$baseApiUrl/me/account'),
        headers: {
          'Authorization': 'Bearer $token'
        }).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('Kunde inte hämta kontot.');
    return Map<String, dynamic>.from(jsonDecode(res.body) as Map);
  }

  Future<void> updateFilterProfile({
    required String intention,
    required String religion,
    int? matchRadiusKm,
    String? interestedIn,
  }) async {
    final token = await _readSessionToken();
    final res = await _client
        .patch(
          Uri.parse('$baseApiUrl/me/profile'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'intention': intention,
            'religion': religion,
            if (interestedIn != null) 'interestedIn': interestedIn,
            if (matchRadiusKm != null) 'matchRadiusKm': matchRadiusKm,
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw Exception(
          'Update filter profile failed: ${res.statusCode} ${res.body}');
    }
  }

  Future<bool> canOpenChat(String otherUserId) async {
    final token = await _readSessionToken();
    if (token == null || token.isEmpty) {
      return false;
    }

    final url = Uri.parse(
        '$baseApiUrl/messages/thread-page?otherUserId=$otherUserId&take=1');

    try {
      final res = await _client.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 30));

      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveDeviceToken(String token) async {
    final generation = _generation;
    AccountSession.check(generation);
    final trimmedToken = token.trim();
    if (trimmedToken.isEmpty) throw StateError('Device token is empty');
    // Reserve first, so delayed credentials or HTTP cannot reverse account order.
    final reservation = _pushInstallation.reserve();
    // Persisted manual choice must be known before publishing notification copy.
    await LocaleController.instance.load();
    AccountSession.check(generation);
    final locale = LocaleController.instance.notificationCode;
    final authToken = await _readSessionToken();
    AccountSession.check(generation);
    if (authToken == null || authToken.isEmpty) {
      throw StateError('No account for push registration');
    }
    final metadata = await reservation;
    AccountSession.check(generation);
    final response = await _client
        .post(
          Uri.parse('$baseApiUrl/me/device-token'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $authToken'
          },
          body: jsonEncode(
              {'token': trimmedToken, 'locale': locale, ...metadata.toJson()}),
        )
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      // Never include credential-bearing payloads or provider response bodies.
      throw StateError('Push registration could not be confirmed');
    }
  }
}
