import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tesou/features/home/recovery.dart';

void main() {
  const key = 'ABCDE12345ABCDE12345ABCDE12345ABCDE12345';
  test('refuse le code de partage et accepte un secret groupé', () {
    expect(normalizeRecovery('12345678'), isNull);
    expect(normalizeRecovery('G${key.substring(1)}'), isNull);
    expect(normalizeRecovery('abcde- ${key.substring(5)}'), key);
  });

  testWidgets('annuler ne remplace pas le code', (tester) async {
    var count = 0;
    await tester.pumpWidget(MaterialApp(home: RecoveryPage(
      canRestore: false,
      issue: () async { count++; return key; },
    )));
    expect(find.text('Récupérer mes duos'), findsNothing);
    for (final choice in ['Annuler', 'Confirmer']) {
      await tester.tap(find.text('Créer mon code de secours'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(count, choice == 'Annuler' ? 0 : 1);
    }
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets('un code court ne déclenche aucun transfert', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RecoveryPage(canRestore: true)));
    await tester.enterText(find.byType(TextField), '12345678');
    await tester.tap(find.text('Récupérer mes duos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('40 caractères'), findsOneWidget);
    expect(find.text('Confirmer'), findsNothing);
  });

  Future<void> create(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Builder(
      builder: (context) => Scaffold(body: TextButton(
        onPressed: () => Navigator.push<String>(context, MaterialPageRoute(
          builder: (_) => RecoveryPage(canRestore: false, issue: () async => key),
        )),
        child: const Text('Ouvrir'),
      )),
    )));
    for (final label in ['Ouvrir', 'Créer mon code de secours', 'Confirmer']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('le code reste masqué au retour et la protection suit la page', (tester) async {
    final calls = <Object?>[];
    const channel = MethodChannel('tesou/privacy');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await create(tester);
    expect(calls, [true]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNothing);
    await tester.tap(find.text('Afficher mon code'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.tap(find.text('Quitter sans vérifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitter'));
    await tester.pumpAndSettle();
    expect(calls, [true, false]);
  });

  testWidgets('la copie est comparée localement sans transfert', (tester) async {
    await create(tester);
    await tester.tap(find.text('Vérifier ma copie'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNothing);
    await tester.enterText(find.byType(TextField), '0${key.substring(1)}');
    await tester.tap(find.text('Comparer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ne correspond pas'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'abcde- ${key.substring(5)}');
    await tester.tap(find.text('Comparer'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);
    expect(find.textContaining('Copie identique'), findsOneWidget);
  });

  testWidgets('retour conserve le code avant confirmation', (tester) async {
    await create(tester);
    await tester.tap(find.text('Vérifier ma copie'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rester'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.tap(find.text('Quitter sans vérifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitter'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir'), findsOneWidget);
  });

  Future<void> transfer(WidgetTester tester, Future<String> Function() read,
      Future<String> Function(String) restore) async {
    await tester.pumpWidget(MaterialApp(home: Builder(
      builder: (context) => Scaffold(body: TextButton(
        onPressed: () async {
          final result = await Navigator.push<String>(context, MaterialPageRoute(
            builder: (_) => RecoveryPage(canRestore: true, readProfile: read, restore: restore),
          ));
          expect(result, 'ORIGINAL');
        },
        child: const Text('Accueil'),
      )),
    )));
    await tester.tap(find.text('Accueil'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), key);
    await tester.tap(find.text('Récupérer mes duos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
  }

  testWidgets('réponse perdue puis reconnexion sans rejouer le transfert', (tester) async {
    var calls = 0;
    var reads = 0;
    await transfer(tester, () async {
      reads++;
      if (reads == 1) return 'TEMP';
      if (reads == 2) throw StateError('hors ligne');
      return 'ORIGINAL';
    }, (value) async {
      expect(value, key);
      calls++;
      throw StateError('réponse perdue');
    });
    expect(find.text('Créer mon code de secours'), findsNothing);
    await tester.tap(find.text('Vérifier mon profil'));
    await tester.pumpAndSettle();
    expect(find.text('Accueil'), findsOneWidget);
    expect(calls, 1);
    expect(reads, 3);
  });

  testWidgets('profil identique après coupure sans faux succès', (tester) async {
    await transfer(tester, () async => 'TEMP', (_) async => throw StateError('réseau'));
    expect(find.textContaining('Profil inchangé'), findsOneWidget);
  });

  testWidgets('hors ligne avant le transfert, le code reste local', (tester) async {
    await transfer(tester, () async => throw StateError('réseau'), (_) async => fail('envoi'));
    expect(find.textContaining('Aucun transfert lancé'), findsOneWidget);
  });
}
