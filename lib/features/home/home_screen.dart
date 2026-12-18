import 'dart:async';

import 'groups.dart';
import 'portrait.dart';
import 'mural.dart';
import 'settings_cards.dart';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:tesou/features/home/invitations.dart';
import 'package:tesou/features/home/notifications.dart';
import 'package:tesou/features/home/temporary_point.dart';
import 'package:tesou/features/home/recovery.dart';
import 'package:tesou/features/home/signal_delivery.dart';

enum Sign {
  hello('hello', 'Coucou', Icons.waving_hand_rounded, Color(0xFFFFCF68)),
  here('here', 'Je suis là', Icons.favorite_rounded, Color(0xFFFFA89F)),
  leaving('leaving', 'Je pars', Icons.directions_walk_rounded, Color(0xFFA8D9FF)),
  arrived('arrived', 'Bien arrivé', Icons.home_rounded, Color(0xFF96E4C8)),
  question('where_are_you', 'T’es où ?', Icons.help_outline_rounded, Color(0xFFFFCF68)),
  home('at_home', 'À la maison', Icons.home_rounded, Color(0xFF96E4C8)),
  school('at_school', 'À l’école', Icons.school_rounded, Color(0xFFFFCF68)),
  onWay('on_my_way', 'Je suis en chemin', Icons.directions_walk_rounded, Color(0xFFA8D9FF));

  static const quick = [hello, here, leaving, arrived];
  static const answers = [here, home, school, onWay];

  const Sign(this.wire, this.label, this.icon, this.tint);
  final String wire;
  final String label;
  final IconData icon;
  final Color tint;

  static Sign decode(String value) => values.firstWhere((s) => s.wire == value);
}

typedef Contact = ({String id, String peer});
typedef JournalEntry = ({bool mine, DateTime sent, Sign sign});
typedef Received = ({String peer, DateTime sent, Sign sign});
typedef Inbox = ({
  String? code,
  List<Contact> contacts,
  Map<String, Received> latest,
  Map<String, Received> questions,
  Map<String, Received> incoming,
  Map<String, Received> outgoing,
});

class TesouIdentity {
  SupabaseClient get _db => Supabase.instance.client;

  Future<AuthResponse>? _signIn;

