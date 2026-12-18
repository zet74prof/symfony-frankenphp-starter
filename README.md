# symfony-frankenphp-starter

Pack de déploiement Docker pour projets **Symfony 8** (PHP 8.4, Asset Mapper +
Tailwind, MariaDB, Messenger) : application servie par **FrankenPHP** (PHP avec
Caddy intégré), base **MariaDB**, et envoi de mails asynchrones via **Messenger**
et l'**API Brevo**.

Pensé pour être intégré dans un projet Symfony existant en une commande.

## Intégration dans votre projet

```bash
# 1. Récupérer le pack (n'importe où)
git clone https://github.com/zet74prof/symfony-frankenphp-starter.git
cd symfony-frankenphp-starter

# 2. L'installer dans votre projet Symfony
./install.sh /chemin/vers/mon-projet

# 3. Configurer l'environnement de production
cd /chemin/vers/mon-projet
cp .env.prod.example .env.prod
chmod 600 .env.prod
$EDITOR .env.prod    # SERVER_NAME, APP_SECRET, mots de passe MariaDB, MAILER_DSN Brevo

# 4. Lancer
docker compose --env-file .env.prod -f compose.prod.yaml up -d --build --wait
```

## Ce que fait `install.sh`

- vérifie les packages requis (`symfony/runtime`, `mailer`, `messenger`,
  `doctrine-bundle`, `tailwind-bundle`, `symfony/brevo-mailer`) ;
- copie `Dockerfile`, `frankenphp/`, `compose.prod.yaml`, `.dockerignore`,
  `.env.prod.example` et `DEPLOY.md` dans votre projet ;
- personnalise les fichiers avec le **nom de votre projet** (nom d'image Docker,
  noms MariaDB, domaines) ;
- ajoute `trusted_proxies` dans `config/packages/framework.yaml` (usage derrière
  un reverse-proxy qui termine le HTTPS) ;
- ajoute `/.env.prod` à `.gitignore` (jamais de secrets dans Git).

## Architecture déployée

```
Internet --HTTPS--> reverse-proxy (certificat du domaine public)
                        |  HTTP (LAN)
                        v
        FrankenPHP sur le serveur Debian (port 80)
             |                |
        service "php"   service "messenger" (mails asynchrones)
             |                |
        MariaDB  <----  (file d'attente en base)
```

- **php** : FrankenPHP sert l'application (mode worker, HTTP/2 et 3, gzip).
- **messenger** : consomme la file des mails (Brevo API) ; Docker relance le
  conteneur, pas besoin de supervisord.
- **database** : MariaDB 11 ; les migrations Doctrine s'exécutent au démarrage.

## Prérequis côté projet

- Symfony 8 / PHP >= 8.4, Asset Mapper + Tailwind (pas de Node.js), Doctrine,
  Messenger avec `SendEmailMessage` routé vers un transport `async` ;
- un serveur Debian avec Docker Engine et le plugin Compose ;
- un compte Brevo et une clé **API v3** (`MAILER_DSN=brevo+api://CLE@default`).

## Documentation complète

Voir `DEPLOY.md` (copié dans votre projet) : installation Docker sur Debian 13,
gestion des secrets, exposition via reverse-proxy, sauvegardes chiffrées,
mises à jour, diagnostic des mails.

## Provenance

Pack extrait d'un déploiement réel (projet `conventio2`) : chaque fichier a été
validé en production, corrections incluses (ordre Tailwind/Asset Mapper,
bibliothèques partagées de l'image finale, healthcheck du worker, schémas
Brevo valides).

## Dépannage : les pièges classiques

| Symptôme | Cause | Correctif |
| --- | --- | --- |
| **Page blanche** en local (`http://localhost:PORT`) | Caddy route par en-tête `Host`. Si `SERVER_NAME` contient un port (`http://localhost:8010`), Caddy attache ce site à un serveur interne sur ce port... alors que le trafic entre toujours par le port 80 du conteneur : aucun site ne matche, réponse 200 vide | `SERVER_NAME=http://localhost` **sans le port publié** (`HTTP_PORT=8010` gère le port), et `DEFAULT_URI=http://localhost:8010` pour l'URL publique ; côté reverse-proxy, réécrire `Host` vers `SERVER_NAME` et transmettre le nom public dans `X-Forwarded-Host` |
| `Malformed parameter "url"` au démarrage | Mot de passe de base avec `+`, `/`, `=` (base64) dans `DATABASE_URL` | Générer les mots de passe avec `openssl rand -hex 24` |
| `could not find driver` | Extension PDO de la base absente de l'image | Vérifier la ligne `install-php-extensions` du Dockerfile (`pdo_mysql` pour MariaDB) |
| Conteneur `messenger` unhealthy | Healthcheck hérité de l'image (FrankenPHP port 2019), jamais actif dans le worker | Le compose fourni a un healthcheck dédié : ne pas le supprimer |
| `535 Authentication failed` (mails) | Clé API Brevo utilisée en SMTP, ou clé SMTP utilisée en API | SMTP et API ont des clés distinctes ; pour l'API : `brevo+api://CLE@default` |
| `sed -i` en erreur sur macOS | `sed -i` BSD exige un suffixe de sauvegarde | Utiliser un pipeline GNU/BSD (voir `install.sh`) |
