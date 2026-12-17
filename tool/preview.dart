// Separate CI entry point. No backend initialization, real contacts or messages.
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesou/app/theme/tesou_theme.dart';
import 'package:tesou/features/home/home_screen.dart';

import 'package:tesou/features/home/recovery.dart';
import 'package:tesou/features/home/notifications.dart';
import 'package:tesou/features/home/temporary_point.dart';

class _DemoPoints extends TemporaryPoint {
  @override
  Future<List<PointStatus>> status() async => [];
}

class _Preview implements TesouIdentity {
  @override
  Future<String> loadCode() async => 'DEMO';
  @override
  Future<Inbox> refresh() async {
    final now = DateTime.now();
    return (
      code: 'DEMO',
      contacts: [(id: 'aaaaaaaa', peer: 'a'), (id: 'bbbbbbbb', peer: 'b'), (id: 'cccccccc', peer: 'c')],
      latest: {'a': (peer: 'a', sign: Sign.hello, sent: DateTime(now.year, now.month, now.day, 17, 40))},
      questions: {'a': (peer: 'a', sign: Sign.question, sent: DateTime(now.year, now.month, now.day, 17, 38))},
      incoming: <String, Received>{},
      outgoing: <String, Received>{},
    );
  }
  @override
  Future<List<JournalEntry>> journal(String peer) async => [];
  @override
  Future<String> disconnect(Contact contact) async => throw UnsupportedError('Preview');
  @override
  Future<void> connect(String code) async => throw UnsupportedError('Preview');
  @override
  Future<void> sendSign(String peer, Sign sign) async => throw UnsupportedError('Preview');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('tesou.duo.aaaaaaaa', 'Léa');
  await prefs.setString('tesou.duo.bbbbbbbb', 'Papa');
  await prefs.setString('tesou.duo.cccccccc', 'Emma');
  final nav = GlobalKey<NavigatorState>();
  runApp(MaterialApp(navigatorKey: nav, debugShowCheckedModeBanner: false, theme: TesouTheme.light,
      home: HomeScreen(identity: _Preview(), points: _DemoPoints(), pushDevice: PushDevice('preview'))));
  await Future<void>.delayed(const Duration(seconds: 2));
  ChoiceChip? first;
  void visit(Element element) {
    if (element.widget case final ChoiceChip chip) first ??= chip;
    element.visitChildren(visit);
  }
  visit(WidgetsBinding.instance.rootElement!);
  first!.onSelected!(true);
  await Future<void>.delayed(const Duration(seconds: 20));
  await nav.currentState!.push<String>(MaterialPageRoute(
    builder: (_) => const RecoveryPage(canRestore: false),
  ));
}