  Future<String> loadCode() async {
    if (_db.auth.currentUser == null) {
      // A retry after a timeout must not create another anonymous session.
      _signIn ??= _db.auth.signInAnonymously(
        data: const {'display_name': 'Utilisateur TesOu'},
      ).whenComplete(() { _signIn = null; });
      await _signIn;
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

  Future<String> disconnect(Contact contact) async =>
      await _db.rpc<String>('disconnect_duo', params: {
        'duo': contact.id, 'expected_peer': contact.peer,
      });

  Future<void> connect(String code) async {
    await _db.rpc('connect_by_code', params: {'code': code});
  }

  Future<Inbox> refresh() async {
    final rows = await _db.rpc<List<dynamic>>('duo_summary_v3');
    final contacts = <Contact>[];
    final latest = <String, Received>{};
    final questions = <String, Received>{};
    final incoming = <String, Received>{};
    final outgoing = <String, Received>{};
    for (final row in rows) {
      final peer = row['peer'] as String;
      contacts.add((id: row['duo_id'] as String, peer: peer));
      void readSign(String prefix, Map<String, Received> target) {
        final kind = row['${prefix}_kind'] as String?;
        if (kind == null) return;
        target[peer] = (
          peer: peer,
          sign: Sign.decode(kind),
          sent: DateTime.parse(row['${prefix}_at'] as String).toLocal(),
        );
      }
      readSign('last', latest);
      if (row['question_at'] case final String time) {
        questions[peer] = (peer: peer, sign: Sign.question, sent: DateTime.parse(time).toLocal());
      }
      readSign('incoming', incoming);
      readSign('outgoing', outgoing);
    }
    return (
      code: await loadCode(),
      contacts: contacts,
      latest: latest,
      questions: questions,
      incoming: incoming,
      outgoing: outgoing,
    );
  }

  Future<List<JournalEntry>> journal(String peer) async {
    final me = _db.auth.currentUser?.id;
    if (me == null) throw StateError('Identité indisponible');
    final rows = await _db
        .from('signals')
        .select('sender_id,type,sent_at')
        .or('and(sender_id.eq.$me,recipient_id.eq.$peer),'
            'and(sender_id.eq.$peer,recipient_id.eq.$me)')
        .inFilter('type', Sign.values.map((sign) => sign.wire).toList())
        .order('sent_at', ascending: false)
        .order('id', ascending: false)
        .limit(30);
    return [
      for (final row in rows)
        (
          mine: row['sender_id'] == me,
          sent: DateTime.parse(row['sent_at'] as String).toLocal(),
          sign: Sign.decode(row['type'] as String),
        ),
    ];
  }

  Future<void> sendSign(String peer, Sign sign) async {
    final me = _db.auth.currentUser!.id;
    final signal = await recordSign(
      insert: (id) async {
        await _db.from('signals').insert({
          'id': id, 'sender_id': me, 'recipient_id': peer, 'type': sign.wire,
        });
      },
      exists: (id) async {
        final row = await _db.from('signals').select('id')
            .eq('id', id).eq('sender_id', me).eq('recipient_id', peer)
            .eq('type', sign.wire).maybeSingle();
        return row != null;
      },
    );
    unawaited(notifyHere(_db, signal));
  }

}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.identity,
    this.points,
    this.pushDevice,
    this.invitationLinks,
    this.initialInvitation,
    this.invitations,
  });
  final TemporaryPoint? points;
  final PushDevice? pushDevice;
  final TesouIdentity? identity;
  final Stream<Uri>? invitationLinks;
  final Uri? initialInvitation;
  final Invitations? invitations;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _codeController = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  List<Contact> _contacts = [];
  Groups _groups = {};
  String? _filter;
  bool _savingGroup = false;

  void _loadGroups(SharedPreferences prefs) {
    _groups = readGroups(prefs, _contacts.map((c) => c.id).toSet());
    if (!_groups.containsKey(_filter)) _filter = null;
  }

  Future<void> _editGroup([String? original]) async {
    final snapshot = _contacts.toSet();
    final groups = await editGroup(context, _groups, {
      for (final c in snapshot)
        c.id: _names.containsKey(c.id) ? '${_name(c)} · ${_ref(c)}' : _name(c),
    }, original);
    if (!mounted || groups == null) return;
    setState(() => _savingGroup = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      if (!_contacts.toSet().containsAll(snapshot) || !await saveGroups(prefs, groups)) {
        throw StateError('Groupe indisponible');
      }
      if (mounted) setState(() => _loadGroups(prefs));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Groupe non enregistré. Vérifie tes proches et réessaie.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _savingGroup = false);
    }
  }

  void _filterBy(String? name) {
    setState(() {
      _filter = name;
      _selected = null;
      _result = null;
    });
  }

  Map<String, Received> _latest = {};
  Map<String, Received> _questions = {};
  Map<String, Received> _incoming = {};
  Map<String, Received> _outgoing = {};
  bool _refreshAgain = false;

  Contact? get _recipient => _contacts.where((c) => c.id == _selected).firstOrNull;
  bool _busy = false;
  bool _offline = false;
  bool _hasInbox = false;
  bool _sending = false;
  bool _confirmingPoint = false;
  final _answered = <String, int>{};
  String _answerKey(Contact c) => 'tesou.answer.${c.id}';

  bool _hasQuestion(Contact contact) {
    final last = _questions[contact.peer];
    return last != null && last.sign == Sign.question &&
        _answered[contact.id] != last.sent.microsecondsSinceEpoch;
  }

  Future<void> _rememberAnswer(Contact contact, Received question) async {
    final time = question.sent.microsecondsSinceEpoch;
    _answered[contact.id] = time;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setInt(_answerKey(contact), time)) {
        throw StateError('Préférence indisponible');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Réponse envoyée. Son statut pourrait disparaître au redémarrage.'),
        ));
      }
    }
  }
  String? _result;
  String? _selected;
  final _names = <String, String>{};
  String _key(Contact c) => 'tesou.duo.${c.id}';
  String _name(Contact c) => _names[c.id] ?? 'Duo ${_ref(c)}';

  final _portraits = <String, String>{};
  String _portraitKey(Contact contact) => '$portraitPrefix${contact.id}';

  Future<void> _personalize(Contact contact) async {
    final choice = await editPortrait(context, _name(contact), _portraits[contact.id]);
    if (choice == null || !mounted || !_contacts.contains(contact)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || !_contacts.contains(contact)) return;
      final key = _portraitKey(contact);
      final saved = choice.isEmpty ? await prefs.remove(key) : await prefs.setString(key, choice);
      if (!saved) throw StateError('Stockage indisponible');
      if (!mounted || !_contacts.contains(contact)) return;
      setState(() {
        if (choice.isEmpty) {
          _portraits.remove(contact.id);
        } else {
          _portraits[contact.id] = choice;
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de conserver ce portrait.')),
        );
      }
    }
  }

  Future<void> _rename(Contact contact) async {
    var value = _names[contact.id] ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text('Duo ${_ref(contact)}'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Vérifiez ensemble ce numéro. Le prénom reste sur ce téléphone.'),
            TextFormField(
              initialValue: value,
              autofocus: true,
              maxLength: 30,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Prénom ou surnom'),
              onChanged: (text) => value = text,
              onFieldSubmitted: (text) => Navigator.pop(dialog, text.trim()),
            ),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(dialog, value.trim()), child: const Text('Enregistrer')),
        ],
      ),
    );
    if (result == null || !mounted || !_contacts.contains(contact)) return;
    if (result.isNotEmpty && _names.entries.any((e) =>
        e.key != contact.id && e.value.toLowerCase() == result.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ce prénom est déjà utilisé. Choisis un surnom.')),
      );
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = result.isEmpty
          ? await prefs.remove(_key(contact))
          : await prefs.setString(_key(contact), result);
      if (!saved) throw StateError('Stockage indisponible');
      if (!mounted) return;
      setState(() {
        if (result.isEmpty) {
          _names.remove(contact.id);
        } else {
          _names[contact.id] = result;
        }
        _result = null;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Impossible de conserver ce prénom.")),
        );
      }
    }
  }

  String _ref(Contact contact) => contact.id.substring(0, 8).toUpperCase();

  void _start() {
    _clock?.cancel();
    _refresh();
    _clock = Timer.periodic(const Duration(seconds: 10), (_) => _refresh());
  }

  MaterialPageRoute<void>? _journalRoute;
  Contact? _journalContact;

  Future<void> _openJournal(Contact contact) async {
    if (_journalRoute != null || !_contacts.contains(contact)) return;
    final name = _name(contact);
    final route = MaterialPageRoute<void>(
      builder: (_) => _Journal(
        name: name,
        load: () => _identity.journal(contact.peer),
      ),
    );
    _journalRoute = route;
    _journalContact = contact;
    try {
      await Navigator.of(context).push(route);
    } finally {
      _journalRoute = null;
      _journalContact = null;
    }
  }

  void _closeStaleJournal() {
    final route = _journalRoute;
    if (route == null || !route.isActive || _contacts.contains(_journalContact)) return;
    Navigator.of(context).removeRoute(route);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Ce duo a changé. Le journal a été fermé.'),
    ));
  }

  Future<void> _refresh() async {
    if (_pairingCode == null) return;
    if (_busy) {
      _refreshAgain = true;
      return;
    }
    _busy = true;
    final revision = _revision;
    try {
      final inbox = await _identity.refresh().timeout(const Duration(seconds: 15));
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || revision != _revision || (_confirmCode && _connecting)) return;
      setState(() {
        if (inbox.code != null) _confirmCode = false;
        _names.clear();
        _portraits.clear();
        for (final contact in inbox.contacts) {
          final portrait = prefs.getString(_portraitKey(contact));
          if (portrait != null) _portraits[contact.id] = portrait;
          final saved = prefs.getInt(_answerKey(contact));
          if (saved != null) _answered.putIfAbsent(contact.id, () => saved);
          final name = prefs.getString(_key(contact));
          if (name != null) _names[contact.id] = name;
        }
        if (inbox.code != null && inbox.code != _pairingCode) {
          _selected = null;
          _result = null;
          _pairingCode = inbox.code;
        }
        _hasInbox = true;
        _offline = false;
        _contacts = inbox.contacts;
        _loadGroups(prefs);
        _latest = inbox.latest;
        _questions = inbox.questions;
        _incoming = inbox.incoming;
        _outgoing = inbox.outgoing;
        if (!_contacts.any((c) => c.id == _selected)) {
          _selected = null;
          _result = null;
        }
        _answered.removeWhere((id, _) => !_contacts.any((c) => c.id == id));
      });
      final active = _contacts.map(_portraitKey).toSet();
      for (final key in prefs.getKeys().where((k) => k.startsWith(portraitPrefix) && !active.contains(k))) {
        unawaited(prefs.remove(key).catchError((_) => false));
      }
      _closeStaleJournal();
      unawaited(_syncPoints());
    } catch (_) {
      if (mounted) setState(() => _offline = true);
    } finally {
      _busy = false;
      if (_refreshAgain && mounted) {
        _refreshAgain = false;
        unawaited(_refresh());
      }
    }
  }

  Timer? _clock;
  bool _loading = true;
  String? _pairingCode;
  String? _error;

  late final _identity = widget.identity ?? TesouIdentity();
  late final _invitations = widget.invitations ??
      Invitations(ensureProfile: _identity.loadCode);
  StreamSubscription<Uri>? _invitationSubscription;
  String? _pendingInvitation;
  String? _openInvitation;
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => _clock?.cancel(),
      onResume: _start,
    );
    _prepareIdentity();
    _invitationSubscription = widget.invitationLinks?.listen(
      _receiveInvitation,
      onError: (Object _) {},
    );
    if (widget.initialInvitation case final link?) _receiveInvitation(link);
  }

  @override
  void dispose() {
    _clock?.cancel();
    unawaited(_invitationSubscription?.cancel());
    _lifecycle.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _receiveInvitation(Uri link) {
    final token = invitationToken(link);
    if (token == null || token == _openInvitation) return;
    _pendingInvitation = token;
    // A cold-start link can arrive before the first Navigator frame.
    scheduleMicrotask(() {
      if (mounted) unawaited(_showInvitation());
    });
  }

  Future<void> _showInvitation() async {
    final token = _pendingInvitation;
    if (token == null || _openInvitation != null) return;
    _pendingInvitation = null;
    _openInvitation = token;
    try {
      final accepted = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => AcceptInvitationPage(
          invitations: _invitations,
          token: token,
        ),
      ));
      if (mounted && accepted == true) {
        _navigate(1);
        unawaited(_refresh());
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Proche associé avec succès.'),
        ));
      }
    } finally {
      _openInvitation = null;
      if (mounted && _pendingInvitation != null) unawaited(_showInvitation());
    }
  }

  void _inviteContact() {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => InviteContactPage(invitations: _invitations),
    ));
  }

  Future<void> _prepareIdentity() async {
    try {
      setState(() {
        _loading = true;
        _error = null;
      });
      final code = await _identity.loadCode().timeout(const Duration(seconds: 15));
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

  Future<void> _recovery() async {
    final restored = await Navigator.push<String>(context, MaterialPageRoute(
      builder: (_) => RecoveryPage(canRestore: _contacts.isEmpty && _latest.isEmpty),
    ));
    if (!mounted) return;
    if (restored != null) {
      setState(() {
        _selected = null;
        _result = null;
        _pairingCode = restored;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Transfert réussi. Crée un nouveau code de secours.'),
      ));
    }
    await _prepareIdentity();
  }

  int _revision = 0;
  bool _confirmCode = false;

  Future<void> _disconnect(Contact contact) async {
    if (_connecting || _offline) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Retirer ${_name(contact)} ?'),
        content: Text('Duo ${_ref(contact)}\n\n'
            'Vous ne pourrez plus vous envoyer de signes. Ton code de partage changera pour tout le monde. '
            'Tes autres duos et ton code de secours restent valables.\n\n'
            'Les anciens signes restent conservés et peuvent réapparaître si vous reformez un duo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Retirer')),
        ],
      ),
    );
    if (!mounted || confirmed != true || !_contacts.contains(contact) || _connecting) return;
    setState(() {
      _connecting = true;
      _confirmCode = true;
      _revision++;
    });
    try {
      final code = await _identity.disconnect(contact).timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() {
        _revision++;
        _pairingCode = code;
        _confirmCode = false;
        _selected = null;
        _result = null;
        _contacts = _contacts.where((c) => c.id != contact.id).toList();
        for (final ids in _groups.values) {
          ids.remove(contact.id);
        }
        _groups.removeWhere((_, ids) => ids.isEmpty);
        _portraits.remove(contact.id);
        _names.remove(contact.id);
        _answered.remove(contact.id);
        _latest.remove(contact.peer);
        _questions.remove(contact.peer);
        _incoming.remove(contact.peer);
        _outgoing.remove(contact.peer);
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Duo retiré. Ton code de partage a changé.'),
      ));
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_portraitKey(contact));
        await prefs.remove(_key(contact));
        await prefs.remove(_answerKey(contact));
        await saveGroups(prefs, _groups);
      } catch (_) {
        // The server already confirmed removal. Do not retry the operation.
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Retrait non confirmé. Vérifie la liste de tes proches.'),
      ));
    } finally {
      if (mounted) {
        setState(() => _connecting = false);
        unawaited(_refresh());
      }
    }
  }

  Future<void> _connectByCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty || _connecting) return;
    setState(() => _connecting = true);
    try {
      await _identity.connect(code).timeout(const Duration(seconds: 15));
      if (!mounted) return;
      _codeController.clear();
      _refresh();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Proche associé avec succès.')));
    } on TimeoutException {
      if (!mounted) return;
      unawaited(_refresh());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Association non confirmée. Vérifie tes proches avant de réessayer.'),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code introuvable ou association impossible.')));
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  final _notificationsKey = GlobalKey();
  int _tab = 0;


  void _navigate(int tab) {
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = tab;
      _filter = null;
      _selected = null;
      _result = null;

    });
  }

  void _choose(Contact? contact) {
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = 0;
      _selected = contact?.id;
      _result = null;
    });
  }

  String _tripLabel(Received trip) {
    final date = trip.sent;
    String two(int value) => value.toString().padLeft(2, '0');
    final label = trip.sign == Sign.leaving ? 'Départ signalé' : 'Arrivée signalée';
    return '$label le ${two(date.day)}/${two(date.month)}/${date.year} à '
        '${two(date.hour)} h ${two(date.minute)}';
  }

  Future<void> _send(Sign sign, {Received? replyTo}) async {
    final contact = _contacts.where((c) => c.id == _selected).firstOrNull;
    if (contact == null || _sending || _offline) return;
    setState(() {
      _sending = true;
      _result = null;
    });
    try {
      await _identity.sendSign(contact.peer, sign).timeout(const Duration(seconds: 15));
      if (replyTo != null) await _rememberAnswer(contact, replyTo);
      if (!mounted || _recipient?.peer != contact.peer) return;
      if (sign == Sign.leaving || sign == Sign.arrived) {
        unawaited(_refresh());
      }
      setState(() => _result = _names.containsKey(contact.id)
          ? '« ${sign.label} » envoyé à ${_name(contact)}.'
          : '« ${sign.label} » envoyé au duo ${_ref(contact)}.');
    } catch (_) {
      if (mounted) setState(() => _result = 'Envoi non confirmé. Consulte le journal avant de renvoyer ce signe.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  late final TemporaryPoint? _points = widget.points ??
      (widget.identity == null && supportsPush ? TemporaryPoint() : null);
  List<PointStatus> _activePoints = [];
  int _pointRequest = 0;

  Future<void> _syncPoints() async {
    final service = _points;
    if (service == null) return;
    final request = ++_pointRequest;
    try {
      final rows = _contacts.isEmpty ? <PointStatus>[] : await service.status();
      if (mounted && request == _pointRequest) setState(() => _activePoints = List.of(rows));
    } catch (_) {
      // Preserve the revoke action during a network interruption.
    }
  }

  Future<bool> _confirmPoint(String title, String detail, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true, title: Text(title), content: Text(detail),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
          ],
        ),
      ) == true;

  void _pointMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _shareOnce(Contact sender, Received question) async {
    bool current() => mounted && !_offline && _recipient == sender &&
        _questions[sender.peer] == question && _hasQuestion(sender) &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    setState(() => _sending = true);
    var attempted = false;
    try {
      if (!current()) return;
      final fix = await _points!.locate();
      if (!current() || fix == null) {
        _pointMessage('Position indisponible ou demande modifiée. Rien envoyé.');
        return;
      }
      setState(() => _confirmingPoint = true);
      final send = await _confirmPoint(
        'Partager avec ${_name(sender)} ?',
        'Un seul point fixe pendant 15 minutes. Précision estimée à ${fix.accuracy.ceil()} m. '
        'Tu peux retirer le point. Une carte externe peut en conserver une copie. '
        'Seul « Je suis là » restera dans le journal.',
        'Partager 15 min',
      );
      if (!mounted) return;
      setState(() => _confirmingPoint = false);
      if (!send) return;
      if (!current() || DateTime.now().difference(fix.taken).abs() > const Duration(minutes: 1)) {
        _pointMessage('Point ou demande à actualiser. Rien envoyé.');
        return;
      }
      attempted = true;
      await _points.share(sender.id, sender.peer, fix);
      if (!mounted) return;
      setState(() {
        _pointRequest++;
        _activePoints = [
          for (final item in _activePoints) if (!item.mine || item.duo != sender.id) item,
          (duo: sender.id, mine: true, expires: DateTime.now().add(const Duration(minutes: 15))),
        ];
      });
      await _rememberAnswer(sender, question);
      _pointMessage('Point partagé pour 15 minutes.');
    } catch (_) {
      _pointMessage(attempted ? 'Partage non confirmé. Vérifie le partage au retour du réseau.'
          : 'Position indisponible. Rien envoyé.');
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _confirmingPoint = false;
        });
        if (attempted) unawaited(_syncPoints());
      }
    }
  }

  Future<void> _usePoint(PointStatus point, Contact contact) async {
    if (_sending) return;
    if (!point.mine && !await _confirmPoint('Ouvrir la carte ?',
        'Le point de ${_name(contact)} sera transmis à ton application de cartes. Elle peut le conserver.',
        'Ouvrir')) {
      return;
    }
    if (!mounted || !_contacts.contains(contact) || _sending) return;
    setState(() => _sending = true);
    try {
      if (point.mine) {
        await _points!.revoke(contact.id);
        if (mounted) setState(() => _activePoints.remove(point));
        _pointMessage('Partage retiré.');
      } else {
        final opened = await _points!.open(contact.id, contact.peer,
            () => mounted && _contacts.contains(contact) &&
                WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);
        if (!opened) _pointMessage('Ce point n’est plus disponible ou aucune carte n’est installée.');
      }
    } catch (_) {
      _pointMessage(point.mine ? 'Retrait non confirmé. Le point peut rester accessible jusqu’à expiration.'
          : 'Carte indisponible.');
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        unawaited(_syncPoints());
      }
    }
  }

  Widget _pointBar(PointStatus point, Contact contact) {
    final time = TimeOfDay.fromDateTime(point.expires).format(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.location_on_outlined),
      title: Text(point.mine ? 'Point partagé avec ${_name(contact)}' : 'Point de ${_name(contact)}'),
      subtitle: Text('Expiration à $time'),
      trailing: TextButton(
        onPressed: _sending ? null : () => _usePoint(point, contact),
        child: Text(point.mine ? 'Retirer' : 'Carte'),
      ),
    );
  }


  Future<void> _answer(Contact sender, Received question) async {
    final snapshot = _latest[sender.peer];
    final answer = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFFFFF9F2),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionMural('Un petit signe'),
              Semantics(
                header: true,
                child: Text(
                  'Répondre à ${_name(sender)}',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Choisis un message si tu le souhaites. Les quatre messages ne partagent pas ta position.',
              ),
              const SizedBox(height: 16),
              for (final sign in Sign.answers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: Color(0xFFE6DFD6)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: sign.tint,
                        child: Icon(sign.icon, color: _ink),
                      ),
                      title: Text(
                        sign.label,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      trailing: const Icon(
                        Icons.arrow_forward_rounded,
                        color: Color(0xFFBB1420),
                      ),
                      onTap: () => Navigator.pop(context, sign),
                    ),
                  ),
                ),
              if (_points != null) ...[
                const Divider(height: 24),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  leading: const Icon(
                    Icons.location_on_outlined,
                    color: Color(0xFFBB1420),
                  ),
                  title: const Text('Partager ma position'),
                  subtitle: const Text(
                    'Un point fixe · 15 min · confirmation avant envoi',
                  ),
                  onTap: () => Navigator.pop(context, 'point'),
                ),
              ],
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Pas maintenant'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || answer == null) return;
    if (_offline ||
        _sending ||
        _latest[sender.peer] != snapshot ||
        _questions[sender.peer] != question ||
        !_contacts.contains(sender) ||
        (_recipient != null && _recipient != sender)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La situation a changé. Aucun message envoyé. Vérifie ton duo.',
          ),
        ),
      );
      return;
    }
    setState(() {
      _filter = null;
      _selected = sender.id;
    });
    if (answer is Sign) {
      await _send(answer, replyTo: question);
    } else if (answer == 'point') {
      await _shareOnce(sender, question);
    }
  }

  Widget _lastSign() {
    final recipient = _recipient;
    final message = recipient == null
        ? _latest.values.fold<Received?>(null, (best, next) =>
            best == null || next.sent.isAfter(best.sent) ? next : best)
        : _latest[recipient.peer];
    final from = recipient ?? _contacts.where((c) => c.peer == message?.peer).firstOrNull;
    final date = message?.sent;
    final question = from == null ? null : _questions[from.peer];
    String two(int value) => value.toString().padLeft(2, '0');
    final today = DateTime.now();
    String stamp(DateTime day) {
      final label = DateUtils.isSameDay(today, day) ? 'Aujourd’hui'
          : '${two(day.day)}/${two(day.month)}/${day.year}';
      return '$label à ${two(day.hour)} h ${two(day.minute)}';
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(from == null ? 'Dernier signe reçu' : 'Dernier signe de ${_name(from)}',
          style: const TextStyle(color: Color(0xFFFFCF68), fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Semantics(liveRegion: true, child: message == null || date == null
            ? const Text('Aucun signe reçu pour le moment.', style: TextStyle(color: Colors.white))
            : Row(children: [
                Icon(message.sign.icon, size: 38, color: message.sign.tint),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(message.sign.label, key: const ValueKey('received-sign'),
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                  Text(stamp(date), style: const TextStyle(color: Colors.white, fontSize: 15)),
                ])),
              ])),
        if (from != null && question != null && _hasQuestion(from)) ...[
          if (question != message)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('T’es où ? · ${stamp(question.sent)}',
                style: const TextStyle(color: Color(0xFFFFCF68), fontWeight: FontWeight.w700)),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFE2CF), foregroundColor: _ink),
            onPressed: _sending || _offline ? null : () => _answer(from, question),
            child: Text('Répondre à ${_name(from)}'),
          ),
        ] else if (message?.sign == Sign.question && from != null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Réponse envoyée', style: TextStyle(color: Colors.white)),
          ),
        if (recipient != null) ...[
          const Divider(color: Colors.white38, height: 16),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white, padding: EdgeInsets.zero),
            onPressed: () => _openJournal(recipient),
            child: const Row(children: [
              Icon(Icons.history_rounded),
              SizedBox(width: 10),
              Expanded(child: Text('Voir le journal', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ],
      ]),
    );
  }

  static const _ink = Color(0xFF1E1D1C);

  Widget _chip(Contact contact) {
    final selected = _selected == contact.id;
    final name = _names[contact.id];
    final portrait = _portraits[contact.id];
    return ChoiceChip(
      avatar: name == null && portrait == null ? null : Portrait(portrait, name: name, radius: 12),
      shape: const StadiumBorder(side: BorderSide(color: _ink, width: 1.5)),
      side: const BorderSide(color: _ink, width: 1.5),
      selectedColor: _ink,
      showCheckmark: false,
      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
      label: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(_name(contact), overflow: TextOverflow.ellipsis)),
        if (_hasQuestion(contact))
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Icon(Icons.help_rounded, size: 18,
              key: ValueKey('question-${contact.id}'),
              semanticLabel: 'T’es où ?',
              color: selected ? const Color(0xFFFFCF68) : _ink),
          ),
        if (selected) const Icon(Icons.check_rounded, color: Colors.white, size: 17),
      ]),
      labelStyle: TextStyle(color: selected ? Colors.white : _ink, fontWeight: FontWeight.w800),
      selected: selected,
      onSelected: _sending ? null : (value) => _choose(value ? contact : null),
    );
  }


  Widget _trips(Contact contact) {
    final sent = _outgoing[contact.peer];
    final received = _incoming[contact.peer];
    if (sent == null && received == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0D1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Trajets signalés', style: TextStyle(fontWeight: FontWeight.w900)),
        for (final (author, trip) in [
          if (sent != null) ('Moi', sent),
          if (received != null) (_name(contact), received),
        ])
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Icon(trip.sign.icon, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(author,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(_tripLabel(trip)),
              ])),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: const Color(0xFFFFF9F2),
        indicatorColor: const Color(0xFFFFD9D5),
        height: 72,
        onDestinationSelected: (index) {
          if (!_sending && !_connecting && index != _tab) _navigate(index);
        },
        destinations: const [
          NavigationDestination(selectedIcon: Icon(Icons.favorite_rounded, color: Color(0xFFBB1420)), icon: Icon(Icons.favorite_outline), label: 'Accueil'),
          NavigationDestination(selectedIcon: Icon(Icons.people_rounded, color: Color(0xFFBB1420)), icon: Icon(Icons.people_outline), label: 'Proches'),
          NavigationDestination(selectedIcon: Icon(Icons.settings_rounded, color: Color(0xFFBB1420)), icon: Icon(Icons.settings_outlined), label: 'Réglages'),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: _tab == 0 ? Alignment.center : Alignment.topCenter,
          child: SingleChildScrollView(
            key: ValueKey(_tab),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_tab == 0) const Mural(),
                const SizedBox(height: 10),
                if (_tab != 0)
                  SectionMural(_tab == 1 ? 'Mes proches' : 'Mes réglages'),
                if (!_loading && _error == null && _offline) ...[
                  Text(_hasInbox
                      ? 'Connexion interrompue. Affichage du dernier état connu.'
                      : 'Impossible de charger tes proches pour le moment.'),
                  TextButton(onPressed: _refresh, child: const Text('Réessayer')),
                ],
                if (_tab == 0 && _pairingCode != null && _hasInbox) ...[
                  if (_contacts.isEmpty)
                    FilledButton.icon(
                      onPressed: _offline ? null : _inviteContact,
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Ajouter mon premier proche'),
                    )
                  else ...[
                    Text('Mes proches', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, letterSpacing: -0.6)),
                    if (_groups.isNotEmpty)
                      Wrap(spacing: 6, children: [
                        for (final group in <String?>[null, ..._groups.keys])
                          ChoiceChip(
                            label: Text(group ?? 'Tous'),
                            selected: _filter == group,
                            onSelected: _sending ? null : (_) => _filterBy(group),
                          ),
                      ]),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      for (final contact in _contacts)
                        if (_filter == null || _groups[_filter]!.contains(contact.id)) _chip(contact),
                    ]),
                    const SizedBox(height: 10),
                    for (final point in _activePoints)
                      for (final member in _contacts)
                        if (member.id == point.duo) _pointBar(point, member),
                    if (_recipient case final contact?)
                      Text('Un signe pour ${_name(contact)}', style: const TextStyle(
                        color: _ink, fontSize: 21, fontWeight: FontWeight.w900))
                    else
                      const Text('Choisis qui recevra ton signe.'),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: const ValueKey('ask-where'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFBC1723), foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        minimumSize: const Size(0, 52),
                        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                      icon: Transform.rotate(angle: -0.45, child: const Icon(Icons.send_rounded)),
                      label: const Text('T’es où ?'),
                      onPressed: _recipient == null || _sending || _offline
                          ? null : () => _send(Sign.question),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(builder: (context, box) {
                      final large = MediaQuery.textScalerOf(context).scale(16) > 19;
                      final width = large || box.maxWidth < 270
                          ? box.maxWidth : (box.maxWidth - 12) / 2;
                      return Wrap(spacing: 12, runSpacing: 12, children: [
                        for (final sign in Sign.quick)
                          SizedBox(
                            width: width,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFFFF9F2),
                                disabledBackgroundColor: sign.tint.withValues(alpha: 0.32),
                                disabledForegroundColor: const Color(0xFF655E60),
                                foregroundColor: const Color(0xFF29252A),
                                minimumSize: const Size(0, 63),
                                padding: const EdgeInsets.all(10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                  side: const BorderSide(color: _ink, width: 1.7),
                                ),
                              ),
                              onPressed: _selected == null || _sending || _offline
                                  ? null : () => _send(sign),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(sign.icon, size: 27,
                                  color: _recipient == null || _offline ? Colors.grey
                                      : sign == Sign.here ? const Color(0xFFBC1723) : _ink),
                                const SizedBox(width: 8),
                                Flexible(child: Text(sign.label, textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
                              ]),
                            ),
                          ),
                      ]);
                    }),
                    if (_sending && !_confirmingPoint) const LinearProgressIndicator(),
                    if (_result != null)
                      Semantics(liveRegion: true, child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_result!, textAlign: TextAlign.center),
                      )),
                  ],
                  const SizedBox(height: 16),
                  _lastSign(),
                  if (_recipient case final contact?)
                    if (!_offline) _trips(contact),
                ],
                if (_loading || (!_hasInbox && !_offline && _error == null)) const LinearProgressIndicator()
                else if (_error != null) ...[
                  Text(_error!),
                  TextButton(onPressed: _prepareIdentity, child: const Text('Réessayer')),
                ] else if (_tab == 1 && _hasInbox) ...[
                  FilledButton.icon(
                    onPressed: _offline || _connecting ? null : _inviteContact,
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('Inviter un proche'),
                  ),
                  const SizedBox(height: 8),
                  if (_contacts.isNotEmpty) ...[
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48), foregroundColor: _ink,
                        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        side: const BorderSide(color: _ink, width: 1.6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                      onPressed: _connecting || _savingGroup ? null : () => _editGroup(),
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text('Créer un groupe'),
                    ),
                    for (final group in _groups.entries)
                      ListTile(
                        leading: const Icon(Icons.group_outlined),
                        title: Text(group.key),
                        subtitle: Text('${group.value.length} proche${group.value.length > 1 ? "s" : ""}'),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _connecting || _savingGroup ? null : () => _editGroup(group.key),
                      ),
                  ],
                  for (final contact in _contacts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: _connecting ? null : () => _choose(contact),
                      leading: IconButton(
                        tooltip: 'Portrait du duo ${_ref(contact)}',
                        onPressed: _connecting ? null : () => _personalize(contact),
                        icon: Portrait(_portraits[contact.id], name: _names[contact.id]),
                      ),
                      title: Text(_name(contact), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                      subtitle: _names.containsKey(contact.id) ? Text('Duo ${_ref(contact)}') : null,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Nommer le duo ${_ref(contact)}',
                          onPressed: _connecting ? null : () => _rename(contact),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Retirer le duo ${_ref(contact)}',
                          onPressed: _connecting || _offline ? null : () => _disconnect(contact),
                          icon: const Icon(Icons.person_remove_outlined),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 10),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Utiliser un code de partage'),
                    children: [
                      Container(
                        decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(18)),
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Associer un proche', style: TextStyle(color: Color(0xFFFFCF68), fontSize: 20, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            const Text('Partage ce code uniquement avec le proche à ajouter.', style: TextStyle(color: Colors.white)),
                            const SizedBox(height: 4),
                            if (_confirmCode)
                              const Text('Vérification du code de partage…', style: TextStyle(color: Colors.white))
                            else
                              SelectableText(_pairingCode ?? '—', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, letterSpacing: 3)),
                            const SizedBox(height: 14),
                            TextField(
                              enabled: !_connecting,
                              controller: _codeController,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                filled: true,
                                fillColor: Color(0xFFFFF9F2),
                                floatingLabelBehavior: FloatingLabelBehavior.never,
                                labelText: 'Code d’un proche',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 50), backgroundColor: const Color(0xFFBC1723),
                                foregroundColor: Colors.white, disabledForegroundColor: Colors.white70,
                                disabledBackgroundColor: Colors.white12,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                              onPressed: _connecting ? null : _connectByCode,
                              icon: const Icon(Icons.person_add_alt_1_rounded),
                              label: const Text('Associer ce proche', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                if (_tab != 2) SizedBox(height: _tab == 0 ? 12 : 20),
                if (supportsPush && _pairingCode != null && (widget.identity == null || widget.pushDevice != null))
                  Offstage(
                    offstage: _tab != 2,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: _ink, width: 1.6),
                        borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: NotificationSettings(key: _notificationsKey, device: widget.pushDevice),
                    ),
                  ),
                if (_tab == 2 && _pairingCode != null)
                  SettingsCards(
                    recover: _connecting || _sending || !_hasInbox || _offline ? null : _recovery,
                    showLocation: _points != null,
                  ),

                Text('Rassurer plutôt que surveiller.', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Journal extends StatefulWidget {
  const _Journal({required this.name, required this.load});

  final String name;
  final Future<List<JournalEntry>> Function() load;

  @override
  State<_Journal> createState() => _JournalState();
}

class _JournalState extends State<_Journal> {
  Future<List<JournalEntry>> _fetch() =>
      widget.load().timeout(const Duration(seconds: 15));

  late Future<List<JournalEntry>> _entries = _fetch();

  String _stamp(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year} à '
        '${two(date.hour)} h ${two(date.minute)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Journal'),
      backgroundColor: const Color(0xFFFFF9F2),
    ),
    body: SafeArea(
      child: FutureBuilder<List<JournalEntry>>(
        future: _entries,
        builder: (context, snapshot) {
          final Widget content;
          if (snapshot.connectionState != ConnectionState.done) {
            content = const Center(child: CircularProgressIndicator());
          } else if (snapshot.hasError) {
            content = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Journal indisponible pour le moment.'),
                OutlinedButton(
                  onPressed: () {
                    final request = _fetch();
                    setState(() {
                      _entries = request;
                    });
                  },
                  child: const Text('Réessayer'),
                ),
              ],
            );
          } else if (snapshot.requireData.isEmpty) {
            content = const Text('Aucun signe échangé pour le moment.');
          } else {
            content = Column(
              children: [
                for (final entry in snapshot.requireData)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: entry.mine
                          ? const Color(0xFFFBEAE6)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE6DFD6)),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: entry.sign.tint,
                        child: Icon(
                          entry.sign.icon,
                          color: const Color(0xFF29252A),
                        ),
                      ),
                      title: Text(
                        "${entry.mine ? 'Moi' : widget.name} · ${entry.sign.label}",
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(_stamp(entry.sent)),
                    ),
                  ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              const SectionMural('Nos signes'),
              Semantics(
                header: true,
                child: Text(
                  'Avec ${widget.name}',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Les 30 derniers signes au maximum, du plus récent au plus ancien.',
              ),
              const SizedBox(height: 20),
              content,
            ],
          );
        },
      ),
    ),
  );
}
