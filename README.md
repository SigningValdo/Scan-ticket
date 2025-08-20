# E‑Ticket (Flutter App)

Application mobile Flutter pour la validation/scan de billets (QR code) avec authentification NextAuth (Next.js) et gestion de session par cookies.

Cette app consomme une API backend (projet Next.js "Tickets_Plateform"). Vous devez lancer le backend et configurer l’URL dans l’app.

---

## Sommaire

- Présentation
- Architecture & Dossiers
- Prérequis
- Configuration (baseUrl)
- Lancer le backend (Next.js)
- Lancer l’app Flutter
- Authentification & Cookies
- Fonctionnalité de Scan
- Dépannage (troubleshooting)

---

## Présentation

- Authentification via NextAuth (credentials) et stockage de session par cookies HTTP.
- Lecture de QR codes pour marquer les billets comme "USED" côté backend.
- Cible Android/iOS/Web/Desktop (Flutter).

---

## Architecture & Dossiers

Principaux chemins de ce repo:

- `lib/main.dart`: point d’entrée Flutter (widget `AuthWrapper`).
- `lib/screens/login_screen.dart`: écran de connexion.
- `lib/screens/scanner_screen.dart`: écran de scan de QR code.
- `lib/auth.dart`: client NextAuth côté Flutter (cookies, session, requêtes).
- `lib/client.dart`: utilitaires HTTP/clients (si nécessaires).
- `lib/constants.dart`: constantes de configuration (incluant `baseUrl`).

Plateformes:

- `android/`, `ios/`, `web/`, `macos/`, `windows/`, `linux/`: dossiers générés par Flutter pour chaque plateforme.

---

## Prérequis

- Flutter 3.x+ et Dart SDK installés
- Un émulateur/simulateur (Android Studio / Xcode) ou un device réel
- Node.js 18+ et pnpm/yarn/npm pour le backend Next.js
- Backend Next.js du projet: `Tickets_Plateform` (accessible dans un repo/dossier à part)

Vérifier Flutter:

```bash
flutter --version
flutter doctor
```

---

## Configuration (baseUrl)

Mettre à jour l’URL du backend dans `lib/constants.dart` (importé partout comme `package:eticket/constants.dart`). Exemple:

```dart
// lib/constants.dart
const String baseUrl = "http://localhost:3000"; // ou votre IP locale sur le réseau
```

Conseils:

- Sur mobile physique, utilisez l’IP de votre machine sur le LAN (ex: `http://192.168.1.10:3000`).
- Assurez-vous que le backend accepte les requêtes depuis le device (même réseau, pas de firewall bloquant).

---

## Lancer le backend (Next.js)

Dans le dossier du backend `Tickets_Plateform` (Next.js):

1) Installez les deps et configurez la base Prisma

```bash
pnpm install # (ou yarn / npm install)
pnpm prisma migrate dev
pnpm prisma generate
pnpm dev
```

2) Variables NextAuth (exemple):

- NEXTAUTH_URL: `http://localhost:3000`
- NEXTAUTH_SECRET: une chaîne aléatoire

Le backend expose notamment:

- `POST /api/auth/callback/credentials`
- `GET /api/auth/session`
- `POST /api/admin/tickets/scan`

---

## Lancer l’app Flutter

Dans ce dossier (Flutter):

```bash
flutter pub get
flutter run -d macos   # ou -d chrome / -d ios / -d android
```

Vérifiez que `baseUrl` pointe vers le backend lancé.

---

## Exemple de configuration .env (Backend Next.js)

Dans `Tickets_Plateform/.env` (exemples pour dev):

```env
# URL publique du site Next.js
NEXTAUTH_URL=http://localhost:3000

# Secret pour signer les tokens NextAuth
NEXTAUTH_SECRET=changeme-long-random-secret

# Base de données Prisma (exemples)
# SQLite local (fichier `prisma/dev.db`)
DATABASE_URL="file:./dev.db"

# OU Postgres
# DATABASE_URL=postgresql://user:password@localhost:5432/tickets?schema=public

# Optionnel: fait confiance à l'hôte pour les cookies derrière proxy
# AUTH_TRUST_HOST=true
```

Après modification:

```bash
pnpm prisma migrate dev
pnpm prisma generate
pnpm dev
```

Note: en local HTTP, NextAuth utilise `next-auth.session-token` (non `__Secure-...`). En prod HTTPS, les cookies `__Secure-...` sont utilisés.

---

## Authentification & Cookies (important)

Références code: `lib/auth.dart` (`NextAuthClient`).

- L’app récupère le token CSRF (`/api/auth/csrf`).
- Login credentials: POST `/api/auth/callback/credentials`.
- Les cookies `next-auth.session-token` (ou `__Secure-next-auth.session-token`) et `next-auth.csrf-token` sont extraits du header `Set-Cookie` et stockés dans `SharedPreferences`.
- Chaque requête suivante inclut l’en‑tête `Cookie` reconstruit à partir du stockage local.
- La session est récupérée via `GET /api/auth/session` et stockée (`nextauth_session`).

Points clés:

- Parsing `Set-Cookie` gère correctement les dates `Expires=Wed, ...` (voir `_splitSetCookie()` dans `lib/auth.dart`).
- Le CSRF stocké est décodé et normalisé (si valeur encodée `token%7Chash`, on garde la partie `token`).

---

## Fonctionnalité de Scan

Références code: `lib/screens/scanner_screen.dart`.

- Après connexion, accédez à l’écran de scan (icône et UI dédiées).
- Le scan lit un `qrCode` et envoie une requête au backend `POST /api/admin/tickets/scan` avec le cookie de session.
- Côté backend, le ticket passe à l’état `USED` si valide. Les erreurs (déjà utilisé, introuvable) sont renvoyées par l’API.

Conseils tests:

- Affichez des QR codes valides générés au préalable.
- Sur le backend, suivez les logs de `app/api/admin/tickets/scan/route.ts`.

---

## Captures d’écran (exemples à ajouter)

Placez vos images dans `docs/` ou `assets/` et référencez‑les ici:

- Écran de connexion
  - `docs/login.png`
- Écran de scan
  - `docs/scan.png`

Exemple d’insertion Markdown:

```md
![Login](docs/login.png)
![Scan](docs/scan.png)
```

---

## Dépannage (Troubleshooting)

**Cookies non pris en compte / session nulle**

- Vérifiez que l’URL `baseUrl` est correcte et accessible depuis le device.
- Assurez-vous que la réponse login renvoie bien des cookies `Set-Cookie` (regarder la console/device logs).
- Sur HTTP (non HTTPS), NextAuth utilise `next-auth.session-token` (pas les cookies `__Secure-...`).

**CORS / Réseau**

- Testez l’endpoint du backend via un navigateur depuis le device/simulateur.
- Si Android émulateur: `10.0.2.2` pointe vers `localhost` de la machine hôte.

**Erreurs scanner**

- Vérifiez les permissions caméra.
- Assurez-vous que le JSON envoyé contient la bonne clé `qrCode`.

---

## Commandes utiles

```bash
flutter clean && flutter pub get
flutter run -d chrome
flutter build apk --release
```

Backend:

```bash
pnpm dev
pnpm prisma studio
```

---

## Contribution

1) Fork/branch
2) Ajoutez vos modifications (respecter l’architecture existante)
3) Tests locaux (login, récupération de session, scan)
4) Ouvrez une PR

---

## Liens utiles

- Flutter: https://docs.flutter.dev/
- NextAuth: https://next-auth.js.org/
- Prisma: https://www.prisma.io/docs
