import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _host = 'tesou-invitations.vercel.app';
const _path = '/invitation';
final _tokenFormat = RegExp(r'^[0-9a-f]{64}$');

String? invitationToken(Uri link) {
  if (link.scheme != 'https' ||
      link.authority != _host ||
      link.path != _path ||
      link.hasQuery ||
      !_tokenFormat.hasMatch(link.fragment)) {
    return null;
  }
  return link.fragment;
}

class InvitationUnavailable implements Exception {
  const InvitationUnavailable();
}

class Invitations {
  Invitations({required this.ensureProfile});

  final Future<String> Function() ensureProfile;

  Future<String> _request(String function, Map<String, String> params) async {
    try {
      return await (() async {
        await ensureProfile();
        return Supabase.instance.client.rpc<String>(function, params: params);
      })().timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      if (error.code == '22023' && function != 'issue_duo_invitation') {
        throw const InvitationUnavailable();
      }
      rethrow;
    }
  }

  Future<Uri> issue(String name) async {
    final token = await _request('issue_duo_invitation', {
      'inviter_name': name,
    });
    if (!_tokenFormat.hasMatch(token)) throw const InvitationUnavailable();
    return Uri.https(_host, _path).replace(fragment: token);
  }

  Future<String> preview(String token) =>
      _request('preview_duo_invitation', {'token': token});

  Future<void> accept(String token) async {
    await _request('accept_duo_invitation', {'token': token});
  }
}

class InviteContactPage extends StatefulWidget {
  const InviteContactPage({super.key, required this.invitations});

  final Invitations invitations;

  @override
  State<InviteContactPage> createState() => _InviteContactPageState();
}

class _InviteContactPageState extends State<InviteContactPage> {
  static const _share = MethodChannel('tesou/invitations');
  static const _savedName = 'tesou.inviterName';

  final _name = TextEditingController();
  ({String name, Uri link, DateTime expires})? _issued;
  bool _busy = false;
  bool _showQr = false;
  String? _error;

  bool get _hasSharesheet =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreName());
  }

  Future<void> _restoreName() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted && _name.text.isEmpty) {
        setState(() => _name.text = prefs.getString(_savedName) ?? '');
      }
    } catch (_) {
      // Remembering the name is optional.
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _sendInvitation({required bool showQr}) async {
    final name = _name.text.trim();
    if (_busy || name.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final issued = _issued;
      final now = DateTime.now();
      final link =
          issued != null && issued.name == name && issued.expires.isAfter(now)
          ? issued.link
          : await widget.invitations.issue(name);
      if (!mounted) return;
      if (issued?.link != link) {
        _issued = (
          name: name,
          link: link,
          expires: now.add(const Duration(hours: 24)),
        );
        unawaited(_rememberName(name));
      }
      if (showQr) {
        setState(() => _showQr = true);
      } else if (_hasSharesheet) {
        await _share.invokeMethod<void>(
          'share',
          '$name t’invite à rejoindre son duo sur TesOu.\n$link',
        );
      } else {
        await Clipboard.setData(ClipboardData(text: link.toString()));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Lien d’invitation copié.')),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Invitation indisponible. Réessaie dans un instant.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rememberName(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_savedName, name);
    } catch (_) {
      // An invitation remains usable if local storage is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = !_busy && _name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Inviter un proche')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: _name,
              enabled: !_busy,
              maxLength: 32,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Ton prénom',
                helperText: 'Il apparaîtra sur l’invitation.',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() => _showQr = false),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: enabled ? () => _sendInvitation(showQr: false) : null,
              icon: const Icon(Icons.share_outlined),
              label: Text(
                _hasSharesheet ? 'Partager le lien' : 'Copier le lien',
              ),
            ),
            OutlinedButton.icon(
              onPressed: enabled ? () => _sendInvitation(showQr: true) : null,
              icon: const Icon(Icons.qr_code_rounded),
              label: const Text('Afficher le QR code'),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_error case final message?)
              Semantics(liveRegion: true, child: Text(message)),
            if (_issued case final issued? when _showQr) ...[
              const SizedBox(height: 16),
              const Text(
                'Ton proche peut scanner ce QR code avec son appareil photo.',
              ),
              Center(
                child: QrImageView(
                  data: issued.link.toString(),
                  size: 220,
                  padding: const EdgeInsets.all(16),
                  backgroundColor: Colors.white,
                  semanticsLabel: 'QR code d’invitation',
                ),
              ),
            ],
            const Text('Utilisable une fois, pendant 24 h.'),
          ],
        ),
      ),
    );
  }
}

class AcceptInvitationPage extends StatefulWidget {
  const AcceptInvitationPage({
    super.key,
    required this.invitations,
    required this.token,
  });

  final Invitations invitations;
  final String token;

  @override
  State<AcceptInvitationPage> createState() => _AcceptInvitationPageState();
}

class _AcceptInvitationPageState extends State<AcceptInvitationPage> {
  late Future<String> _preview = widget.invitations.preview(widget.token);
  bool _accepting = false;
  bool _unavailable = false;
  String? _error;

  Future<void> _accept() async {
    if (_accepting) return;
    setState(() {
      _accepting = true;
      _error = null;
    });
    try {
      await widget.invitations.accept(widget.token);
      if (mounted) Navigator.of(context).pop(true);
    } on InvitationUnavailable {
      if (mounted) setState(() => _unavailable = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Association non confirmée. Tu peux réessayer.',
        );
      }
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_accepting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Invitation TesOu')),
        body: SafeArea(
          child: FutureBuilder<String>(
            future: _preview,
            builder: (context, snapshot) {
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (snapshot.connectionState != ConnectionState.done)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Vérification de l’invitation',
                    )
                  else if (_unavailable ||
                      snapshot.error is InvitationUnavailable)
                    const Text(
                      'Cette invitation est indisponible. Demande un nouveau lien à ton proche.',
                    )
                  else if (snapshot.hasError) ...[
                    const Text(
                      'Impossible de vérifier l’invitation. Vérifie ta connexion.',
                    ),
                    OutlinedButton(
                      onPressed: () => setState(() {
                        _preview = widget.invitations.preview(widget.token);
                      }),
                      child: const Text('Réessayer'),
                    ),
                  ] else ...[
                    Text(
                      '${snapshot.requireData} t’invite à former un duo.',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Vous pourrez tous les deux vous envoyer des signes.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _accepting ? null : _accept,
                      child: const Text('Accepter'),
                    ),
                    if (_accepting) const LinearProgressIndicator(),
                    if (_error case final message?)
                      Semantics(liveRegion: true, child: Text(message)),
                  ],
                  TextButton(
                    onPressed: _accepting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Fermer'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
