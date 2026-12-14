import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesou/features/home/notifications.dart';

class Device extends PushDevice {
  Device() : super('demo');
  bool permission = true;
  bool offline = false;
  int requests = 0;
  int registrations = 0;
  int removals = 0;
  int deletions = 0;
  late final stream = StreamController<String>.broadcast(sync: true);
  Completer<void>? writing;
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> allowed(bool request) async {
    if (request) requests++;
    return permission;
  }
  @override
  Future<void> register([String? updated]) async {
    registrations++;
    await writing?.future;
  }
  @override
  Stream<String> get updates => stream.stream;
  @override
  Future<void> autoInit(bool enabled) async {}
  @override
  Future<void> unlink() async {
    removals++;
    if (offline) throw StateError('réseau');
  }
  @override
  Future<void> deleteToken() async { deletions++; }
}

void main() {
  late Device device;
  setUp(() {
    device = Device();
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => device.stream.close());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: NotificationSettings(device: device))));
    await tester.pumpAndSettle();
  }

  Future<void> toggle(WidgetTester tester) async {
    final tile = tester.widget<SwitchListTile>(find.byType(SwitchListTile));
    expect(tile.onChanged, isNotNull);
    tile.onChanged!(!tile.value);
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('aucune inscription sans accord et retrait hors ligne conservé', (tester) async {
    await open(tester);
    expect(device.registrations, 0);
    await toggle(tester);
    expect(device.requests, 1);
    device.offline = true;
    await toggle(tester);
    expect(device.deletions, 1);
    expect(find.textContaining('alertes restent possibles'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('push.demo'), false);
    await tester.pumpWidget(const SizedBox());
    device.offline = false;
    await open(tester);
    expect(device.registrations, 1);
    expect(device.removals, 2);
    expect(prefs.containsKey('push.demo'), isFalse);
  });

  testWidgets('retrait Android détecté au retour sans redemander la permission', (tester) async {
    await open(tester);
    await toggle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    device.permission = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(device.requests, 1);
    expect(device.removals, 1);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, false);
  });

  testWidgets('le retrait attend la fin du renouvellement en cours', (tester) async {
    await open(tester);
    await toggle(tester);
    device.writing = Completer<void>();
    device.stream.add('new');
    await tester.pump();
    await toggle(tester);
    expect(device.removals, 0);
    device.writing!.complete();
    await tester.pumpAndSettle();
    expect(device.registrations, 2);
    expect(device.removals, 1);
  });
}
