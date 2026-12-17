import 'package:flutter_test/flutter_test.dart';
import 'package:tesou/features/home/signal_delivery.dart';

void main() {
  test('une réponse perdue ne provoque aucune seconde écriture', () async {
    final writes = <String>[];
    final result = await recordSign(
      insert: (id) async {
        writes.add(id);
        throw StateError('réponse perdue');
      },
      exists: (id) async => writes.single == id,
    );
    expect(writes, [result]);
    expect(result, matches(RegExp(r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$')));
  });

  test('aucun succès si le signe reste introuvable', () async {
    await expectLater(recordSign(
      insert: (_) async => throw StateError('réseau'),
      exists: (_) async => false,
    ), throwsStateError);
  });

  test('deux envois volontaires ont deux identifiants distincts', () async {
    Future<String> send() => recordSign(
      insert: (_) async {},
      exists: (_) async => fail('lecture inutile'),
    );
    expect(await send(), isNot(await send()));
  });
}
