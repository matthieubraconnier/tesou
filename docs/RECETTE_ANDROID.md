# Essai complet de TesOu sur Android

Version mobile de référence : **0.30.1**. Une première passe fonctionnelle a été
exécutée sur deux téléphones le **16 décembre 2026** : voir le
[compte rendu et ses limites](ESSAIS_ANDROID_2026-12-16.md).
Le tableau ci-dessous reste le parcours de référence, pas une déclaration que
chaque scénario et chaque version Android ont été intégralement couverts.
Les tests automatiques et les essais sur émulateur ne valident pas la réception
des notifications, les autorisations ou les échanges de deux vrais téléphones.

## Avant l’installation

Prévoir deux appareils de test, A et B, et le même APK sur les deux.
Les deux personnes doivent être d’accord pour l’association et chaque partage.
Les prénoms de démonstration sont fictifs.

Sur un téléphone déjà utilisé avec TesOu, conserver l’installation existante.
Vérifier la compatibilité du certificat avant une mise à jour. Si Android refuse
la mise à jour, arrêter cette étape : une désinstallation ferait perdre la session
locale. Une signature définitive reste nécessaire pour la distribution durable.

Les APK des contrôles automatiques utilisent des clés jetables. Leur compilation
réussie ne garantit pas leur compatibilité avec une installation précédente.

Les sauvegardes et transferts automatiques Android ont des exclusions explicites
pour les données locales. La récupération volontaire reste le parcours prévu
pour changer de téléphone ; les mises à jour normales conservent l’installation.
Le comportement du service de transfert du fabricant reste à vérifier sur appareil.

## Précontrôle du serveur

Le fichier `supabase/checks/readiness.sql` vérifie, en lecture seule :

- la présence et la protection des tables de l’application ;
- les droits d’accès des rôles et la protection des signes déjà enregistrés ;
- la disponibilité des fonctions utilisées par l’application ;
- la restriction du journal aux duos actifs ;
- la programmation et la dernière exécution du nettoyage des positions expirées.

Chaque ligne doit afficher `PASS`. Un résultat `FAIL` doit être expliqué avant
l’essai correspondant. Ce contrôle ne lit ni les messages ni les coordonnées,
et ne vérifie pas la validité du compte Firebase utilisé pour envoyer les alertes.

La fonction de notification déployée a été comparée au dépôt le 15 décembre 2026 :
contenu identique et vérification JWT activée. La réception réelle des alertes
fait partie des résultats rapportés le 16 décembre ; les détails non vérifiés
restent identifiés dans le compte rendu.

Contrôle du 15 décembre 2026 : **28 vérifications préalables PASS** et **9 fichiers
de tests SQL PASS**, avec des identités fictives dans des transactions annulées.
La migration `protect_received_signals` est appliquée : seuls les marqueurs de
lecture peuvent être modifiés par le destinataire, sous les règles d’accès
existantes. Les identifiants, acteurs, contenu et date d’un signe enregistré
ne peuvent plus être réécrits par un participant.

