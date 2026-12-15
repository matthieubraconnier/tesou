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

class PushDevice {
  PushDevice(this.uid);
  final String uid;
  SupabaseClient get _db => Supabase.instance.client;

  Future<void> initialize() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  }

  Future<bool> allowed(bool request) async {
    final messaging = FirebaseMessaging.instance;
    final permission = request
        ? await messaging.requestPermission()
        : await messaging.getNotificationSettings();
    return permission.authorizationStatus == AuthorizationStatus.authorized;
  }

  Future<void> register([String? updated]) async {
    final token = updated ?? await FirebaseMessaging.instance.getToken();
    if (token == null || _db.auth.currentUser?.id != uid) {
      throw StateError('Appareil indisponible');
    }
    await _db.from('push_devices').upsert({'user_id': uid, 'token': token});
  }

  Stream<String> get updates => FirebaseMessaging.instance.onTokenRefresh;

  Future<void> autoInit(bool enabled) =>
      FirebaseMessaging.instance.setAutoInitEnabled(enabled);

  Future<void> unlink() async {
    if (_db.auth.currentUser?.id != uid) throw StateError('Profil modifié');
    await _db.from('push_devices').delete().eq('user_id', uid);
  }

  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();
}

class NotificationSettings extends StatefulWidget {
  const NotificationSettings({super.key, this.device});
  final PushDevice? device;

  @override
  State<NotificationSettings> createState() => _NotificationSettingsState();
}

class _NotificationSettingsState extends State<NotificationSettings> {
  late final _device = widget.device ?? PushDevice(Supabase.instance.client.auth.currentUser!.id);
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<String>? _renewal;
  Future<void> _writes = Future.value();
  Timer? _retry;
  bool _enabled = false;
  bool _busy = false;
  String? _error;
  String get _key => 'push.${_device.uid}';

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _sync, onPause: () => _retry?.cancel());
    _sync();
  }

  void _schedule() {
    if (!mounted) return;
    _retry?.cancel();
    _retry = Timer(const Duration(minutes: 1), _sync);
  }

  void _renew(String token) {
    _writes = _writes.then((_) async {
      if (!mounted || !_enabled || _busy) return;
      try {
        await _device.register(token);
      } catch (_) {
        _schedule();
      }
    });
  }

  Future<void> _sync([bool? choice]) async {
    if (!mounted || _busy) return;
    _retry?.cancel();
    setState(() => _busy = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      // true = opted in, false = removal pending, null = no registration.
      final desired = choice ?? prefs.getBool(_key);
      if (desired == null) return;
      _error = null;
      // cancel stops events immediately. A pending token write is awaited below.
      unawaited(_renewal?.cancel());
      _renewal = null;
      if (desired) {
        await _device.initialize();
        if (await _device.allowed(choice == true)) {
          if (!mounted) return;
          if (!await prefs.setBool(_key, true)) throw StateError('Préférence non enregistrée');
          _enabled = true;
          await _writes;
          await _device.register();
          await _device.autoInit(true);
          if (mounted) _renewal = _device.updates.listen(_renew);
          return;
        }
        _error = 'Autorise les notifications dans les réglages Android.';
      }
      if (!await prefs.setBool(_key, false)) throw StateError('Préférence non enregistrée');
      _enabled = false;
      await _writes;
      // Always try both independent cleanup paths, even when one is offline.
      await Future.wait([
        _device.unlink(),
        () async {
          await _device.initialize();
          await _device.autoInit(false);
          await _device.deleteToken();
        }(),
      ]);
      if (!await prefs.remove(_key)) throw StateError('Nettoyage incomplet');
    } catch (_) {
      _error = _enabled
          ? 'Activation non confirmée. TesOu réessaiera automatiquement.'
          : 'Réglage non confirmé. Des alertes restent possibles. TesOu réessaiera.';
      _schedule();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _retry?.cancel();
    _renewal?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Notifications', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
    subtitle: Text(_error ?? 'Recevoir une alerte discrète via Google quand TesOu est fermé.'),
    value: _enabled,
    onChanged: _busy ? null : _sync,
  );
}

bool get supportsPush => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
