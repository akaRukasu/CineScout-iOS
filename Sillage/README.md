# Sillage 2.0 pour iPhone

Sillage est une application indépendante de CinéScout. Elle fonctionne à partir d’iOS 17 et utilise les commandes Liquid Glass à partir d’iOS 26.

## Nouveautés de la version 2

- **Pour toi** regroupe la rotation du moment, les artistes proches, les découvertes hors des habitudes et la presse. Balaye les pochettes ou touche la flèche. « Renouveler » dépriorise les dix premiers albums. Les filtres combinent un degré de proximité, plusieurs genres ou ambiances, une période, la présence d’une critique et les artistes absents du profil.
- **Explorer** permet de partir d’un artiste ou d’un album. Un artiste repère sert de point de départ même sans compte connecté, lorsque le catalogue local connaît son univers.
- **Univers** relie 22 scènes musicales. Les recommandations tiennent compte des liens entre les scènes et des notes d’écoute. Les fiches expliquent les raisons disponibles, sans pourcentage d’affinité artificiel.
- **Journal → Mes artistes** gère les artistes masqués et les repères. Saisis le nom exact, y compris si l’artiste n’a pas encore été proposé. Tu peux aussi toucher les points de suspension de la sélection ou maintenir une pochette. Un artiste masqué disparaît des propositions, des mixtapes, des univers et de la presse. Les correspondances utilisent le nom affiché, en ignorant les accents et la casse, et reconnaissent les collaborations séparées par les crédits courants. Un alias très différent peut devoir être masqué séparément. La recherche directe et les listes personnelles restent accessibles.
- **Déjà écouté** enregistre une écoute sans lui donner de note. **Mon avis** propose une note facultative de 1 à 5 étoiles, la date et un commentaire privé. Les 4 et 5 étoiles renforcent les affinités, les 1 et 2 les réduisent. Les 3 étoiles et les écoutes sans note restent neutres. Les disques écoutés quittent la sélection et la liste d’attente. Le journal conserve un avis modifiable par album. Retirer un avis n’efface rien dans Apple Music.
- **Ma mixtape** propose un titre par album parmi 3, 5, 7 ou 10 disques, dans la limite des résultats et des pistes disponibles. Les flèches permettent de remplacer une piste. La création d’une playlist demande une confirmation distincte. Un échec de connexion, une indisponibilité régionale ou la limite de requêtes du catalogue public peuvent réduire la liste. La lecture intégrée et l’export nécessitent les autorisations Apple Music adaptées.

## Première écoute

1. Ouvre **Pour toi**. Balaye une pochette pour changer de disque. Le bouton de lecture aléatoire renouvelle la sélection. Le marque-page place l’album dans **À écouter**, sur cet iPhone.
2. Touche le profil en haut à droite, puis **Autoriser l’accès à ma musique**. Accepte la demande d’iOS si tu souhaites personnaliser les propositions. Sillage ne demande aucun mot de passe.
3. Vérifie le mode affiché dans **Mes écoutes**. En mode **Apple Music**, l’application peut recevoir des écoutes récentes, des propositions du compte et des artistes similaires. Les compteurs indiquent les données effectivement reçues. En mode **Bibliothèque de l’iPhone**, elle utilise les morceaux que l’app Musique rend visibles sur l’appareil, leurs genres, le nombre et la date des écoutes disponibles. Le mode **Sans connexion** utilise les favoris, la presse et le catalogue public.
4. Dans **Explorer**, saisis un nom ou sélectionne un artiste dans tes goûts. **Albums** lance une recherche classique. **Artistes proches** propose d’autres artistes et écarte les disques repérés dans tes écoutes. Quelques rapprochements musicaux sont intégrés, par exemple pour Massive Attack et Portishead. Si Apple Music ne trouve rien, tu peux activer la recherche complémentaire via Deezer puis la relancer.
5. Ouvre la fiche d’un album. **Ajouter à Apple Music** demande à Apple de l’enregistrer. L’app affiche la confirmation après la réponse d’Apple. Si l’ajout est refusé ou impossible à confirmer, **Ouvrir dans Apple Music** mène à la fiche du disque pour vérifier ta bibliothèque.

## D’où viennent les propositions ?

La sélection associe les genres, la fréquence et la récence d’écoute, les favoris, les artistes similaires et les recommandations personnelles disponibles. Les albums déjà repérés dans les écoutes, masqués ou gardés pour plus tard sont exclus de la sélection. Deux éditions proches peuvent être regroupées. Apple peut ne fournir qu’une partie de l’historique, donc un ancien disque écouté ailleurs peut réapparaître. La recherche et la rubrique **Presse** restent consultables pour tous les albums.

Le catalogue public d’Apple utilise la France par défaut puis le pays du compte lorsqu’il est disponible. Les [flux de Pitchfork](https://pitchfork.com/info/rss/) alimentent les chroniques, les distinctions et les rééditions. Un disque n’est rattaché à une nouvelle critique qu’en cas de correspondance unique du titre et de l’artiste. Une chronique ordinaire sans note n’apporte aucun bonus. L’anthologie intégrée et les univers réunissent seize critiques avec liens directs, notes de la rédaction et avis des lecteurs relevés lors de sa création. Les avis peuvent évoluer sur Pitchfork. Leur influence sur le classement augmente avec le nombre de votes, tout en restant inférieure à celle de la rédaction. Dans **Presse → Archives**, tu peux trier selon les lecteurs ou la rédaction. Les conseils d’écoute en français sont rédigés pour Sillage.

Les données d’écoute sont analysées sur l’appareil et restent en mémoire pendant la session. L’application conserve localement le journal, les notes et commentaires, les artistes masqués, les repères, les favoris, les exclusions, des références aux sélections récentes et les préférences. Pour une mise à jour, conserve le même identifiant et la même équipe de signature et ne désinstalle pas Sillage si tu souhaites préserver ces données. Apple reçoit les recherches de catalogue. L’option Deezer, désactivée initialement, transmet à Deezer le nom d’artiste explicitement choisi si la recherche de proximité d’Apple n’aboutit pas. Sillage ne lui envoie aucune liste de morceaux.

## Signature et services Apple

Le fichier IPA livré est non signé. Il faut le signer pour l’installer sur un iPhone. Pour utiliser les fonctionnalités personnelles de MusicKit, l’équipe qui signe l’app doit [activer MusicKit sur son identifiant d’application](https://developer.apple.com/help/account/services/musickit/). Une nouvelle signature avec un autre identifiant peut ne pas préserver cet accès. Le compte, l’abonnement, le pays et les autorisations iOS peuvent également limiter les fonctions. La bibliothèque de l’appareil peut être vide si aucun morceau n’est visible.

## Construction du projet

Depuis ce dossier, avec Xcode 26.3 et XcodeGen installés sur un Mac, exécuter les commandes suivantes.

```sh
swift Checks/MakeIcon.swift
xcodegen generate
open Sillage.xcodeproj
```

Dans Xcode, sélectionner l’équipe et l’identifiant d’app qui dispose de MusicKit pour une installation signée. Le projet utilise la [génération automatique du jeton MusicKit](https://developer.apple.com/documentation/musickit/using-automatic-token-generation-for-apple-music-api). Aucune clé privée n’est distribuée avec l’app.

Le flux GitHub Actions **Sillage • Apple Music** vérifie le classement, la correspondance des chroniques, les API iPhone, le binaire et les ressources de l’IPA. Les captures optionnelles utilisent l’anthologie de démonstration sur simulateur, sans accès à un compte personnel.
