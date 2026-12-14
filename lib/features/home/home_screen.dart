import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Contact = ({String id, String peer});
typedef Received = ({String peer, DateTime sent});
typedef Inbox = ({List<Contact> contacts, Received? latest});

class TesouIdentity {
  SupabaseClient get _db => Supabase.instance.client;

  Future<String> loadCode() async {
    if (_db.auth.currentUser == null) {
      await _db.auth.signInAnonymously(
        data: const {'display_name': 'Utilisateur TesOu'},
      );
    }
    final user = _db.auth.currentUser;
    if (user == null) throw StateError('Identité indisponible');
    final profile = await _db
        .from('profiles')
        .select('pairing_code')
        .eq('user_id', user.id)
        .single();
    final code = profile['pairing_code'] as String;
    if (code.trim().isEmpty) throw StateError('Code indisponible');
    return code;
  }

  Future<void> connect(String code) async {
    await _db.rpc('connect_by_code', params: {'code': code});
  }

  Future<Inbox> refresh() async {
    final me = _db.auth.currentUser!.id;
    final links = await _db.from('connections').select('id,user_a,user_b')
        .or('user_a.eq.$me,user_b.eq.$me').order('created_at');
    final contacts = [
      for (final row in links)
        (id: row['id'] as String,
         peer: (row['user_a'] == me ? row['user_b'] : row['user_a']) as String),
    ];
    final row = await _db.from('signals').select('sender_id,sent_at')
        .eq('recipient_id', me).eq('type', 'here')
        .order('sent_at', ascending: false).limit(1).maybeSingle();
    return (
      contacts: contacts,
      latest: row == null ? null : (
        peer: row['sender_id'] as String,
        sent: DateTime.parse(row['sent_at'] as String).toLocal(),
      ),
    );
  }

