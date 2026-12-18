import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show MethodChannel, PlatformException;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tesou/features/home/home_screen.dart';

import 'package:tesou/features/home/temporary_point.dart';
import 'package:tesou/app/theme/tesou_theme.dart';

class FakePoint extends TemporaryPoint {
  int reads = 0;
  int shares = 0;
  bool allowed = true;
  bool loseShareResponse = false;
  Duration fixAge = Duration.zero;
  Completer<void>? locating;
  String? target;
  @override
  Future<Fix?> locate() async {
    reads++;
    await locating?.future;
    return allowed ? (lat: 0.0, lon: 0.0, accuracy: 10.0, taken: DateTime.now().subtract(fixAge)) : null;
  }

  @override
  Future<void> share(String duo, String peer, Fix fix) async {
    shares++;
    target = '$duo/$peer';
    if (loseShareResponse) throw TimeoutException('Réponse perdue');
  }

  @override
  Future<List<PointStatus>> status() async => [
    if (target != null) (duo: 'abcdef12', mine: true, expires: DateTime.now().add(const Duration(minutes: 15))),
  ];

  @override
  Future<void> revoke(String duo) async {
    target = null;
  }
}

class FakeIdentity implements TesouIdentity {
  final sent = <String>[];
  final signs = <Sign>[];
  Received? latest;
  final earlier = <String, Received>{};
  final otherMessages = <String, Received>{};
  final trips = <String, Received>{};

  final incoming = <String, Received>{};
  Completer<void>? pending;
  final removed = <String>[];
  bool failRemoval = false;
  Completer<void>? journalWait;
  @override
  Future<String> disconnect(Contact contact) async {
    if (failRemoval) throw StateError('réseau');
    removed.add(contact.id);
    return 'NEWCODE';
  }

  bool failSend = false;
  bool failInbox = false;

  @override
  Future<Inbox> refresh() async {
    if (failInbox) throw StateError('réseau');
    return (
    code: removed.isEmpty ? 'ABC123' : 'NEWCODE',
    contacts: [if (!removed.contains('abcdef12')) (id: 'abcdef12', peer: 'B'), (id: 'abcdef34', peer: 'C')],
    latest: {...otherMessages, if (latest != null) latest!.peer: latest!},
    questions: {
      ...earlier,
      for (final m in otherMessages.values) if (m.sign == Sign.question) m.peer: m,
      if (latest?.sign == Sign.question) latest!.peer: latest!,
    },
    incoming: Map.of(incoming),
    outgoing: Map.of(trips),
    );
  }

  @override
  Future<void> sendSign(String peer, Sign sign) async {
    if (failSend) throw StateError('Réseau');
    sent.add(peer);
    signs.add(sign);
    await pending?.future;
    if (sign == Sign.leaving || sign == Sign.arrived) {
      trips[peer] = (peer: peer, sign: sign, sent: DateTime(2026, 12, 14, 15, 44));
    }
  }

  @override
  Future<List<JournalEntry>> journal(String peer) async {
    if (offline) throw StateError('Hors ligne');
    await journalWait?.future;
    if (peer != 'B') return [];
    return [
      (mine: true, sent: DateTime(2026, 12, 14, 16, 5), sign: Sign.arrived),
      (mine: false, sent: DateTime(2026, 12, 14, 15, 2), sign: Sign.leaving),
    ];
  }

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
    SharedPreferences.setMockInitialValues({});
    identity = FakeIdentity();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: HomeScreen(identity: identity)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('groupe privé, sélection explicite et suppression sans dissociation', (tester) async {
    await open(tester);
    await tap(tester, 'Proches');
    await tap(tester, 'Créer un groupe');
    await tester.enterText(find.byType(TextFormField), 'Famille');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    await tap(tester, 'Enregistrer');
    await tap(tester, 'Accueil');
    await tap(tester, 'Duo ABCDEF34');
    await tap(tester, 'Famille');
    expect(find.text('Duo ABCDEF34'), findsNothing);
    expect(find.text('Choisis qui recevra ton signe.'), findsOneWidget);
    expect(identity.sent, isEmpty);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Coucou');
    expect(identity.sent, ['B']);
    await tap(tester, 'Tous');
    expect(find.text('Duo ABCDEF34'), findsOneWidget);
    await tap(tester, 'Proches');
    await tap(tester, 'Famille');
    await tap(tester, 'Supprimer le groupe');
    await tap(tester, 'Supprimer');
    expect(find.text('Famille'), findsNothing);
    expect(identity.removed, isEmpty);
  });

