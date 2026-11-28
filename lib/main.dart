import 'services/message_notification_handler.dart';
import 'services/match_notification_handler.dart';
import 'services/matches_refresh_service.dart';
import 'services/notification_startup.dart';
import 'widgets/localized_notification_channel.dart';
import 'l10n/localization.dart';
import 'l10n/app_localizations.dart';
import 'l10n/locale_catalog.dart';
import 'l10n/locale_controller.dart';
import 'theme/zullo_theme.dart';
import 'services/commerce_service.dart';
import 'services/push_token_service.dart';
import 'services/api_config.dart';
import 'services/notification_access.dart';
import 'dart:async';
import 'services/account_session.dart';
import 'package:flutter/material.dart';
import 'register_page.dart';
import 'login_page.dart';
import 'splash_page.dart';
import 'dart:ui';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'services/auth_service.dart';
import 'services/current_chat.dart';
import 'package:app_badge_plus/app_badge_plus.dart';
import 'services/badge_service.dart';
import 'main_navigation.dart';
import 'services/chat_coordinator.dart';
import 'models/chat_open_request.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

OverlayEntry? _activeMessageOverlay;

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

const _messageChannelId = 'messages';
const _messageImportance = Importance.max;

Route<T> _instantRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, __, ___) => page,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
  );
}

void _hideInAppMessageOverlay() {
  _activeMessageOverlay?.remove();
  _activeMessageOverlay = null;
}

class NotificationLaunchData {
  final String userId;
  final String recipientUserId;
  final String displayName;
  final String photoUrl;
  final String messageText;

  const NotificationLaunchData({
    required this.userId,
    required this.recipientUserId,
    required this.displayName,
    required this.photoUrl,
    required this.messageText,
  });
}

Future<NotificationLaunchData?> _resolveMessageLaunch(
    RemoteMessage message) async {
  final request = await MessageNotificationHandler().resolve(message);
  if (request == null) return null;
  return NotificationLaunchData(
    userId: request.userId,
    recipientUserId: message.data['recipientUserId'] as String,
    displayName: request.displayName,
    photoUrl: request.photoUrl,
    messageText: '',
  );
}

Future<void> _openChatFromLaunch(NotificationLaunchData launch) async {
  final generation = AccountSession.generation;
  final canOpen =
      await NotificationAccess.canOpen(launch.userId, launch.recipientUserId);
  if (!AccountSession.isCurrent(generation)) return;

  if (!canOpen) return;

  ChatCoordinator.instance.requestOpenChat(
    ChatOpenRequest(
      userId: launch.userId,
      displayName: launch.displayName,
      photoUrl: launch.photoUrl,
      openChatsListOnExit: true,
      fromNotification: true,
      forceRefreshThread: true,
      previewMessageText: launch.messageText,
      previewMessageAtUtc: DateTime.now().toUtc().toIso8601String(),
    ),
  );

  navigatorKey.currentState?.pushAndRemoveUntil(
    _instantRoute(const MainNavigation(initialIndex: AppTabs.chats)),
    (route) => false,
  );
}

void _showInAppMessageOverlay({
  required NotificationLaunchData launch,
  required String messageText,
}) {
  final overlayState = navigatorKey.currentState?.overlay;
  if (overlayState == null) return;

  _hideInAppMessageOverlay();

  _activeMessageOverlay = OverlayEntry(
    builder: (context) {
      final topPadding = MediaQuery.of(context).padding.top;

      return Positioned(
        top: topPadding + 10,
        left: 14,
        right: 14,
        child: _FloatingMessageBanner(
          photoUrl: launch.photoUrl,
          senderName: launch.displayName,
          messageText:
              messageText.isEmpty ? context.l10n.sentAMessage : messageText,
          onClose: _hideInAppMessageOverlay,
          onOpen: () {
            _hideInAppMessageOverlay();
            _openChatFromLaunch(launch);
          },
        ),
      );
    },
  );

  overlayState.insert(_activeMessageOverlay!);

  Future.delayed(const Duration(seconds: 4), () {
    _hideInAppMessageOverlay();
  });
}

Future<void> _registerNotifications() async {
  try {
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
    await FirebaseMessaging.instance.requestPermission();
    // Subscribe before the first lookup: APNs may not be ready at startup.
    FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
      if (token.isEmpty) return;
      try {
        await AuthService()
            .saveDeviceToken(token)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        debugPrint('Pushregistrering kunde inte uppdateras.');
      }
    });
    final token = await PushTokenService.currentToken();
    if (token != null) {
      try {
        await AuthService()
            .saveDeviceToken(token)
            .timeout(const Duration(seconds: 5));
      } catch (_) {
        // A signed-out user registers again after login.
      }
    }
    try {
      await BadgeService.refreshUnreadBadge()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Refresh again after startup when the backend is reachable.
    }
  } catch (_) {
    debugPrint('Push kunde inte initieras. Appen kan fortfarande användas.');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ApiConfig.validate();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Rendering starts before permission prompts, APNs, token registration or
  // unread-count requests. Push startup runs independently after the first frame.
  runApp(const ZulloApp());
}