  Future<void> sendHere(String peer) async {
    await _db.from('signals').insert({
      'sender_id': _db.auth.currentUser!.id,
      'recipient_id': peer,
      'type': 'here',
    });
  }

}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.identity});

  final TesouIdentity? identity;


  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _codeController = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  List<Contact> _contacts = [];
  Received? _latest;
  bool _busy = false;
  bool _offline = false;
  bool _sending = false;
  String? _result;
  String? _selected;
  String _ref(Contact contact) => contact.id.substring(0, 8).toUpperCase();

  void _start() {
    _clock?.cancel();
    _refresh();
    _clock = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  Future<void> _refresh() async {
    if (_busy || _pairingCode == null) return;
    _busy = true;
    try {
      final inbox = await _identity.refresh().timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() {
        _offline = false;
        _contacts = inbox.contacts;
        _latest = inbox.latest;
        if (!_contacts.any((c) => c.id == _selected)) _selected = null;
      });
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    } finally {
      _busy = false;
    }
  }

  Timer? _clock;
  bool _loading = true;
  String? _pairingCode;
  String? _error;

  late final _identity = widget.identity ?? TesouIdentity();
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => _clock?.cancel(),
      onResume: _start,
    );
    _prepareIdentity();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _lifecycle.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _prepareIdentity() async {
    try {
      setState(() {
        _loading = true;
        _error = null;
      });
      final code = await _identity.loadCode();
      if (!mounted) return;
      setState(() {
        _pairingCode = code;
        _start();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Connexion TesOu impossible pour le moment.';
        _loading = false;
      });
    }
  }

  Future<void> _connectByCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || _connecting) return;
    setState(() => _connecting = true);
    try {
      await _identity.connect(code);
      if (!mounted) return;
      _codeController.clear();
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Proche associé avec succès.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code introuvable ou association impossible.')));
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _markHere() async {
    final contact = _contacts.where((c) => c.id == _selected).firstOrNull;
    if (contact == null || _sending || _offline) return;
    setState(() {
      _sending = true;
      _result = null;
    });
    try {
      await _identity.sendHere(contact.peer).timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() => _result = 'Signe envoyé au duo ${_ref(contact)}.');
    } catch (_) {
      if (mounted) setState(() => _result = 'Envoi non confirmé. Vérifie ta connexion.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String get _received {
    final message = _latest;
    if (message == null) return 'Aucun signe reçu pour le moment.';
    final from = _contacts.where((c) => c.peer == message.peer).firstOrNull;
    final date = message.sent;
    String two(int value) => value.toString().padLeft(2, '0');
    final source = from == null ? 'Ancien duo' : 'Duo ${_ref(from)}';
    return '$source • « Je suis là » le ${two(date.day)}/${two(date.month)}/'
        '${date.year} à ${two(date.hour)} h ${two(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('T’es où ?', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
                    Text('Je suis là.', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  ])),
                  const _BalloonMascot(),
                ]),
                const SizedBox(height: 18),
                Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Mon identité TesOu', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_loading) const LinearProgressIndicator()
                  else if (_error != null) ...[
                    Text(_error!),
                    TextButton(onPressed: _prepareIdentity, child: const Text('Réessayer')),
                  ]
                  else ...[
                    const Text('Mon code à partager :'),
                    const SizedBox(height: 4),
                    SelectableText(_pairingCode ?? '—', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, letterSpacing: 3)),
                    const SizedBox(height: 14),
                    TextField(enabled: !_connecting, controller: _codeController, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Code d’un proche', border: OutlineInputBorder())),
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(onPressed: _connecting ? null : _connectByCode, icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('Associer ce proche')),
                  ],
                ]))),
                const SizedBox(height: 20),
                if (_pairingCode != null) ...[
                  if (_offline)
                    const Text('Connexion interrompue. Affichage du dernier état connu.'),
                  if (_contacts.isEmpty)
                    const Text('Associe un proche pour lui envoyer un signe.')
                  else ...[
                    const Text('Choisis le duo dont vous avez vérifié ensemble le numéro.'),
                    Wrap(spacing: 8, children: [
                      for (final contact in _contacts)
                        ChoiceChip(
                          label: Text('Duo ${_ref(contact)}'),
                          selected: _selected == contact.id,
                          onSelected: _sending ? null : (selected) {
                            setState(() {
                              _selected = selected ? contact.id : null;
                              _result = null;
                            });
                          },
                        ),
                    ]),
                    FilledButton.icon(
                      onPressed: _selected == null || _sending || _offline ? null : _markHere,
                      icon: const Icon(Icons.favorite_rounded),
                      label: Text(_sending ? 'Envoi…' : 'Je suis là'),
                    ),
                    if (_result != null) Text(_result!, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 16),
                  Text('Dernier signe reçu', style: theme.textTheme.titleMedium),
                  Semantics(liveRegion: true, child: Text(_received)),
                  const Text('Actualisation toutes les 10 secondes quand TesOu est ouvert.'),
                  const SizedBox(height: 20),
                ],
                Text('Rassurer plutôt que surveiller.', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BalloonMascot extends StatelessWidget {
  const _BalloonMascot();
  @override
  Widget build(BuildContext context) => Semantics(label: 'Ballon rouge, mascotte de TesOu', image: true, child: SizedBox(width: 68, height: 92, child: CustomPaint(painter: _BalloonPainter())));
}

class _BalloonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 128;
    final scaleY = size.height / 174;
    canvas.save(); canvas.scale(scaleX, scaleY);
    final balloonPaint = Paint()..color = const Color(0xFFD64045);
    final highlightPaint = Paint()..color = Colors.white.withValues(alpha: 0.65)..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round;
    final stringPaint = Paint()..color = const Color(0xFF625B61)..style = PaintingStyle.stroke..strokeWidth = 2.5;
    const center = Offset(64, 57);
    canvas.drawOval(Rect.fromCenter(center: center, width: 102, height: 114), balloonPaint);
    final knot = Path()..moveTo(center.dx, 112)..lineTo(center.dx - 8, 125)..lineTo(center.dx + 8, 125)..close();
    canvas.drawPath(knot, balloonPaint);
    canvas.drawArc(Rect.fromLTWH(center.dx - 31, 20, 24, 45), 3.2, 1.25, false, highlightPaint);
    final string = Path()..moveTo(center.dx, 125)..cubicTo(center.dx - 17, 140, center.dx + 18, 152, center.dx, 174);
    canvas.drawPath(string, stringPaint); canvas.restore();
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