  Future<void> portrait(WidgetTester tester) async {
    final button = find.byTooltip('Portrait du duo ABCDEF34');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('avatar local, annulation et retrait sans perdre le duo', (tester) async {
    await open(tester);
    await tap(tester, 'Proches');
    await portrait(tester);
    await tester.tap(find.byTooltip('Avatar ballon'));
    await tester.pumpAndSettle();
    await tap(tester, 'Enregistrer');
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    expect(find.text('🎈'), findsOneWidget);
    await tap(tester, 'Duo ABCDEF34');
    await tap(tester, 'Coucou');
    expect(identity.sent, ['C']);
    await tap(tester, 'Proches');
    await portrait(tester);
    await tap(tester, 'Retirer le portrait');
    await tap(tester, 'Annuler');
    expect(find.text('🎈'), findsOneWidget);
    await portrait(tester);
    await tap(tester, 'Retirer le portrait');
    await tap(tester, 'Enregistrer');
    expect(find.text('🎈'), findsNothing);
    expect(identity.removed, isEmpty);
  });

  testWidgets('les portraits des anciens duos sont effacés', (tester) async {
    SharedPreferences.setMockInitialValues({
      'tesou.portrait.ancien': 'chat',
      'tesou.portrait.abcdef34': 'renard',
    });
    await open(tester);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('tesou.portrait.ancien'), isFalse);
    expect(find.text('🦊'), findsOneWidget);
  });