class ZulloApp extends StatefulWidget {
  const ZulloApp({super.key});

  @override
  State<ZulloApp> createState() => _ZulloAppState();
}

class _ZulloAppState extends State<ZulloApp> {
  String? _lastOpenedMessageId;
  final Set<String> _seenMatchEvents = {};
  final Set<String> _openedMatchEvents = {};
  StreamSubscription<int>? _sessionSubscription;
  StreamSubscription<RemoteMessage>? _openedMessageSubscription;
  StreamSubscription<RemoteMessage>? _foregroundMessageSubscription;

  @override
  void dispose() {
    _sessionSubscription?.cancel();
    _openedMessageSubscription?.cancel();
    _foregroundMessageSubscription?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _sessionSubscription = AccountSession.changes.listen((_) {
      _hideInAppMessageOverlay();
      _lastOpenedMessageId = null;
      _seenMatchEvents.clear();
      _openedMatchEvents.clear();
      unawaited(flutterLocalNotificationsPlugin
          .cancelAll()
          .catchError((Object _) {}));
      unawaited(AppBadgePlus.updateBadge(0).catchError((Object _) {}));
    });
    unawaited(LocaleController.instance.load());
    _setupNotificationTapHandling();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(NotificationStartup(
        register: _registerNotifications,
        initialMessage: FirebaseMessaging.instance.getInitialMessage,
      ).start());
    });
  }

  Future<bool> _handleMatch(RemoteMessage message, {required bool open}) async {
    if (message.data['type'] != 'match') return false;
    final event = MatchNotificationHandler.eventId(message);
    if (event == null) return true;
    final dedup = open ? _openedMatchEvents : _seenMatchEvents;
    if (!dedup.add(event)) return true;
    // Keep memory bounded while retaining recent delivery deduplication.
    if (dedup.length > 200) dedup.remove(dedup.first);
    final generation = AccountSession.generation;
    final request = await MatchNotificationHandler().resolve(message);
    if (!mounted || request == null || !AccountSession.isCurrent(generation)) {
      return true;
    }
    MatchesRefreshService.instance.requestRefresh();
    CommerceEvents.refreshDiscovery();
    if (open) {
      ChatCoordinator.instance.requestOpenChat(request);
    } else {
      final noticeContext = scaffoldMessengerKey.currentContext;
      if (noticeContext == null || !noticeContext.mounted) return true;
      scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
        content: Text(noticeContext.l10n.youVeMatchedOpenChatsToSayHello),
        action: SnackBarAction(
            label: noticeContext.l10n.show,
            onPressed: () async {
              // A block/account change after the banner appeared revokes opening.
              final fresh = await MatchNotificationHandler().resolve(message);
              if (fresh != null &&
                  mounted &&
                  AccountSession.isCurrent(generation)) {
                ChatCoordinator.instance.requestOpenChat(fresh);
              }
            }),
      ));
    }
    return true;
  }

  Future<bool> _handleSuperLike(RemoteMessage message,
      {required bool open}) async {
    if (message.data['type'] != 'super_like') return false;
    final generation = AccountSession.generation;
    if (!await NotificationAccess.isCurrentRecipient(
            message.data['recipientUserId'] ?? '') ||
        !AccountSession.isCurrent(generation)) {
      return true;
    }
    CommerceEvents.refreshDiscovery();
    void showDiscovery() {
      if (!AccountSession.isCurrent(generation)) return;
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
      CommerceEvents.openDiscovery();
    }

    if (!mounted) return true;
    if (open) {
      showDiscovery();
    } else {
      final noticeContext = scaffoldMessengerKey.currentContext;
      if (noticeContext == null || !noticeContext.mounted) return true;
      scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
          content: Text(noticeContext.l10n.youReceivedASuperlike),
          action: SnackBarAction(
              label: noticeContext.l10n.show, onPressed: showDiscovery)));
    }
    return true;
  }

  Future<void> _setupNotificationTapHandling() async {
    _openedMessageSubscription = FirebaseMessaging.onMessageOpenedApp
        .listen((RemoteMessage message) async {
      if (await _handleMatch(message, open: true)) return;
      if (await _handleSuperLike(message, open: true)) return;
      if (_lastOpenedMessageId == message.messageId) return;
      _lastOpenedMessageId = message.messageId;

      final launch = await _resolveMessageLaunch(message);
      if (!mounted || launch == null) return;

      _openChatFromLaunch(launch);
    });

    _foregroundMessageSubscription =
        FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      if (await _handleMatch(message, open: false)) return;
      if (await _handleSuperLike(message, open: false)) return;
      final generation = AccountSession.generation;
      final launch = await _resolveMessageLaunch(message);
      if (!mounted || launch == null) return;
      // The resolver already checked recipient, relation and trusted profile.
      if (!AccountSession.isCurrent(generation)) return;

      if (CurrentChat.openUserId == launch.userId) {
        return;
      }

      const messageText = ''; // Never render private or spoofed push copy.

      // A slow unread-count request must not hide an arriving message banner.
      unawaited(BadgeService.refreshUnreadBadge()
          .timeout(const Duration(seconds: 5))
          .catchError((Object _) {}));

      if (!AccountSession.isCurrent(generation)) return;
      _showInAppMessageOverlay(
        launch: launch,
        messageText: messageText,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final initialHome = const SplashPage(skipNavigation: false);

    return AnimatedBuilder(
      animation: LocaleController.instance,
      builder: (context, _) => MaterialApp(
        locale: LocaleController.instance.locale,
        supportedLocales: LocaleCatalog.supported,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        localeListResolutionCallback: LocaleCatalog.resolve,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        debugShowCheckedModeBanner: false,
        theme: zulloTheme(),
        builder: (context, child) => LocalizedNotificationChannel(
          notificationLocale: LocaleController.instance.notificationCode,
          onLocaleChanged: (_) => AuthService().syncPushToken(),
          onChange: (name, description) async {
            await flutterLocalNotificationsPlugin
                .resolvePlatformSpecificImplementation<
                    AndroidFlutterLocalNotificationsPlugin>()
                ?.createNotificationChannel(AndroidNotificationChannel(
                  _messageChannelId,
                  name,
                  description: description,
                  importance: _messageImportance,
                ));
          },
          child: child ?? const SizedBox.shrink(),
        ),
        home: initialHome,
      ),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              context.l10n.zullo,
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.findSomeoneWhoSharesYourCultureValuesAndFuture,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Colors.black87),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const RegisterPage(),
                    ),
                  );
                },
                child: Text(context.l10n.createAccount),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const LoginPage(),
                    ),
                  );
                },
                child: Text(context.l10n.logIn),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingMessageBanner extends StatefulWidget {
  final String photoUrl;
  final String senderName;
  final String messageText;
  final VoidCallback onClose;
  final VoidCallback onOpen;

  const _FloatingMessageBanner({
    required this.photoUrl,
    required this.senderName,
    required this.messageText,
    required this.onClose,
    required this.onOpen,
  });

  @override
  State<_FloatingMessageBanner> createState() => _FloatingMessageBannerState();
}