Les avis automatiques sur les connexions anonymes et les fonctions privilégiées
restent des points de revue documentés : l’identité anonyme est le fonctionnement
de TesOu, les politiques filtrent le profil ou le duo, et les fonctions concernées
sont couvertes par les tests. Voir les explications Supabase sur les
[identités anonymes](https://supabase.com/docs/guides/observability/advisors?queryGroups=lint&lint=0012_auth_allow_anonymous_sign_ins)
et les [fonctions privilégiées accessibles aux utilisateurs](https://supabase.com/docs/guides/observability/advisors?queryGroups=lint&lint=0029_authenticated_security_definer_function_executable).
Le parcours actuel ne demande pas de mot de passe ; l’avis sur la protection
des mots de passe sera à réexaminer si un tel parcours est introduit.

## Parcours à deux appareils

Noter le résultat de chaque ligne : **PASS / FAIL / NON TESTÉ**, avec le modèle
du téléphone, sa version Android et la version de TesOu. Ne noter aucun code
secret, jeton, message personnel ou coordonnées dans le compte rendu.

| Étape | Manipulation | Résultat attendu |
| --- | --- | --- |
| Démarrage | Ouvrir TesOu sur A et B avec Internet. | Chaque appareil affiche son code de partage. |
| Association | Saisir sur A le code de partage de B, puis vérifier le numéro du duo ensemble. | Le même duo apparaît des deux côtés. |
| Quatre signes | Choisir le duo. Envoyer Coucou, Je suis là, Je pars et Bien arrivé, puis inverser A et B. | Chaque signe et son heure apparaissent chez le bon destinataire, après le rafraîchissement. |
| Journal | Ouvrir le journal du duo sur A et B. | Les auteurs et les signes correspondent aux envois. |
| Demande volontaire | Envoyer « T’es où ? ». Sur l’autre appareil, choisir « Pas maintenant », puis répondre manuellement. | L’annulation conserve la demande ; la réponse choisie arrive sans position. |
| Notifications | Activer les notifications sur B. Mettre TesOu en arrière-plan, verrouiller l’écran et envoyer un signe depuis A. | Une alerte générique TesOu apparaît, sans position ni nom du proche sur l’écran verrouillé. |
| Désactivation | Désactiver les notifications sur B, attendre la confirmation puis envoyer un autre signe depuis A. | Le signe reste consultable dans TesOu ; aucune nouvelle alerte n’apparaît. |
| Coupure réseau | Couper Internet sur B, essayer une action, puis rétablir Internet. | L’état hors ligne est explicite et les échanges reprennent sans double envoi automatique. |
| Position refusée | Si l’autorisation n’est pas encore accordée, essayer le partage en réponse à une demande et refuser l’autorisation. | Aucune position n’est transmise. |
| Position volontaire | Accepter un partage ponctuel, puis ouvrir sa carte sur l’autre appareil. | Le point correspond au partage choisi ; il ne se déplace pas automatiquement. |
| Retrait du point | Retirer le partage depuis son appareil d’origine. | La consultation du point devient impossible après confirmation du retrait et actualisation. |
| Expiration | Effectuer un nouveau partage et attendre plus de 15 minutes. | Le point devient inaccessible ; le nettoyage du serveur est confirmé par le précontrôle. |
| Personnalisation | Renommer un duo, choisir un portrait et un groupe, puis relancer TesOu. | Les choix restent sur l’appareil qui les a faits. |
| Photo sur ancien Android | Si un appareil Android 7 ou 8 est disponible, sélectionner une photo comme portrait. | Une vignette est proposée et conservée après confirmation. |
| Lisibilité | Activer de grands caractères et ouvrir réponses, journal, groupes et code de secours. | Les textes, actions et confirmations restent accessibles par défilement. |
| Retrait du duo | Sur ces profils de test, retirer le duo et confirmer. | Les échanges sont coupés ; un journal déjà ouvert se ferme après synchronisation. |

Pour un essai d’envoi, tenir compte du rafraîchissement de 10 secondes et du réseau.
Pour les alertes, espacer de plus de 30 secondes deux envois du même type dans
le même sens : le serveur limite leur fréquence, indépendamment de l’enregistrement du signe.
Un enregistrement confirmé ne prouve ni la lecture du signe ni la réception de
la notification. L’application n’affiche pas d’accusé de lecture.

## Code de secours et mise à jour

Pour le secours, prévoir une **installation de test vierge distincte** : un autre
appareil ou un émulateur. Conserver les installations A et B pendant l’essai.

1. Recréer un duo de test si nécessaire. Sur A, créer un code de secours et le
   conserver dans un gestionnaire de mots de passe, hors de la messagerie.
2. Interrompre l’application puis revenir : le code doit rester masqué jusqu’à
   l’action volontaire d’affichage.
3. Vérifier la copie dans TesOu : une copie incorrecte doit produire un message
   visible, puis la copie correcte doit être acceptée. Conserver ce même code.
4. Sur l’installation vierge, restaurer avant toute association ou création d’un
   autre code de secours. Vérifier les duos et les signes restaurés avec B.

Le caractère à usage unique est couvert par `supabase/tests/recovery.sql`.
Une répétition manuelle doit utiliser une autre installation vierge de test.
Les portraits, surnoms, groupes et réglages de notification restent locaux.

Pour les mises à jour, utiliser deux builds successifs avec **le même certificat
durable**, sans désinstallation. Vérifier le code de partage, les duos, les choix
locaux et la réception des alertes après mise à jour. Le fichier témoin conservé
sur émulateur ne suffit pas à valider ces données applicatives réelles.

## Invitations par lien et QR code

Utiliser deux profils de test et la même version Android signée sur les deux
téléphones. Appliquer la migration d’invitations avant l’essai. L’hôte
`tesou-invitations.vercel.app` doit servir la page de repli et
`/.well-known/assetlinks.json` avec le certificat de la version testée.

1. Sur A, ouvrir **Proches → Inviter un proche**, saisir un prénom et envoyer
   le lien à B. Ouvrir le lien depuis le message sur B, TesOu fermé. Vérifier
   le prénom affiché et fermer l’invitation. Aucun duo ne doit apparaître.
2. Rouvrir le même lien sur B avec TesOu déjà ouvert. Accepter et vérifier le
   même numéro de duo sur les deux téléphones. Envoyer un signe dans chaque
   sens, dont un avec l’écran du destinataire verrouillé.
3. Créer une autre invitation. Afficher son QR code, le scanner avec
   l’appareil photo du deuxième téléphone et vérifier que l’écran
   d’acceptation s’ouvre. Un duo déjà présent ne doit pas être dupliqué.
4. Depuis un appareil de test dépourvu de TesOu, ouvrir un lien et vérifier
   les instructions d’installation et de reprise. Après installation,
   rouvrir l’invitation depuis le message d’origine.
5. Vérifier que l’appareil qui émet une invitation ne peut pas se l’appliquer
   lui-même. Les tests SQL contrôlent aussi l’expiration, l’usage unique et
   la reprise après une réponse perdue.

## Critères de passage à la suite

Les fonctions d’échange, les notifications, le consentement au partage et sa fin,
ainsi que la récupération, doivent être testés avant une diffusion élargie.
Un parcours non exécuté reste `NON TESTÉ`. Les échecs sont accompagnés d’une
description courte des actions et du résultat observé, sans données personnelles.
