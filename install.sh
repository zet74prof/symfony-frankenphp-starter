#!/usr/bin/env bash
# Intégration du pack symfony-frankenphp-starter dans un projet Symfony.
# Usage : ./install.sh /chemin/vers/mon-projet   (ou ./install.sh . dans le projet)
set -euo pipefail

TARGET="${1:-.}"
TARGET="$(cd "$TARGET" && pwd)"
PACK="$(cd "$(dirname "$0")/pack" && pwd)"

say()  { printf '\033[1;32m[pack]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[pack]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[pack]\033[0m %s\n' "$*" >&2; exit 1; }

APP="$(basename "$TARGET")"
APP="$(printf '%s' "$APP" | tr '[:upper:]' '[:lower:]')"   # en minuscules (nom d'image Docker)

# ---------- Vérifications ----------
[ -f "$TARGET/composer.json" ] || die "$TARGET ne semble pas être un projet Symfony (composer.json absent)"
[ -f "$TARGET/bin/console" ]   || die "bin/console absent : pas une application Symfony"

req_check() {
  grep -q "\"$1\"" "$TARGET/composer.json" && return 0
  warn "Package manquant : $1 -> lancez : composer require $1"
  return 1
}
MISSING=0
req_check "symfony/runtime"              || MISSING=1   # worker FrankenPHP
req_check "symfony/mailer"               || MISSING=1
req_check "symfony/messenger"            || MISSING=1
req_check "doctrine/doctrine-bundle"     || MISSING=1
req_check "symfonycasts/tailwind-bundle" || MISSING=1
req_check "symfony/brevo-mailer"         || MISSING=1
[ "$MISSING" = 0 ] || die "Installez d'abord les packages manquants ci-dessus, puis relancez."

if [ -f "$TARGET/Dockerfile" ]; then
  warn "Un Dockerfile existe déjà : sauvegardé en Dockerfile.bak"
  cp "$TARGET/Dockerfile" "$TARGET/Dockerfile.bak"
fi

# ---------- Copie des fichiers ----------
say "Copie des fichiers du pack dans $TARGET"
install -d "$TARGET/frankenphp/conf.d"
for f in Dockerfile .dockerignore compose.prod.yaml .env.prod.example DEPLOY.md; do
  cp "$PACK/$f" "$TARGET/$f"
done
for f in Caddyfile docker-entrypoint.sh; do
  cp "$PACK/frankenphp/$f" "$TARGET/frankenphp/$f"
done
for f in 10-app.ini 20-app.prod.ini 20-app.dev.ini; do
  cp "$PACK/frankenphp/conf.d/$f" "$TARGET/frankenphp/conf.d/$f"
done
chmod +x "$TARGET/frankenphp/docker-entrypoint.sh" 2>/dev/null || true

# ---------- Personnalisation (nom du projet) ----------
say "Personnalisation avec le nom du projet : $APP"
for f in Dockerfile compose.prod.yaml .env.prod.example DEPLOY.md; do
  # sed portable (GNU et BSD/macOS) : pas de sed -i, on passe par un temporaire
  sed "s/__APP__/$APP/g" "$TARGET/$f" > "$TARGET/$f.tmp" && mv "$TARGET/$f.tmp" "$TARGET/$f"
done

# ---------- Patch config/packages/framework.yaml (trusted_proxies) ----------
FW="$TARGET/config/packages/framework.yaml"
if [ -f "$FW" ] && ! grep -q trusted_proxies "$FW"; then
  say "Ajout de trusted_proxies dans config/packages/framework.yaml"
  # q = simple quote, pour ne pas imbriquer de quotes dans le programme awk
  awk -v q="'" '{
    print
    if ($0 ~ /^framework:[[:space:]]*$/ && !done) {
      print "    # Derrière un reverse-proxy qui termine le HTTPS : on ne fait confiance"
      print "    # aux en-têtes X-Forwarded-* que depuis son IP (variable TRUSTED_PROXIES)."
      print "    trusted_proxies: " q "%env(default::TRUSTED_PROXIES)%" q
      print "    trusted_headers: [" q "x-forwarded-for" q ", " q "x-forwarded-host" q ", " q "x-forwarded-proto" q ", " q "x-forwarded-port" q "]"
      done = 1
    }
  }' "$FW" > "$FW.tmp" && mv "$FW.tmp" "$FW"
fi

# ---------- Patch .gitignore (/ .env.prod) ----------
GI="$TARGET/.gitignore"
if [ -f "$GI" ] && ! grep -q '/.env.prod' "$GI"; then
  say "Ajout de /.env.prod dans .gitignore"
  printf '\n###> déploiement prod ###\n/.env.prod\n###< déploiement prod ###\n' >> "$GI"
fi

# ---------- Suite ----------
cat <<EOF

Terminé. Prochaines étapes :

1. Créez votre fichier d'environnement :
     cp .env.prod.example .env.prod
     chmod 600 .env.prod
   Renseignez au minimum : SERVER_NAME, APP_SECRET, MARIADB_PASSWORD,
   MARIADB_ROOT_PASSWORD et MAILER_DSN (Brevo API : brevo+api://CLE@default).

2. Lancez la stack :
     docker compose --env-file .env.prod -f compose.prod.yaml up -d --build --wait

3. Lisez DEPLOY.md pour le détail (reverse-proxy, sauvegardes, mises à jour).
EOF
