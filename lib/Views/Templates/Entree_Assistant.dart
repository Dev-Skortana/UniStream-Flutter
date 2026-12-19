import 'package:flutter/material.dart';
import 'package:unistream/Services/Features/Assistant/Questions_Assistant.dart';
import 'package:unistream/Services/Features/Plateforme/Capacites_Plateforme.dart';
import 'package:unistream/ViewModels/ViewModel_Assistant.dart';
import 'package:unistream/Views/Helpers/Theme.dart';
import 'package:unistream/Views/Templates/Icone_Assistant.dart';
import 'package:unistream/Views/View_Assistant.dart';

/// Les entrées de l'assistant ailleurs que dans la barre du haut (décision du 11/12) : Détail, recherche
/// sans résultat, tuile de l'Accueil. Toutes suivent [DisponibiliteAssistant] : elles apparaissent et
/// disparaissent ensemble, sans vérification propre à chaque écran.
class EntreeAssistant {
  /// [construire] seulement quand l'assistant est disponible ; rien sinon.
  static Widget siDisponible(WidgetBuilder construire) => ValueListenableBuilder<bool>(
        valueListenable: DisponibiliteAssistant.disponible,
        builder: (context, disponible, _) => disponible ? construire(context) : const SizedBox.shrink(),
      );

  /// Ouvre l'assistant, la question écrite dans le champ mais pas envoyée ; [ecouter] : l'écoute
  /// s'ouvre aussitôt.
  static Future<void> ouvrir(BuildContext context, {String? question, bool ecouter = false}) =>
      Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ViewAssistant(questionPreparee: question, ecouter: ecouter)));
}

/// Détail : « Demander à l'IA » sous le bouton Regarder, et deux questions toutes prêtes.
class BlocAssistantDetail extends StatelessWidget {
  final String titre;
  final bool estSerie;
  const BlocAssistantDetail({super.key, required this.titre, required this.estSerie});

  @override
  Widget build(BuildContext context) => EntreeAssistant.siDisponible((context) {
        final q = QuestionsAssistant.pourOeuvre(titre, estSerie: estSerie);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => EntreeAssistant.ouvrir(context, question: q.debut),
              icon: const IconeAssistant(taille: 20),
              label: const Text('Demander à l\'IA'),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in q.pretes)
              ActionChip(label: Text(p), onPressed: () => EntreeAssistant.ouvrir(context, question: p)),
          ]),
        ]);
      });
}

/// Bibliothèque : la recherche n'a rien trouvé → l'assistant peut chercher sur les sites.
class BlocAssistantRecherche extends StatelessWidget {
  final String recherche;
  final VoidCallback? ajouterDepuisServeur;
  const BlocAssistantRecherche({super.key, required this.recherche, this.ajouterDepuisServeur});

  @override
  Widget build(BuildContext context) => EntreeAssistant.siDisponible((context) {
        final c = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
          child: Column(children: [
            Text('L\'assistant peut le chercher sur les sites et te dire où le regarder.',
                textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () =>
                  EntreeAssistant.ouvrir(context, question: QuestionsAssistant.pourRecherche(recherche)),
              icon: const IconeAssistant(taille: 20),
              label: const Text('Demander à l\'assistant'),
            ),
            if (ajouterDepuisServeur != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(onPressed: ajouterDepuisServeur, child: const Text('Ajouter depuis le serveur')),
            ],
          ]),
        );
      });
}

/// Accueil, en fin de rangées : « Une idée pour ce soir ? ».
class TuileAssistant extends StatelessWidget {
  const TuileAssistant({super.key});

  @override
  Widget build(BuildContext context) => EntreeAssistant.siDisponible((context) {
        final c = Theme.of(context).colorScheme;
        final sombre = Theme.of(context).brightness == Brightness.dark;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Material(
            color: c.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => EntreeAssistant.ouvrir(context),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, color: sombre ? c.surface : const Color(0xFFF1EEF8)),
                      child: const IconeAssistant(taille: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Une idée pour ce soir ?',
                            style: TextStyle(fontFamily: policeTitres, fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text('L\'assistant connaît ta bibliothèque.',
                            style: TextStyle(fontSize: 13, color: c.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final q in QuestionsAssistant.pourAccueil)
                      ActionChip(label: Text(q), onPressed: () => EntreeAssistant.ouvrir(context, question: q)),
                    if (CapacitesPlateforme.voixEntree)
                      ActionChip(
                        avatar: Icon(Icons.mic_none, size: 18, color: c.onPrimary),
                        label: Text('Parler', style: TextStyle(color: c.onPrimary)),
                        backgroundColor: c.primary,
                        side: BorderSide.none,
                        onPressed: () => EntreeAssistant.ouvrir(context, ecouter: true),
                      ),
                  ]),
                ]),
              ),
            ),
          ),
        );
      });
}
