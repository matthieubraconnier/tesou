import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> notifyHere(SupabaseClient client, String signal) async {
  try {
    await client.functions.invoke('notify-here', body: {'id': signal});
  } catch (_) {
    // The signal is already stored. Never retry the original insert.
  }
}

class NotificationSettings extends StatefulWidget {
  const NotificationSettings({super.key});

  @override
  State<NotificationSettings> createState() => _NotificationSettingsState();
}

class _NotificationSettingsState extends State<NotificationSettings> {
  final _db = Supabase.instance.client;
  StreamSubscription<String>? _renewal;
  bool _enabled = false;
  bool _busy = true;
  String? _error;
  late final String _uid = _db.auth.currentUser!.id;
  String get _key => 'push.$_uid';

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      if (prefs.getBool(_key) == true) {
        _enabled = true;
        await _change(true, restore: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register(String token) async {
    if (_db.auth.currentUser?.id != _uid) return;
    await _db.from('push_devices').upsert({'user_id': _uid, 'token': token});
  }

  Future<void> _change(bool value, {bool restore = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      final prefs = await SharedPreferences.getInstance();
      await _renewal?.cancel();
      if (value) {
        final permission = restore
            ? await messaging.getNotificationSettings()
            : await messaging.requestPermission();
        if (permission.authorizationStatus != AuthorizationStatus.authorized) {
          _error = 'Autorise les notifications dans les réglages Android.';
          value = false;
        }
      }
      if (value) {
        final token = await messaging.getToken();
        if (token == null) throw StateError('FCM indisponible');
        await _register(token);
        await prefs.setBool(_key, true);
        _enabled = true;
        await messaging.setAutoInitEnabled(true);
        _renewal = messaging.onTokenRefresh.listen((token) async {
          try {
            await _register(token);
          } catch (_) {
            // Registration is repeated on next launch.
          }
        });
      } else {
        await messaging.setAutoInitEnabled(false);
        await _db.from('push_devices').delete().eq('user_id', _uid);
        await prefs.remove(_key);
        _enabled = false;
        await messaging.deleteToken();
      }
    } catch (_) {
      _error = 'Réglage non confirmé. Vérifie ta connexion et réessaie.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _renewal?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Notifications'),
    subtitle: Text(_error ?? 'Recevoir une alerte discrète via Google quand TesOu est fermé.'),
    value: _enabled,
    onChanged: _busy ? null : _change,
  );
}

bool get supportsPush => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
