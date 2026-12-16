# Essais Android du 16 décembre 2026

Statut : **première passe fonctionnelle terminée, avec réserves de distribution**.
Résultats rapportés par Matthieu pendant un essai guidé
sur deux téléphones ; ils ne constituent pas une observation directe des appareils
par la CI. Aucun code secret, jeton ou coordonnées n’est conservé dans ce relevé.

## Installations

- A : téléphone de Matthieu, version ancienne annoncée comme 0.11, puis
  installation 0.30.1 après désinstallation et récupération volontaire.
- B : deuxième téléphone, installation vierge de 0.30.1.
- Modèles et versions Android : non renseignés.
- APK : 0.30.1+39, artifact `tesou-debug-apk` du
  [run 74](https://github.com/matthieubraconnier/tesou/actions/runs/49596122065),
  commit `264aef3688e15dfe1c924e6ffac0216753ef7e14`.
- SHA-256 de l’APK :
  `341d4ffa5d2215d9f2e8cd863b350071fd153a194eda994830e9dc51a1573fa0`.

Les contrôles automatiques de ce commit ont réussi avant l’essai : 72 tests
Flutter, 10 contrôles Android, analyse statique et quatre jobs CI. Le précontrôle
serveur en lecture seule a également renvoyé 28 résultats PASS le 16 décembre.

## Résultats rapportés

| Parcours | Résultat | Portée et observation |
| --- | --- | --- |
| Installation vierge sur B | PASS | L’écran d’accueil de 0.30.1 apparaît. |
| Mise à jour directe de A | FAIL | Android affiche « Application non installée ». Un conflit de signature est suspecté, sans code d’erreur ni certificat installé permettant de le confirmer. |
| Association A–B | PASS | Le même numéro de duo apparaît sur A ancienne version et B 0.30.1. |
| Coucou B → A | PASS | Réception avec l’heure attendue, A encore sur l’ancienne version. |
| Je suis là A → B | PASS | Réception avec l’heure attendue, A encore sur l’ancienne version. |
| Je pars puis Bien arrivé B → A | PASS | Ordre, auteur et heures vérifiés dans le journal de A, encore sur l’ancienne version. |
| Notification sur B verrouillé | PASS | A ancienne version envoie Je suis là ; B affiche une alerte. |
| Désactivation des notifications sur B | PASS | Aucune alerte lors du nouvel envoi ; le signe reste visible dans TesOu. Un intervalle de 30 secondes a été demandé entre les envois du même type. |
| Réinstallation et récupération sur A | PASS | Après confirmation que A ne contient que des données de test : désinstallation, installation 0.30.1 et saisie privée du code de secours. Le duo et le journal réapparaissent. |
| Nouveau code de secours sur A | PASS | Nouveau code conservé en privé ; « Vérifier ma copie » accepte la copie. |
| Annulation de réponse | PASS | Sur les deux versions 0.30.1, « Pas maintenant » conserve la demande visible. |
| Réponse manuelle Je suis là | PASS | Réponse reçue sans demande d’autorisation de localisation. L’absence de carte dans ce cas correspond au comportement prévu. |
| Partage volontaire A → B | PASS | Après une nouvelle demande et confirmation « Partager 15 min », la carte est accessible depuis B dans une application externe. |
| Retrait du point | PASS | Après retrait sur A et actualisation, le bouton Carte disparaît sur B. Cela ne supprime pas les copies éventuelles dans l’application de cartes. |
| Expiration automatique | PASS | Échéance affichée annoncée : 11 h 48. Après cette heure et actualisation, Matthieu confirme que le bouton Carte a disparu sans retrait manuel. |
| Coupure et reprise réseau | PASS | Sur B privé de Wi-Fi et de données mobiles, la touche d’envoi est grisée. Après rétablissement du réseau, un Coucou envoyé manuellement arrive sur A. Aucun envoi en cours interrompu n’a été testé. |
| Personnalisation locale | PASS | Surnom, avatar et groupe conservés après fermeture/réouverture de A, sans apparaître sur B. |
| Notifications après récupération | PASS | A réinstallé active les notifications ; un Bien arrivé envoyé depuis B déclenche une alerte sur A verrouillé. |
| Refus de localisation | PASS | Après une demande de A, B tente le partage puis refuse l’autorisation Android. Matthieu confirme le comportement attendu : position indisponible et rien envoyé. |
| Photo de portrait sur B | PASS | Une vraie photo est choisie et enregistrée. Elle reste après fermeture/réouverture de B, sans modifier le portrait sur A. La version Android de B reste à préciser. |
| Grands caractères sur A | PASS | Après augmentation de la taille du texte Android, réponse, journal, groupe et page du code de secours restent lisibles et leurs actions accessibles par défilement. |
| Retrait du duo | PASS | B conserve le journal ouvert pendant le retrait confirmé sur A. Après actualisation, le journal se ferme et le duo disparaît sur B. |

## Contrôles physiques restant à documenter

- Modèles et versions Android des deux appareils. La sélection de photo est
  confirmée sur B ; la couverture d’Android 7/8 reste indéterminée.
- Contenu exact de l’alerte sur écran verrouillé, masquage du code de secours
  lors d’une interruption.
- Mise à jour sans désinstallation avec le même certificat durable.

Une signature durable reste à préparer avant distribution. La désinstallation
avec récupération effectuée ici ne valide pas une mise à jour qui conserve
l’installation ni le comportement des transferts automatiques d’un fabricant.
Le rejeu du code de secours consommé n’a pas été tenté sur une autre installation
physique ; le caractère à usage unique reste couvert par les tests SQL.

La passe se termine après le retrait volontaire du duo de test. Une nouvelle
association reste possible avec un code de partage courant ; elle n’a pas encore
été rapportée dans ce relevé. La précision géographique n’a pas été mesurée et
aucun déplacement du téléphone n’a servi à évaluer l’immobilité du point.

## Retour produit

Matthieu demande si la carte peut être consultée directement dans TesOu.
L’idée est consignée dans [V2.md](../V2.md) pour évaluation, sans développement
ni changement du partage volontaire pendant cet essai.
