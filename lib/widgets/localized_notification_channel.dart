import 'dart:async';
import 'package:flutter/widgets.dart';
import '../l10n/app_localizations.dart';

/// Keeps native notification-channel labels aligned with the displayed language.
///
/// This transparent wrapper only supplies localized labels. The caller retains
/// ownership of channel identity, importance, platform checks and permissions.
class LocalizedNotificationChannel extends StatefulWidget {
  const LocalizedNotificationChannel({
    super.key,
    required this.child,
    required this.onChange,
    this.onLocaleChanged,
    this.notificationLocale,
  });

  final Widget child;
  final String? notificationLocale;
  final Future<void> Function(String name, String description) onChange;
  final Future<void> Function(String locale)? onLocaleChanged;

  @override
  State<LocalizedNotificationChannel> createState() =>
      _LocalizedNotificationChannelState();
}

class _LocalizedNotificationChannelState
    extends State<LocalizedNotificationChannel> {
  String? _lastLocale;
  int _revision = 0;
  String? _lastNotificationLocale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(LocalizedNotificationChannel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notificationLocale != widget.notificationLocale) _schedule();
  }

  void _schedule() {
    final strings = AppLocalizations.of(context);
    final locale = widget.notificationLocale ?? strings.localeName;
    if (strings.localeName == _lastLocale &&
        locale == _lastNotificationLocale) {
      return;
    }
    _lastNotificationLocale = locale;
    _lastLocale = strings.localeName;
    final revision = ++_revision;
    final name = strings.messages;
    final description = strings.chats;
    // A native registration must neither run during build nor delay rendering.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision) return;
      unawaited(_update(name, description));
      final sync = widget.onLocaleChanged;
      if (sync != null) unawaited(_syncLanguage(sync, locale));
    });
  }

  Future<void> _syncLanguage(
      Future<void> Function(String) sync, String locale) async {
    try {
      await sync(locale);
    } catch (_) {
      // Resume/token registration retries; never block rendering or expose details.
      debugPrint('Notification language could not be synchronized.');
    }
  }

  Future<void> _update(String name, String description) async {
    try {
      await widget.onChange(name, description);
    } catch (_) {
      // Channel-label failure must not disrupt chat, startup or locale changes.
      // Never include exception details: platform errors may contain user data.
      debugPrint('Notification channel labels could not be updated.');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
