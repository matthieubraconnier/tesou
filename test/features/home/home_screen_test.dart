import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tesou/features/home/home_screen.dart';

class FakeIdentity implements TesouIdentity {
  bool offline = false;
  final requests = <String>[];

  @override
  Future<String> loadCode() async {
    if (offline) throw StateError('Hors ligne');
    return 'ABC123';
  }

  @override
  Future<void> connect(String code) async {
    requests.add(code);
    if (code != 'DEF456') throw StateError('Code inconnu');
  }
}

void main() {
  late FakeIdentity identity;
  setUp(() {
    identity = FakeIdentity();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen(identity: identity, now: tester.binding.clock.now)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('affiche le code et associe un proche', (tester) async {
    await open(tester);
    expect(find.byWidgetPredicate((w) => w is SelectableText && w.data == 'ABC123'), findsOneWidget);
    await tap(tester, 'Associer ce proche');
    expect(identity.requests, isEmpty);
    await tester.enterText(find.byType(TextField), ' DEF456 ');
    await tap(tester, 'Associer ce proche');
    expect(identity.requests, ['DEF456']);
    expect(find.text('Proche associé avec succès.'), findsOneWidget);
    expect(find.text(' DEF456 '), findsNothing);
  });

  testWidgets('garde le code en cas de refus', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'INCONNU');
    await tap(tester, 'Associer ce proche');
    expect(find.text('INCONNU'), findsOneWidget);
    expect(find.textContaining('Code introuvable'), findsOneWidget);
  });

  testWidgets('hors ligne, le signe reste explicitement local', (tester) async {
    identity.offline = true;
    await open(tester);
    expect(find.textContaining('Connexion TesOu impossible'), findsOneWidget);
    expect(find.text('Associer ce proche'), findsNothing);
    await tap(tester, 'Je suis là');
    expect(find.text('Testé à l’instant'), findsOneWidget);
    expect(find.textContaining('Aucun signe envoyé'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Testé il y a 1 min'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
