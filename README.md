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
