#!/usr/bin/env bash
# Restaura um backup do Quita em um banco NOVO (nunca sobrescreve o banco em uso).
# Uso: scripts/restore.sh <arquivo.dump> [banco-destino]   (padrão: quita_restore_AAAAMMDDHHMMSS)
# Confere o checksum, restaura e imprime a contagem de linhas por tabela para comparar com a origem.
set -euo pipefail
cd "$(dirname "$0")/.."
FILE="${1:?Informe o arquivo .dump}"; DB_USER="${DB_USER:-quita}"
TARGET="${2:-quita_restore_$(date -u +%Y%m%d%H%M%S)}"
[[ "$TARGET" =~ ^[a-z_][a-z0-9_]{0,62}$ ]] || { echo "Nome de banco inválido: $TARGET" >&2; exit 1; }
[ "$TARGET" != "${DB_NAME:-quita}" ] || { echo "Recuso restaurar por cima do banco em uso. Use outro nome e troque depois." >&2; exit 1; }
if [ -f "$FILE.sha256" ]; then sha256sum --check --status "$FILE.sha256" || { echo "Checksum não confere: $FILE" >&2; exit 1; }; fi
PSQL=(docker compose exec -T postgres psql -U "$DB_USER" -v ON_ERROR_STOP=1 -X -q)
"${PSQL[@]}" -d postgres -c "CREATE DATABASE $TARGET"
docker compose exec -T postgres pg_restore -U "$DB_USER" -d "$TARGET" --no-owner --no-privileges --exit-on-error < "$FILE"
"${PSQL[@]}" -d "$TARGET" -At -c "SELECT relname || '=' || n_live_tup FROM pg_stat_user_tables ORDER BY relname" > /dev/null
for t in app_user budget debt payment balance_adjustment plan_version scenario savings_goal savings_move savings_plan consent audit_event flyway_schema_history; do
  n=$("${PSQL[@]}" -d "$TARGET" -At -c "SELECT count(*) FROM $t" 2>/dev/null || echo "ausente")
  echo "$t=$n"
done
echo "Restaurado em: $TARGET"
