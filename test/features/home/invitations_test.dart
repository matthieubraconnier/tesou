import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesou/features/home/home_screen.dart';
import 'package:tesou/features/home/invitations.dart';

final _token = List.filled(64, 'a').join();
final _url = Uri.parse(
  'https://tesou-invitations.vercel.app/invitation#$_token',
);

class _FakeInvitations extends Invitations {
  _FakeInvitations() : super(ensureProfile: () async => 'PAIRING');

  final issued = <String>[];
  final previewed = <String>[];
  final accepted = <String>[];
  bool unavailable = false;

  @override
  Future<Uri> issue(String name) async {
    issued.add(name);
    return _url;
  }

  @override
  Future<String> preview(String token) async {
    previewed.add(token);
    if (unavailable) throw const InvitationUnavailable();
    return 'Camille';
  }

  @override
  Future<void> accept(String token) async => accepted.add(token);
}

class _Identity extends TesouIdentity {
  @override
  Future<String> loadCode() async => 'PAIRING';

  @override
  Future<Inbox> refresh() async => (
    code: 'PAIRING',
    contacts: <Contact>[],
    latest: <String, Received>{},
    questions: <String, Received>{},
    incoming: <String, Received>{},
    outgoing: <String, Received>{},
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('only accepts invitation links on the expected HTTPS origin', () {
    expect(invitationToken(_url), _token);
    for (final invalid in [
      'http://tesou-invitations.vercel.app/invitation#$_token',
      'https://tesou-invitations.vercel.app.example.org/invitation#$_token',
      'https://tesou-invitations.vercel.app@elsewhere.test/invitation#$_token',
      'https://tesou-invitations.vercel.app:8443/invitation#$_token',
      'https://tesou-invitations.vercel.app/other#$_token',
      'https://tesou-invitations.vercel.app/invitation?next=x#$_token',
      'https://tesou-invitations.vercel.app/invitation#invalid',
    ]) {
      expect(invitationToken(Uri.parse(invalid)), isNull);
    }
  });

  testWidgets('a link waits for explicit acceptance before creating the duo', (
    tester,
  ) async {
    final service = _FakeInvitations();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          identity: _Identity(),
          invitations: service,
          initialInvitation: _url,
          invitationLinks: Stream.value(_url),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Camille t’invite à former un duo.'), findsOneWidget);
    expect(service.previewed, [_token]);
    expect(service.accepted, isEmpty);
    await tester.tap(find.text('Accepter'));
    await tester.pumpAndSettle();
    expect(service.accepted, [_token]);
    expect(find.text('Proche associé avec succès.'), findsOneWidget);
    expect(find.text('Inviter un proche'), findsOneWidget);
  });

  testWidgets('an unavailable invitation cannot be accepted', (tester) async {
    final service = _FakeInvitations()..unavailable = true;
    await tester.pumpWidget(
      MaterialApp(
        home: AcceptInvitationPage(invitations: service, token: _token),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Accepter'), findsNothing);
    expect(find.textContaining('Demande un nouveau lien'), findsOneWidget);
    expect(service.accepted, isEmpty);
  });

  testWidgets('receives an invitation while TesOu is already open', (
    tester,
  ) async {
    final service = _FakeInvitations();
    final links = StreamController<Uri>();
    addTearDown(links.close);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          identity: _Identity(),
          invitations: service,
          invitationLinks: links.stream,
        ),
      ),
    );
    await tester.pumpAndSettle();
    links.add(_url.replace(host: 'elsewhere.test'));
    await tester.pumpAndSettle();
    expect(service.previewed, isEmpty);
    links.add(_url);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    expect(service.previewed, [_token]);
    expect(service.accepted, isEmpty);
  });

  testWidgets('sharing a link and showing its QR use one invitation', (
    tester,
  ) async {
    final service = _FakeInvitations();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('tesou/invitations');
    final shared = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'share');
      shared.add(call.arguments as String);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(home: InviteContactPage(invitations: service)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Camille');
    await tester.pump();
    await tester.tap(find.text('Partager le lien'));
    await tester.pumpAndSettle();
    expect(shared, hasLength(1));
    await tester.tap(find.text('Afficher le QR code'));
    await tester.pumpAndSettle();
    expect(service.issued, ['Camille']);
    expect(shared.single, contains(_url.toString()));
    expect(find.bySemanticsLabel('QR code d’invitation'), findsOneWidget);
  });
}
