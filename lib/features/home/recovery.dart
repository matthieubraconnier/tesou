import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'mural.dart';

String? normalizeRecovery(String input) {
  final key = input.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^[A-F0-9]{40}$').hasMatch(key) ? key : null;
}

class RecoveryPage extends StatefulWidget {
  const RecoveryPage({
    super.key,
    required this.canRestore,
    this.issue,
    this.restore,
    this.readProfile,
  });
  final bool canRestore;
  final Future<String> Function()? readProfile;
  final Future<String> Function()? issue;
  final Future<String> Function(String key)? restore;

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  final _input = TextEditingController();
  final _errorAnchor = GlobalKey();
  bool _busy = false;
  String? _error;
  String? _secret;
  bool _checking = false;

  static const _privacy = MethodChannel('tesou/privacy');
  bool _covered = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    unawaited(_protect(true));
    _lifecycle = AppLifecycleListener(
      onInactive: () {
        if (mounted && !_checking) setState(() => _covered = true);
      },
    );
  }

  Future<void> _protect(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _privacy.invokeMethod<void>('protectRecovery', enabled);
    } on MissingPluginException {
      // Widget tests have no native activity.
    } on PlatformException {
      if (mounted && enabled) setState(() => _covered = true);
    }
  }

  void _showCheck(bool enabled) {
    _input.clear();
    setState(() {
      _checking = enabled;
      _covered = false;
      _error = null;
    });
  }

  void _verify() {
    if (normalizeRecovery(_input.text) != normalizeRecovery(_secret!)) {
      setState(
        () => _error = 'La copie ne correspond pas. Vérifie les 40 caractères.',
      );
      _revealError();
      return;
    }
    _input.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copie identique. Garde-la en lieu sûr.')),
    );
    Navigator.pop(context);
  }

  void _revealError() {
    if (_error == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _errorAnchor.currentContext;
      if (mounted && anchor != null) {
        unawaited(
          Scrollable.ensureVisible(
            anchor,
            alignment: 1,
            duration: const Duration(milliseconds: 200),
          ),
        );
      }
    });
  }

  Future<void> _leave() async {
    if (_busy || _secret == null) return;
    if (_checking) {
      _showCheck(false);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Quitter sans vérifier la copie ?'),
        content: const Text('Tu ne pourras plus afficher ce code.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Rester'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    if (mounted && leave == true) Navigator.pop(context);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_protect(false));
    _input.dispose();
    super.dispose();
  }

  String? _pendingProfile;
  static const _limit = Duration(seconds: 15);

  Future<String> _profile() async {
    if (widget.readProfile != null) {
      return widget.readProfile!().timeout(_limit);
    }
    final db = Supabase.instance.client;
    final row = await db
        .from('profiles')
        .select('pairing_code')
        .eq('user_id', db.auth.currentUser!.id)
        .single()
        .timeout(_limit);
    return row['pairing_code'] as String;
  }

  Future<void> _checkTransfer() async {
    final before = _pendingProfile;
    if (before == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final current = await _profile();
      if (!mounted) return;
      if (current != before) {
        _input.clear();
        Navigator.pop(context, current);
      } else {
        setState(() {
          _pendingProfile = null;
          _error = 'Profil inchangé pour le moment. Vérifie tes proches avant de réessayer.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Impossible de vérifier le transfert. Reconnecte-toi puis vérifie ton profil.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _revealError();
      }
    }
  }

  Future<void> _act(bool create) async {
    if (_busy || _pendingProfile != null) return;
    final key = normalizeRecovery(_input.text);
    if (!create && key == null) {
      setState(() => _error = 'Il faut les 40 caractères du code de secours.');
      _revealError();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          create ? 'Créer un nouveau code ?' : 'Transférer mes duos ?',
        ),
        content: Text(
          create
              ? 'Tout ancien code de secours cessera de fonctionner. Garde le nouveau en lieu sûr.'
              : 'Ton ancien appareil perdra ses duos et ses signes. Ce code ne pourra servir qu’une fois.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (create) {
        final raw = widget.issue != null
            ? await widget.issue!()
            : await Supabase.instance.client.rpc<String>('issue_recovery');
        final value = normalizeRecovery(raw);
        if (value == null) throw StateError('Code incomplet');
        if (!mounted) return;
        _input.clear();
        setState(
          () =>
              _secret = RegExp('.{5}')
                  .allMatches(value)
                  .map((m) => m[0])
                  .join('-'),
        );
      } else {
        final before = await _profile();
        if (!mounted) return;
        _pendingProfile = before;
        final code =
            await (widget.restore != null
                    ? widget.restore!(key!)
                    : Supabase.instance.client.rpc<String>(
                        'restore_duos',
                        params: {'recovery_key': key!},
                      ))
                .timeout(_limit);
        if (!mounted) return;
        _input.clear();
        Navigator.pop(context, code);
      }
    } catch (e) {
      if (!mounted) return;
      if (create) {
        setState(
          () => _error = 'Création non confirmée. Recrée un code dès que la connexion revient.',
        );
      } else if (_pendingProfile == null) {
        setState(() => _error = 'Profil inaccessible. Aucun transfert lancé.');
      } else if (e is PostgrestException &&
          (e.message == 'destination not empty' ||
              e.message == 'invalid recovery')) {
        setState(() {
          _pendingProfile = null;
          _error = e.message == 'destination not empty'
              ? 'Ce profil est déjà utilisé. Aucun transfert effectué.'
              : 'Code incorrect, remplacé ou déjà utilisé. Vérifie tes proches.';
        });
      } else {
        // The server might have committed. Never replay a one-use key automatically.
        await _checkTransfer();
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _revealError();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleLarge;
    return PopScope(
      canPop: !_busy && _secret == null,
      onPopInvokedWithResult: (popped, result) {
        if (!popped) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Code de secours')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionMural('Garder mes duos'),
                const Text(
                  'Ce code secret récupère tes proches, ton code de partage et tes signes. '
                  'Les surnoms, groupes, portraits et réglages de notification restent sur le téléphone.',
                ),
                const SizedBox(height: 16),
                if (_pendingProfile != null) ...[
                  const Text(
                    'Vérification du transfert sans renvoyer le code de secours.',
                  ),
                  TextButton(
                    onPressed: _busy ? null : _checkTransfer,
                    child: const Text('Vérifier mon profil'),
                  ),
                ] else if (_checking) ...[
                  Text('Vérifier ma copie', style: title),
                  const Text(
                    'Colle le code sauvegardé dans ton gestionnaire de mots de passe. '
                    'La comparaison se fait sur ce téléphone sans utiliser le code.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _input,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Ma copie',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  FilledButton(
                    onPressed: _verify,
                    child: const Text('Comparer'),
                  ),
                  TextButton(
                    onPressed: () => _showCheck(false),
                    child: const Text('Revoir le code'),
                  ),
                ] else if (_secret != null && _covered) ...[
                  const Text(
                    'Ton code est masqué. Affiche-le à l’abri des regards.',
                  ),
                  FilledButton(
                    onPressed: () => setState(() => _covered = false),
                    child: const Text('Afficher mon code'),
                  ),
                  TextButton(
                    onPressed: () => _showCheck(true),
                    child: const Text('Vérifier ma copie'),
                  ),
                ] else if (_secret != null) ...[
                  const Text(
                    'Enregistre ce code dans ton gestionnaire de mots de passe. '
                    'Il ne sera plus affiché après fermeture. Ne le partage jamais.',
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    _secret!,
                    style: const TextStyle(
                      fontSize: 20,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => _showCheck(true),
                    child: const Text('Vérifier ma copie'),
                  ),
                  TextButton(
                    onPressed: _leave,
                    child: const Text('Quitter sans vérifier'),
                  ),
                ] else ...[
                  if (widget.canRestore) ...[
                    Text(
                      'Je réinstalle TesOu ou je change de téléphone',
                      style: title,
                    ),
                    const Text(
                      'Restaure ton profil avant de créer un nouveau code ou d’associer un proche.',
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _input,
                      enabled: !_busy,
                      obscureText: true,
                      enableSuggestions: false,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Mon code de secours',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    FilledButton(
                      onPressed: _busy ? null : () => _act(false),
                      child: const Text('Récupérer mes duos'),
                    ),
                    const Divider(height: 36),
                  ],
                  const Text(
                    'Avant de désinstaller TesOu, crée ton code et conserve-le hors de ce téléphone.',
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _act(true),
                    child: const Text('Créer mon code de secours'),
                  ),
                ],
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Semantics(
                    key: _errorAnchor,
                    liveRegion: true,
                    child: Text(_error!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