  testWidgets('annuler le sélecteur ou refuser une image garde le portrait', (tester) async {
    SharedPreferences.setMockInitialValues({'tesou.portrait.abcdef34': 'renard'});
    const channel = MethodChannel('tesou/portrait');
    final messenger = tester.binding.defaultBinaryMessenger;
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'choose');
      if (++calls == 1) return null;
      throw PlatformException(code: 'image');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester);
    await tap(tester, 'Proches');
    await portrait(tester);
    await tap(tester, 'Choisir une photo');
    expect(find.text('Photo illisible. Essaie une autre image.'), findsNothing);
    await tap(tester, 'Choisir une photo');
    expect(find.text('Photo illisible. Essaie une autre image.'), findsOneWidget);
    await tap(tester, 'Annuler');
    expect(calls, 2);
    expect(find.text('🦊'), findsOneWidget);
    expect(identity.sent, isEmpty);
  });

  testWidgets('la photo attend la confirmation et reste liée au bon duo', (tester) async {
    const channel = MethodChannel('tesou/portrait');
    final messenger = tester.binding.defaultBinaryMessenger;
    // Tiny synthetic image, no personal data.
    const image = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAACAAIDASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAT/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFQEBAQAAAAAAAAAAAAAAAAAABgf/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oADAMBAAIRAxEAPwCkAEUt/9k=';
    messenger.setMockMethodCallHandler(channel, (_) async => base64Decode(image));
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester);
    await tap(tester, 'Proches');
    await portrait(tester);
    await tap(tester, 'Choisir une photo');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('tesou.portrait.abcdef34'), isFalse);
    await tap(tester, 'Enregistrer');
    expect(prefs.getString('tesou.portrait.abcdef34'), 'jpeg:$image');
    expect(prefs.containsKey('tesou.portrait.abcdef12'), isFalse);
    expect(identity.sent, isEmpty);
  });

  Future<void> removeFirst(WidgetTester tester, String action) async {
    final icon = find.byTooltip('Retirer le duo ABCDEF12');
    await tester.ensureVisible(icon);
    await tester.tap(icon);
    await tester.pumpAndSettle();
    await tap(tester, action);
  }

  Future<void> showPointChoice(WidgetTester tester, FakePoint location) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    identity.latest = (peer: 'B', sign: Sign.question, sent: DateTime.now());
    await tester.pumpWidget(MaterialApp(home: HomeScreen(identity: identity, points: location)));
    await tester.pumpAndSettle();
    await tap(tester, 'Répondre à Duo ABCDEF12');
    expect(location.reads, 0);
    final share = find.text('Partager ma position');
    await tester.ensureVisible(share);
    await tester.pumpAndSettle();
    await tester.tap(share);
    if (location.locating == null) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
    expect(location.reads, 1);
  }

  testWidgets('annuler ne transmet aucun point', (tester) async {
    final location = FakePoint();
    await showPointChoice(tester, location);
    await tap(tester, 'Annuler');
    expect(location.reads, 1);
    expect(location.target, isNull);
    expect(identity.sent, isEmpty);
  });

  testWidgets('permission refusée sans transmission', (tester) async {
    final location = FakePoint()..allowed = false;
    await showPointChoice(tester, location);
    expect(location.target, isNull);
    expect(find.text('Partager 15 min'), findsNothing);
    expect(identity.sent, isEmpty);
  });

  testWidgets('confirmation explicite puis retrait sans seconde localisation', (tester) async {
    final location = FakePoint();
    await showPointChoice(tester, location);
    expect(location.target, isNull);
    await tap(tester, 'Partager 15 min');
    expect(location.target, 'abcdef12/B');
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(location.reads, 1);
    await tap(tester, 'Retirer');
    expect(location.target, isNull);
    expect(location.reads, 1);
  });

  for (final age in [const Duration(minutes: 2), const Duration(minutes: -2)]) {
    testWidgets('un point daté de ${age.inMinutes} minutes est refusé', (tester) async {
      final location = FakePoint()..fixAge = age;
      await showPointChoice(tester, location);
      await tap(tester, 'Partager 15 min');
      expect(location.shares, 0);
      expect(location.target, isNull);
      expect(identity.sent, isEmpty);
      expect(find.text('Point ou demande à actualiser. Rien envoyé.'), findsOneWidget);
    });
  }

  testWidgets('une nouvelle demande invalide la confirmation de position ouverte', (tester) async {
    final location = FakePoint();
    await showPointChoice(tester, location);
    identity.latest = (peer: 'B', sign: Sign.question, sent: identity.latest!.sent.add(const Duration(seconds: 1)));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    await tap(tester, 'Partager 15 min');
    expect(location.shares, 0);
    expect(location.target, isNull);
    expect(identity.sent, isEmpty);
    expect(find.text('Point ou demande à actualiser. Rien envoyé.'), findsOneWidget);
  });

  testWidgets('aucun partage pendant une interruption de l’application', (tester) async {
    final location = FakePoint();
    await showPointChoice(tester, location);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tap(tester, 'Partager 15 min');
    expect(location.shares, 0);
    expect(location.target, isNull);
    expect(identity.sent, isEmpty);
    expect(find.text('Point ou demande à actualiser. Rien envoyé.'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  });

  testWidgets('une réponse perdue après partage ne provoque aucun second envoi', (tester) async {
    final location = FakePoint()..loseShareResponse = true;
    await showPointChoice(tester, location);
    await tap(tester, 'Partager 15 min');
    expect(location.shares, 1);
    expect(location.target, 'abcdef12/B');
    expect(find.text('Partage non confirmé. Vérifie le partage au retour du réseau.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(location.shares, 1);
    expect(location.reads, 1);
    expect(identity.sent, isEmpty);
    await tap(tester, 'Retirer');
    expect(location.target, isNull);
    expect(location.shares, 1);
  });

  testWidgets('un retrait distant pendant la localisation empêche tout partage', (tester) async {
    final location = FakePoint()..locating = Completer<void>();
    await showPointChoice(tester, location);
    identity.removed.add('abcdef12');
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    location.locating!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Partager 15 min'), findsNothing);
    expect(location.shares, 0);
    expect(location.target, isNull);
    expect(identity.sent, isEmpty);
    expect(find.text('Position indisponible ou demande modifiée. Rien envoyé.'), findsOneWidget);
  });

  testWidgets('annuler ne change rien puis retirer garde les autres duos', (tester) async {
    await open(tester);
    await tap(tester, 'Proches');
    await removeFirst(tester, 'Annuler');
    expect(identity.removed, isEmpty);
    await removeFirst(tester, 'Retirer');
    expect(identity.removed, ['abcdef12']);
    expect(find.text('Duo ABCDEF12'), findsNothing);
    expect(find.text('Duo ABCDEF34'), findsOneWidget);
    await tap(tester, 'Utiliser un code de partage');
    expect(find.text('NEWCODE'), findsOneWidget);
    expect(identity.sent, isEmpty);
  });

  testWidgets('un échec de retrait ne masque pas un proche toujours lié', (tester) async {
    identity.failRemoval = true;
    await open(tester);
    await tap(tester, 'Proches');
    await removeFirst(tester, 'Retirer');
    expect(find.textContaining('Retrait non confirmé'), findsOneWidget);
    expect(find.text('Duo ABCDEF12'), findsOneWidget);
    expect(identity.removed, isEmpty);
  });

  testWidgets('un coucou après Pas maintenant garde la demande et son heure', (tester) async {
    identity.latest = (peer: 'B', sign: Sign.question, sent: DateTime(2026, 12, 14, 8, 15));
    await open(tester);
    await tap(tester, 'Répondre à Duo ABCDEF12');
    await tap(tester, 'Pas maintenant');
    identity.earlier['B'] = identity.latest!;
    identity.latest = (peer: 'B', sign: Sign.hello, sent: DateTime(2026, 12, 14, 8, 20));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(identity.sent, isEmpty);
    expect(find.textContaining('08 h 15'), findsOneWidget);
    expect(find.textContaining('08 h 20'), findsOneWidget);
    await tap(tester, 'Répondre à Duo ABCDEF12');
    await tap(tester, 'À la maison');
    expect(identity.sent, ['B']);
    expect(find.text('Répondre à Duo ABCDEF12'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('received-sign'))).data, 'Coucou');
  });

  testWidgets('deux demandes, une seule réponse et redémarrage', (tester) async {
    final now = DateTime(2026, 12, 15, 8);
    identity.latest = (peer: 'B', sign: Sign.question, sent: now);
    identity.otherMessages['C'] = (peer: 'C', sign: Sign.question, sent: now);
    await open(tester);
    final first = find.byKey(const ValueKey('question-abcdef12'));
    final second = find.byKey(const ValueKey('question-abcdef34'));
    expect(first, findsOneWidget);
    expect(second, findsOneWidget);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Répondre à Duo ABCDEF12');
    await tap(tester, 'À la maison');
    expect(first, findsNothing);
    expect(second, findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    expect(first, findsNothing);
    expect(second, findsOneWidget);
    await tap(tester, 'Duo ABCDEF12');
    expect(find.text('Réponse envoyée'), findsOneWidget);
    await tap(tester, 'Duo ABCDEF34');
    expect(find.text('Répondre à Duo ABCDEF34'), findsOneWidget);
    expect(identity.sent, ['B']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('tesou.answer.abcdef12'), now.microsecondsSinceEpoch);
    expect(prefs.containsKey('tesou.answer.abcdef34'), isFalse);
  });

  testWidgets('une réponse non confirmée laisse la question disponible', (tester) async {
    identity.latest = (peer: 'B', sign: Sign.question, sent: DateTime(2026, 12, 15));
    identity.failSend = true;
    await open(tester);
    await tap(tester, 'Répondre à Duo ABCDEF12');
    await tap(tester, 'À l’école');
    expect(find.text('Réponse envoyée'), findsNothing);
    expect(find.byKey(const ValueKey('question-abcdef12')), findsOneWidget);
    expect(find.textContaining('Envoi non confirmé'), findsOneWidget);
  });

  testWidgets('la question part seulement vers le duo choisi', (tester) async {
    await open(tester);
    final ask = find.byKey(const ValueKey('ask-where'));
    await tester.ensureVisible(ask);
    await tester.tap(ask);
    expect(identity.sent, isEmpty);
    await tap(tester, 'Duo ABCDEF34');
    await tester.ensureVisible(ask);
    await tester.tap(ask);
    await tester.pumpAndSettle();
    expect(identity.sent, ['C']);
    expect(identity.signs, [Sign.question]);
    expect(identity.trips, isEmpty);
  });

  for (final reply in Sign.answers) {
    testWidgets('réponse volontaire au bon duo : ${reply.label}', (tester) async {
      identity.latest = (peer: 'B', sign: Sign.question, sent: DateTime(2026, 12, 14));
      await open(tester);
      await tap(tester, 'Répondre à Duo ABCDEF12');
      await tap(tester, 'Pas maintenant');
      expect(identity.sent, isEmpty);
      await tap(tester, 'Répondre à Duo ABCDEF12');
      await tester.tap(find.widgetWithText(ListTile, reply.label));
      await tester.pumpAndSettle();
      expect(identity.sent, ['B']);
      expect(identity.signs, [reply]);
      expect(find.text('Réponse envoyée'), findsOneWidget);
      expect(find.text('Répondre à Duo ABCDEF12'), findsNothing);
      identity.latest = (peer: 'B', sign: Sign.question, sent: DateTime(2026, 12, 15));
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.text('Répondre à Duo ABCDEF12'), findsOneWidget);
      expect(identity.trips, isEmpty);
    });
  }

  testWidgets('une demande remplacée pendant le choix ne déclenche aucun envoi', (tester) async {
    identity.latest = (peer: 'B', sign: Sign.question, sent: DateTime(2026, 12, 14));
    await open(tester);
    await tap(tester, 'Répondre à Duo ABCDEF12');
    identity.latest = (peer: 'B', sign: Sign.hello, sent: DateTime(2026, 12, 15));
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    await tap(tester, 'À la maison');
    expect(identity.sent, isEmpty);
  });

  testWidgets('un double appui pendant un envoi ne crée pas de doublon', (tester) async {
    identity.pending = Completer<void>();
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    final button = find.text('Coucou');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(identity.sent, ['B']);
    identity.pending!.complete();
    await tester.pumpAndSettle();
    expect(identity.signs, [Sign.hello]);
  });

  testWidgets('petit écran et texte agrandi, les quatre signes restent accessibles', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.6)),
        child: HomeScreen(identity: identity),
      ),
    ));
    await tester.pumpAndSettle();
    await tap(tester, 'Duo ABCDEF12');
    for (final sign in Sign.quick) {
      await tap(tester, sign.label);
    }
    expect(identity.signs, Sign.quick);
    await tap(tester, 'Voir le journal');
    expect(find.text('Moi · Bien arrivé'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.6, 2.0]) {
    testWidgets(
      'journal et réponses accessibles à ${scale}x sans envoi implicite',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const name = 'Un proche au très long surnom';
        SharedPreferences.setMockInitialValues({'tesou.duo.abcdef12': name});
        identity.latest = (
          peer: 'B',
          sign: Sign.question,
          sent: DateTime(2026, 12, 14, 17),
        );
        final points = FakePoint();
        await tester.pumpWidget(
          MaterialApp(
            theme: TesouTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: HomeScreen(identity: identity, points: points),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, name);
        await tap(tester, 'Répondre à $name');
        for (final sign in Sign.answers) {
          final option = find.widgetWithText(ListTile, sign.label);
          await tester.ensureVisible(option);
          await tester.pumpAndSettle();
          expect(option.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
        await tap(tester, 'Pas maintenant');
        expect(identity.sent, isEmpty);
        expect(points.reads, 0);
        await tap(tester, 'Voir le journal');
        await tester.scrollUntilVisible(find.text('$name · Je pars'), 200,
          scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(find.text('14/12/2026 à 15 h 02'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(identity.sent, isEmpty);
        await tester.pageBack();
        await tester.pumpAndSettle();
        identity.offline = true;
        await tap(tester, 'Voir le journal');
        await tester.scrollUntilVisible(find.text('Réessayer'), 200,
          scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        identity.offline = false;
        await tap(tester, 'Réessayer');
        await tester.scrollUntilVisible(find.text('Moi · Bien arrivé'), 200,
          scrollable: find.byType(Scrollable).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('un retrait distant ferme le journal et conserve le second duo', (tester) async {
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Voir le journal');
    expect(find.text('Moi · Bien arrivé'), findsOneWidget);
    identity.failInbox = true;
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('Moi · Bien arrivé'), findsOneWidget);
    identity.failInbox = false;
    identity.removed.add('abcdef12');
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text('Moi · Bien arrivé'), findsNothing);
    expect(find.textContaining('Le journal a été fermé'), findsOneWidget);
    expect(find.text('Duo ABCDEF34'), findsOneWidget);
    expect(find.text('Voir le journal'), findsNothing);
    expect(identity.sent, isEmpty);
  });

  testWidgets('une réponse tardive ne rouvre pas le journal retiré', (tester) async {
    identity.journalWait = Completer<void>();
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    final button = find.text('Voir le journal');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    identity.removed.add('abcdef12');
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    identity.journalWait!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Moi · Bien arrivé'), findsNothing);
    expect(find.text('Duo ABCDEF34'), findsOneWidget);
  });

  testWidgets('journal limité au duo choisi, avec auteur et heure', (tester) async {
    await open(tester);
    expect(find.text('Voir le journal'), findsNothing);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Voir le journal');
    expect(find.text('Moi · Bien arrivé'), findsOneWidget);
    expect(find.text('14/12/2026 à 16 h 05'), findsOneWidget);
    expect(find.text('Duo ABCDEF12 · Je pars'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Duo ABCDEF34');
    await tap(tester, 'Voir le journal');
    expect(find.text('Aucun signe échangé pour le moment.'), findsOneWidget);
    expect(find.text('Moi · Bien arrivé'), findsNothing);
  });

  testWidgets('le journal peut être rechargé après une panne', (tester) async {
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    identity.offline = true;
    await tap(tester, 'Voir le journal');
    expect(find.text('Journal indisponible pour le moment.'), findsOneWidget);
    identity.offline = false;
    await tap(tester, 'Réessayer');
    expect(find.text('Moi · Bien arrivé'), findsOneWidget);
  });

  testWidgets('le prénom local persiste et garde le bon destinataire', (tester) async {
    await open(tester);
    await tap(tester, 'Proches');
    final edit = find.byTooltip('Nommer le duo ABCDEF34');
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), ' Léa ');
    await tap(tester, 'Enregistrer');
    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester);
    await tap(tester, 'Léa');
    await tap(tester, 'Je suis là');
    expect(identity.sent, ['C']);
    expect(find.text('« Je suis là » envoyé à Léa.'), findsOneWidget);
  });

  testWidgets('affiche le code et associe un proche', (tester) async {
    await open(tester);
    await tap(tester, 'Proches');
    await tap(tester, 'Utiliser un code de partage');
    expect(find.byWidgetPredicate((w) => w is SelectableText && w.data == 'ABC123'), findsOneWidget);
    await tap(tester, 'Associer ce proche');
    expect(identity.requests, isEmpty);
    await tester.ensureVisible(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' DEF456 ');
    await tap(tester, 'Associer ce proche');
    expect(identity.requests, ['DEF456']);
    expect(find.text('Proche associé avec succès.'), findsOneWidget);
    expect(find.text(' DEF456 '), findsNothing);
  });

  testWidgets('garde le code en cas de refus', (tester) async {
    await open(tester);
    await tap(tester, 'Proches');
    await tap(tester, 'Utiliser un code de partage');
    await tester.ensureVisible(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'INCONNU');
    await tap(tester, 'Associer ce proche');
    expect(find.text('INCONNU'), findsOneWidget);
    expect(find.textContaining('Code introuvable'), findsOneWidget);
  });

  testWidgets('une panne de chargement ne présente pas un profil vide', (tester) async {
    identity.failInbox = true;
    await open(tester);
    expect(find.textContaining('Impossible de charger tes proches'), findsOneWidget);
    expect(find.text('Ajouter mon premier proche'), findsNothing);
    expect(find.text('Aucun signe reçu pour le moment.'), findsNothing);
    await tap(tester, 'Proches');
    expect(find.text('Associer ce proche'), findsNothing);
    identity.failInbox = false;
    await tap(tester, 'Réessayer');
    expect(find.text('Duo ABCDEF12'), findsOneWidget);
  });

  testWidgets('coupure en cours de session puis reprise sans perdre le duo', (tester) async {
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    identity.failInbox = true;
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.textContaining('Connexion interrompue'), findsOneWidget);
    await tap(tester, 'Je pars');
    expect(identity.sent, isEmpty);
    identity.failInbox = false;
    await tap(tester, 'Réessayer');
    await tap(tester, 'Je pars');
    expect(identity.sent, ['B']);
  });

  testWidgets('hors ligne, réessayer restaure l’accueil', (tester) async {
    identity.offline = true;
    await open(tester);
    expect(find.textContaining('Connexion TesOu impossible'), findsOneWidget);
    expect(find.text('Je suis là'), findsNothing);
    identity.offline = false;
    await tap(tester, 'Réessayer');
    await tap(tester, 'Proches');
    expect(find.text('Inviter un proche'), findsOneWidget);
  });

  testWidgets('sur petit écran les réglages séparent code privé et association', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.6)),
        child: HomeScreen(identity: identity, points: FakePoint()),
      ),
    ));
    await tester.pumpAndSettle();
    await tap(tester, 'Proches');
    expect(find.text('Code de secours'), findsNothing);
    expect(find.text('Inviter un proche'), findsOneWidget);
    expect(find.text('Utiliser un code de partage'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tap(tester, 'Réglages');
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text('Ma position'), findsOneWidget);
    expect(find.text('Code de secours'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('les menus séparent les codes et les envois', (tester) async {
    await open(tester);
    expect(find.byType(SelectableText), findsNothing);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Réglages');
    expect(find.text('Code de secours'), findsOneWidget);
    expect(find.text('Je pars'), findsNothing);
    await tap(tester, 'Accueil');
    await tap(tester, 'Je pars');
    expect(identity.sent, isEmpty);
  });

  testWidgets('le trajet affiché concerne uniquement le duo choisi', (tester) async {
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Je pars');
    expect(find.textContaining('Départ signalé'), findsOneWidget);
    await tap(tester, 'Duo ABCDEF34');
    expect(find.textContaining('Départ signalé'), findsNothing);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Bien arrivé');
    expect(find.textContaining('Arrivée signalée'), findsOneWidget);
    expect(find.textContaining('Départ signalé'), findsNothing);
  });

  testWidgets('un proche ouvre son duo sans envoyer de signe', (tester) async {
    identity.latest = (peer: 'C', sign: Sign.hello, sent: DateTime(2026, 12, 14));
    await open(tester);
    await tap(tester, 'Proches');
    await tap(tester, 'Duo ABCDEF12');
    expect(identity.sent, isEmpty);
    expect(find.byKey(const ValueKey('received-sign')), findsNothing);
    expect(find.text('Aucun signe reçu pour le moment.'), findsOneWidget);
    await tap(tester, 'Je suis là');
    expect(identity.sent, ['B']);
  });

  testWidgets('les trajets des deux personnes restent distincts', (tester) async {
    identity.incoming['B'] = (peer: 'B', sign: Sign.leaving, sent: DateTime(2026, 12, 14));
    await open(tester);
    await tap(tester, 'Duo ABCDEF12');
    await tap(tester, 'Bien arrivé');
    expect(find.textContaining('Départ signalé'), findsOneWidget);
    expect(find.textContaining('Arrivée signalée'), findsOneWidget);
    await tap(tester, 'Duo ABCDEF34');
    expect(find.text('Trajets signalés'), findsNothing);
  });

  testWidgets('seul le duo choisi reçoit le signe', (tester) async {
    await open(tester);
    await tap(tester, 'Je suis là');
    expect(identity.sent, isEmpty);
    await tap(tester, 'Duo ABCDEF34');
    await tap(tester, 'Je suis là');
    expect(identity.sent, ['C']);
    expect(find.text('« Je suis là » envoyé au duo ABCDEF34.'), findsOneWidget);
    identity.failSend = true;
    await tap(tester, 'Je suis là');
    expect(find.textContaining('Envoi non confirmé'), findsOneWidget);
    expect(find.textContaining('« Je suis là » envoyé'), findsNothing);
  });

  for (final sign in Sign.quick) {
    testWidgets('envoi et réception de ${sign.label}', (tester) async {
      await open(tester);
      await tap(tester, 'Duo ABCDEF12');
      await tap(tester, sign.label);
      expect(identity.sent, ['B']);
      expect(identity.signs, [sign]);
      identity.latest = (peer: 'B', sign: Sign.decode(sign.wire), sent: DateTime(2026, 12, 14));
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.text('Dernier signe de Duo ABCDEF12'), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const ValueKey('received-sign'))).data, sign.label);
    });
  }

  testWidgets('un signe entrant apparaît au rafraîchissement', (tester) async {
    await open(tester);
    identity.latest = (peer: 'B', sign: Sign.here, sent: DateTime(2026, 12, 14, 9, 5));
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.text('Dernier signe de Duo ABCDEF12'), findsOneWidget);
    expect(find.text('Je suis là'), findsNWidgets(2));
    expect(find.textContaining('09 h 05'), findsOneWidget);
  });
}