class _FloatingMessageBannerState extends State<_FloatingMessageBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _enterSlideAnimation;
  late final Animation<double> _enterFadeAnimation;
  late final Animation<double> _enterScaleAnimation;

  double _dragOffsetY = 0;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );

    _enterSlideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.14),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    _enterFadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _enterScaleAnimation = Tween<double>(
      begin: 0.992,
      end: 1,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _dismissBanner() async {
    if (_isClosing) return;
    _isClosing = true;

    await _controller.reverse();
    widget.onClose();
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    final nextOffset = _dragOffsetY + details.delta.dy;

    // Bara uppåt eller väldigt lite neråt
    setState(() {
      _dragOffsetY = nextOffset.clamp(-160.0, 16.0);
    });
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final shouldDismiss = _dragOffsetY < -42 || velocity < -420;

    if (shouldDismiss) {
      _dismissBanner();
      return;
    }

    setState(() {
      _dragOffsetY = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dragProgress = (_dragOffsetY.abs() / 120).clamp(0.0, 1.0);
    final dynamicOpacity = 1 - (dragProgress * 0.22);
    final dynamicScale = 1 - (dragProgress * 0.025);

    return FadeTransition(
      opacity: _enterFadeAnimation,
      child: SlideTransition(
        position: _enterSlideAnimation,
        child: ScaleTransition(
          scale: _enterScaleAnimation,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            offset: Offset(0, _dragOffsetY / 220),
            child: AnimatedScale(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              scale: dynamicScale,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: dynamicOpacity,
                child: Material(
                  color: Colors.transparent,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: GestureDetector(
                        onVerticalDragUpdate: _handleVerticalDragUpdate,
                        onVerticalDragEnd: _handleVerticalDragEnd,
                        child: InkWell(
                          onTap: widget.onOpen,
                          borderRadius: BorderRadius.circular(22),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(22),
                                  color: const Color(0xCC101114),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    width: 0.9,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.24),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 11, 12, 11),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(1.8),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Color(0xFFFF5A5F),
                                              Color(0xFFFF7A59),
                                            ],
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFFF5A5F)
                                                  .withValues(alpha: 0.18),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: CircleAvatar(
                                          radius: 21,
                                          backgroundColor:
                                              const Color(0xFF17181A),
                                          backgroundImage: widget
                                                  .photoUrl.isNotEmpty
                                              ? NetworkImage(widget.photoUrl)
                                              : null,
                                          child: widget.photoUrl.isEmpty
                                              ? const Icon(
                                                  Icons.person,
                                                  color: Colors.white70,
                                                  size: 20,
                                                )
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    widget.senderName,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      height: 1.05,
                                                      letterSpacing: 0.05,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 7,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: 0.08),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(
                                                              alpha: 0.09),
                                                      width: 0.8,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    context.l10n.now,
                                                    style: TextStyle(
                                                      color: Colors.white70,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      height: 1,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              widget.messageText,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFFECECEC),
                                                fontSize: 13.2,
                                                fontWeight: FontWeight.w500,
                                                height: 1.15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
