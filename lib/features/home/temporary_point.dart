import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'notifications.dart';

typedef Fix = ({double lat, double lon, double accuracy, DateTime taken});
typedef PointStatus = ({String duo, bool mine, DateTime expires});

class TemporaryPoint {
  SupabaseClient get _client => Supabase.instance.client;

  Future<Fix?> locate() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse && permission != LocationPermission.always) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25),
      ),
    );
    return (lat: p.latitude, lon: p.longitude, accuracy: p.accuracy, taken: p.timestamp);
  }

  Future<void> share(String duo, String peer, Fix fix) async {
    final id = await _client.rpc<String>('share_point', params: {
      'duo_id': duo, 'peer': peer, 'latitude': fix.lat, 'longitude': fix.lon,
    }).timeout(const Duration(seconds: 15));
    unawaited(notifyHere(_client, id));
  }

  Future<List<PointStatus>> status() async {
    final rows = await _client.rpc<List<dynamic>>('point_status')
        .timeout(const Duration(seconds: 8));
    return [
      for (final row in rows)
        (duo: row['duo_id'] as String, mine: row['mine'] as bool,
         expires: DateTime.parse(row['expires'] as String).toLocal()),
    ];
  }

  Future<void> revoke(String duo) async {
    await _client.rpc('revoke_point', params: {'duo_id': duo})
        .timeout(const Duration(seconds: 10));
  }

  Future<bool> open(String duo, String peer, bool Function() stillActive) async {
    final rows = await _client.rpc<List<dynamic>>('read_point',
        params: {'duo_id': duo, 'peer': peer}).timeout(const Duration(seconds: 8));
    if (rows.isEmpty || !stillActive()) return false;
    final row = rows.single;
    final coords = "${row['lat']},${row['lon']}";
    return launchUrl(Uri.parse('geo:$coords?q=$coords'), mode: LaunchMode.externalApplication);
  }
}
