import 'package:flutter/material.dart';
import 'package:unistream/Services/Features/Assistant/Saisie_Vocale.dart';
import 'package:unistream/Views/Helpers/Theme.dart';

/// Écran d'écoute (maquette « UniStream — Assistant IA », écran 3) : la transcription s'écrit pendant
/// qu'on parle ; à la fin, le texte reste modifiable avant l'envoi. Rend le texte à envoyer, ou null.
class ViewEcoute extends StatefulWidget {
  const ViewEcoute({super.key});

  /// Ouvre l'écoute ; le texte relu et validé, ou null si l'utilisateur a renoncé.
  static Future<String?> ouvrir(BuildContext context) =>
      Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ViewEcoute(), fullscreenDialog: true));

  @override
  State<ViewEcoute> createState() => _ViewEcouteState();
}

class _ViewEcouteState extends State<ViewEcoute> {
  final SaisieVocale _voix = SaisieVocale();
  final TextEditingController _relu = TextEditingController();

  @override
  void initState() {
    super.initState();
    _voix.etat.addListener(_surEtat);
    _voix.demarrer();
  }

  void _surEtat() {
    // fin d'écoute : le texte entendu passe dans le champ de relecture
    if (_voix.etat.value == EtatEcoute.termine) {
      _relu.text = _voix.texte.value;
      _relu.selection = TextSelection.collapsed(offset: _relu.text.length);
    }
  }

  @override
  void dispose() {
    _voix.etat.removeListener(_surEtat);
    _voix.dispose();
    _relu.dispose();
    super.dispose();
  }

  void _envoyer() {
    final t = _relu.text.trim();
    if (t.isNotEmpty) Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.close), tooltip: 'Fermer', onPressed: () => Navigator.of(context).pop()),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_voix.etat, _voix.texte, _voix.niveau, _voix.erreur]),
          builder: (context, _) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: switch (_voix.etat.value) {
                  EtatEcoute.ecoute => _ecoute(context),
                  EtatEcoute.termine => _relecture(context),
                  EtatEcoute.erreur => _erreur(context),
                  EtatEcoute.pret => _pret(context),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _ecoute(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final texte = _voix.texte.value;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text('J\'ÉCOUTE…', style: TextStyle(letterSpacing: 0.6, fontWeight: FontWeight.w500, color: c.tertiary)),
      const SizedBox(height: 24),
      Text(
        texte.isEmpty ? 'Parle : un titre, une envie, une question…' : texte,
        textAlign: TextAlign.center,
        style: TextStyle(
            fontFamily: policeTitres,
            fontWeight: FontWeight.w800,
            fontSize: 26,
            height: 1.35,
            color: texte.isEmpty ? c.onSurfaceVariant : c.onSurface),
      ),
      const SizedBox(height: 28),
      _Jauge(niveau: _voix.niveau.value),
      const SizedBox(height: 28),
      Semantics(
        button: true,
        label: 'Arrêter l\'écoute',
        child: GestureDetector(
          onTap: _voix.arreter,
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.primary,
              boxShadow: [
                BoxShadow(color: c.primary.withValues(alpha: 0.25), spreadRadius: 10),
                BoxShadow(color: c.primary.withValues(alpha: 0.10), spreadRadius: 22),
              ],
            ),
            child: Icon(Icons.mic, size: 36, color: c.onPrimary),
          ),
        ),
      ),
      const SizedBox(height: 28),
      Text('Je m\'arrête après 3 secondes de silence.\nTouche le micro pour finir tout de suite.',
          textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 1.5, color: c.onSurfaceVariant)),
    ]);
  }

  Widget _relecture(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('J\'AI COMPRIS', style: TextStyle(letterSpacing: 0.6, fontWeight: FontWeight.w500, color: c.onSurfaceVariant)),
      const SizedBox(height: 14),
      TextField(
        controller: _relu,
        autofocus: false,
        minLines: 2,
        maxLines: 5,
        style: const TextStyle(fontSize: 18, height: 1.4),
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _envoyer(),
        decoration: InputDecoration(
          labelText: 'Texte dicté, modifiable',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      const SizedBox(height: 12),
      Text('Un titre mal compris ? Corrige-le ici, ou envoie : l\'assistant sait que c\'est dicté.',
          style: TextStyle(fontSize: 13, height: 1.5, color: c.onSurfaceVariant)),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
              onPressed: _voix.demarrer, icon: const Icon(Icons.mic_none), label: const Text('Redire')),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
              onPressed: _envoyer, icon: const Icon(Icons.arrow_forward), label: const Text('Envoyer')),
        ),
      ]),
    ]);
  }

  Widget _erreur(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text('(>_<)', style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 30, color: c.primary)),
      const SizedBox(height: 14),
      Text(_voix.erreur.value ?? 'L\'écoute a échoué.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
      const SizedBox(height: 22),
      FilledButton.icon(onPressed: _voix.demarrer, icon: const Icon(Icons.mic), label: const Text('Réessayer')),
      const SizedBox(height: 8),
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Taper la question')),
    ]);
  }

  Widget _pret(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Je n\'ai rien entendu.', style: TextStyle(fontSize: 16)),
        const SizedBox(height: 22),
        FilledButton.icon(onPressed: _voix.demarrer, icon: const Icon(Icons.mic), label: const Text('Parler')),
      ]);
}

/// Sept barres qui suivent le niveau sonore : la preuve que le micro entend.
class _Jauge extends StatelessWidget {
  final double niveau;
  const _Jauge({required this.niveau});

  static const _formes = [0.3, 0.65, 1.0, 0.55, 0.85, 0.4, 0.2];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: 48,
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
        for (final f in _formes)
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: 6,
            height: 6 + 42 * f * niveau,
            decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    );
  }
}
