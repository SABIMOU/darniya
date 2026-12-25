# DarNiya

Application mobile de démonstration pour des rencontres sérieuses en vue du mariage, en français et en arabe.

*« Dir niya » : aie une bonne intention.*

| Découvrir | Profil | Messagerie | En arabe |
|---|---|---|---|
| ![Liste de profils avec score](docs/captures/decouvrir.png) | ![Fiche et points communs](docs/captures/profil.png) | ![Conversation](docs/captures/messagerie.png) | ![Interface de droite à gauche](docs/captures/arabe.png) |

> Projet de démonstration : tous les profils sont fictifs, l'application n'est pas publiée sur les stores et n'a pas d'utilisateurs.

## Essayer

**Sans serveur.** Les données fictives restent en mémoire :

```bash
cd app && flutter run
```

**Avec l'API et PostgreSQL :**

```bash
docker compose up --build
cd app && flutter run --dart-define=API_URL=http://10.0.2.2:8080   # émulateur Android
```

Les comptes fictifs `salma@demo.invalid` et `adam@demo.invalid` (mot de passe `demo-darniya`) permettent de dialoguer entre deux appareils.

## Fonctions

- Inscription en trois étapes, réservée aux personnes majeures, puis connexion
- Profil modifiable : projet de mariage, enfants, priorités, visibilité
- Suggestions filtrées par âge et par ville, avec un score dont chaque point est expliqué
- Demande d'échange, à accepter ou refuser avant toute conversation
- Messagerie en temps réel, avec accusé de lecture et renvoi après une coupure
- Alerte avant d'envoyer un numéro, une adresse e-mail ou un lien
- Blocage, signalement, export des données et suppression du compte

## Architecture

```
app/   Flutter · Riverpod · go_router · Dio
  lib/data       contrat DarniyaApi : HttpApi (serveur) ou DemoApi (mémoire)
  lib/core       session, fournisseurs d'état, thème
  lib/features   écrans, et ChatController pour l'état de la messagerie
api/   Kotlin · Ktor · SQL · Flyway
  Accounts       comptes, sessions, profils
  Relations      suggestions, demandes, blocages, signalements
  Messaging      conversations, historique, temps réel
  Rules          validation et score, sans dépendance technique
```

L'application ne connaît que l'interface `DarniyaApi`. Le mode démonstration et les tests remplacent donc le serveur sans toucher aux écrans.

## Choix techniques

| Problème | Choix |
|---|---|
| Deux personnes se choisissent au même instant | Un verrou PostgreSQL par couple et une contrainte d'unicité : une seule conversation est créée |
| Le réseau coupe pendant l'envoi | L'application renvoie le message avec le même identifiant, le serveur l'enregistre une seule fois |
| Des messages arrivent pendant qu'on remonte l'historique | Pagination par identifiant plutôt que par décalage |
| Plusieurs appels échouent car le jeton a expiré | Ils partagent un seul renouvellement |
| Un téléphone lent bloquerait les autres | L'envoi temps réel n'attend jamais, et l'application recharge ce qui manque à la reconnexion |

## Sécurité et vie privée

- Mots de passe hachés avec Argon2id, tentatives limitées par adresse IP
- Jeton d'accès de 15 minutes. Le jeton de renouvellement sert une fois, et sa réutilisation révoque la session
- Jetons conservés dans le Keystore Android ou le trousseau iOS
- Messages chiffrés en base (AES-256-GCM). **Ce n'est pas du chiffrement de bout en bout** : le serveur détient la clé
- Nom de famille retiré par l'API elle-même tant que l'accord n'est pas mutuel
- Aucune question sur la religion : la [loi 09-08](https://www.cndp.ma) classe les convictions religieuses parmi les données sensibles. Les ajouter serait une décision à prendre avec un conseil juridique
- En production, l'API refuse de démarrer sans ses secrets ou avec les profils fictifs

## Tests

```bash
cd api && TEST_DB_URL=jdbc:postgresql://localhost:5432/darniya_test ./gradlew test
cd app && flutter gen-l10n && flutter test
cd app && flutter test test_e2e --dart-define=API_URL=http://localhost:8080   # avec l'API démarrée
```

Les tests de l'API utilisent un vrai PostgreSQL, car les verrous et les contraintes font partie du comportement. Ils vident la base indiquée : créez `darniya_test` pour eux.

## Limites connues

- L'inscription ne vérifie pas encore l'adresse e-mail, et révèle si une adresse est déjà utilisée
- Pas de photos, de notifications push ni de réinitialisation du mot de passe
- Les signalements sont enregistrés, mais il n'existe pas d'interface de modération
- Le temps réel fonctionne sur une seule instance de l'API ; en ajouter demanderait `LISTEN/NOTIFY` ou Redis
- Les suggestions sont calculées sur 200 profils au maximum
- La version iOS n'a pas été compilée ni testée sur un appareil

## Configuration de l'API

| Variable | Rôle |
|---|---|
| `APP_ENV` | `production` rend les secrets obligatoires |
| `DB_URL`, `DB_USER`, `DB_PASSWORD` | Connexion PostgreSQL |
| `JWT_SECRET` | 32 caractères au minimum |
| `MESSAGE_KEY` | 32 octets en base64 (`openssl rand -base64 32`) |
| `ALLOWED_ORIGINS` | Origines web autorisées, séparées par des virgules |
| `DEMO_SEED` | `true` crée les profils fictifs, hors production |

Polices : El Messiri et Readex Pro, sous licence OFL (`app/assets/fonts`).
