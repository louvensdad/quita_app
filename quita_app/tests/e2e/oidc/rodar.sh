#!/usr/bin/env bash
# Ponta a ponta com provedor OIDC real (Keycloak), PostgreSQL isolado, backend e front, mais backup e restauração.
# Requer: Docker, Java 21, Maven, Google Chrome, Node 22+ (para os scripts) e o build Angular em dist/quita-web/browser
# (npm run build com Node 22.22.3+). Não toca no banco de desenvolvimento: usa o projeto Compose "quita-e2e" na porta 55432.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"; WORK="$(mktemp -d)"; BROWSER="${BROWSER_DIR:-$ROOT/dist/quita-web/browser}"
export COMPOSE_PROJECT_NAME=quita-e2e COMPOSE_FILE=compose.yaml:../tests/e2e/oidc/compose.e2e.yaml DATABASE_PASSWORD=quita-e2e-senha
KC_PORT="${KC_PORT:-8180}"; export KC_PORT  # porta do Keycloak de teste; troque se 8180 estiver ocupada
PIDS=()
cleanup() { for p in "${PIDS[@]:-}"; do kill "$p" 2>/dev/null || true; done; docker rm -f quita-e2e-keycloak >/dev/null 2>&1 || true; (cd "$ROOT/backend" && docker compose down -v >/dev/null 2>&1) || true; rm -rf "$WORK"; }
trap cleanup EXIT
[ -f "$BROWSER/index.html" ] || { echo "Build Angular não encontrado em $BROWSER" >&2; exit 1; }
docker run -d --name quita-e2e-keycloak -p 127.0.0.1:${KC_PORT}:8080 -e KC_BOOTSTRAP_ADMIN_USERNAME=admin -e KC_BOOTSTRAP_ADMIN_PASSWORD=admin-somente-teste \
  -v "$ROOT/tests/e2e/oidc/realm-quita-teste.json:/opt/keycloak/data/import/realm.json:ro" quay.io/keycloak/keycloak:26.4.2 start-dev --import-realm >/dev/null
(cd "$ROOT/backend" && docker compose up -d --wait postgres >/dev/null && mvn -q package -DskipTests)
for i in $(seq 1 90); do curl -sf http://127.0.0.1:${KC_PORT}/realms/quita/.well-known/openid-configuration >/dev/null && break; sleep 2; done
(cd "$ROOT/backend" && DATABASE_URL=jdbc:postgresql://127.0.0.1:55432/quita DATABASE_USERNAME=quita OIDC_ISSUER_URI=http://127.0.0.1:${KC_PORT}/realms/quita PORT=8080 \
  exec java -jar target/quita-api-1.0.0-SNAPSHOT.jar > "$WORK/backend.log" 2>&1) & PIDS+=($!)
node "$ROOT/tests/e2e/oidc/servidor-front.mjs" "$BROWSER" 4200 http://127.0.0.1:8080 http://127.0.0.1:${KC_PORT}/realms/quita quita-web & PIDS+=($!)
for i in $(seq 1 90); do curl -sf http://127.0.0.1:8080/actuator/health >/dev/null && break; sleep 1; done
node "$ROOT/tests/e2e/oidc/login-real.mjs" "$WORK/chrome"
cd "$ROOT/backend"
FILE="$(scripts/backup.sh "$WORK/backups")"
count() { for t in app_user budget debt payment balance_adjustment plan_version scenario savings_goal savings_move savings_plan consent audit_event flyway_schema_history; do echo "$t=$(docker compose exec -T postgres psql -U quita -d "$1" -At -c "select count(*) from $t")"; done; }
diff <(count quita) <(scripts/restore.sh "$FILE" quita_restore_teste | grep '=') && echo "BACKUP E RESTAURAÇÃO: contagens iguais"
if grep -qiE "ana@|bruno@|Bearer |eyJ|senha" "$WORK/backend.log"; then echo "Dados sensíveis no log do backend" >&2; exit 1; fi
echo "LOGS DO BACKEND: sem tokens, e-mails ou senhas"
