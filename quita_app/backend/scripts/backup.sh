#!/usr/bin/env bash
# Backup lógico do PostgreSQL do Quita (formato custom do pg_dump) com checksum SHA-256.
# Uso: scripts/backup.sh [pasta-de-destino]      (padrão: ./backups)
# Respeita COMPOSE_PROJECT_NAME e COMPOSE_FILE. Usuário e banco: DB_USER (quita) e DB_NAME (quita).
# O arquivo contém dados financeiros e pessoais: guarde cifrado e com acesso restrito.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST="${1:-backups}"; DB_USER="${DB_USER:-quita}"; DB_NAME="${DB_NAME:-quita}"
mkdir -p "$DEST"; chmod 700 "$DEST"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"; FILE="$DEST/quita-$STAMP.dump"
umask 077
docker compose exec -T postgres pg_dump -U "$DB_USER" -d "$DB_NAME" --format=custom --no-owner --no-privileges > "$FILE"
[ -s "$FILE" ] || { echo "Backup vazio, algo falhou." >&2; rm -f "$FILE"; exit 1; }
# Valida que o arquivo é legível pelo pg_restore antes de declarar sucesso.
docker compose exec -T postgres pg_restore --list < "$FILE" > /dev/null
sha256sum "$FILE" > "$FILE.sha256"
echo "$FILE"
