#!/usr/bin/env bash
#
# obsidian-autocommit.sh
# Commit diario automático del vault de Obsidian con el formato observado
# en `git log --oneline`:  update: DD-MM-YYYY
#
# Uso:
#   ./obsidian-autocommit.sh            # usa $OBSIDIAN_REPO o /home/lester/Obsidian
#   ./obsidian-autocommit.sh /ruta/vault
#
# No hace commit los fines de semana (sábado y domingo).
# Programado por el timer de usuario obsidian-autocommit.timer
# (OnCalendar Mon..Fri 23:55, Persistent=true), que recupera la
# ejecución perdida si el equipo estaba apagado a esa hora.

set -o nounset
set -o pipefail

REPO="${1:-${OBSIDIAN_REPO:-/home/lester/Obsidian}}"
BRANCH="${OBSIDIAN_BRANCH:-main}"
REMOTE="${OBSIDIAN_REMOTE:-origin}"
LOG_FILE="${OBSIDIAN_COMMIT_LOG:-$HOME/.local/state/obsidian-autocommit.log}"

# Fecha del día en formato DD-MM-YYYY (igual que el histórico de commits)
TODAY="$(date +%d-%m-%Y)"
MSG="update: ${TODAY}"

log() {
  local ts
  ts="$(date '+%Y-%m-%d %H:%M:%S')"
  printf '[%s] %s\n' "$ts" "$*"
}

# Asegura el directorio de logs
mkdir -p "$(dirname "$LOG_FILE")"

# Evita ejecuciones solapadas (cron + manual)
LOCK_FILE="/tmp/obsidian-autocommit.lock"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  log "Ya hay una ejecución en curso; salgo."
  exit 0
fi

# Redirige toda la salida al log
exec >>"$LOG_FILE" 2>&1

log "=== Inicio autocommit (repo: $REPO, branch: $BRANCH) ==="

# No commitear en fin de semana (sábado=6, domingo=7)
DOW="$(date +%u)"
if [ "$DOW" -ge 6 ]; then
  log "Fin de semana (día $DOW). No se hace commit."
  log "=== Fin ==="
  exit 0
fi

if [ ! -d "$REPO/.git" ]; then
  log "ERROR: '$REPO' no es un repositorio git. Abortando."
  exit 1
fi

cd "$REPO" || { log "ERROR: no puedo entrar a $REPO"; exit 1; }

# Verifica que el remoto exista antes de intentar push
if ! git remote get-url "$REMOTE" >/dev/null 2>&1; then
  log "ADVERTENCIA: el remoto '$REMOTE' no existe. Solo haré commit local."
  DO_PUSH=0
else
  DO_PUSH=1
fi

# Sincroniza la rama actual
git checkout "$BRANCH" >/dev/null 2>&1 || log "ADVERTENCIA: no pude cambiar a '$BRANCH'."

git add -A

if git diff --cached --quiet; then
  log "Sin cambios para commitear. Nada que hacer."
  log "=== Fin ==="
  exit 0
fi

# Commit con el formato del histórico
if git commit -m "$MSG" >/dev/null 2>&1; then
  log "Commit creado: $MSG"
else
  log "ERROR: falló el commit."
  exit 1
fi

# Push opcional
if [ "$DO_PUSH" -eq 1 ]; then
  if git push "$REMOTE" "$BRANCH" >>"$LOG_FILE" 2>&1; then
    log "Push OK a $REMOTE/$BRANCH."
  else
    log "ERROR: falló el push a $REMOTE/$BRANCH (el commit local ya existe)."
  fi
fi

log "=== Fin ==="
