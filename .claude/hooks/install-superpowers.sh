#!/bin/bash
# SessionStart hook: klonar och installerar superpowers-pluginet som en
# skills-directory plugin i ~/.claude/skills/superpowers.
#
# Eftersom Claude Code on the web kör i en ny, ephemeral container för varje
# session (bara repot klonas på nytt, ~/.claude är tomt) installerar denna hook
# om pluginet vid varje sessionsstart. Pluginet laddas som "superpowers@skills-dir".
#
# Idempotent och non-interaktiv. All informativ utskrift går till stderr så att
# stdout hålls rent (SessionStart-stdout tolkas som kontext av Claude Code).
set -euo pipefail

# Kör bara i Claude Code on the web (remote). Lokalt sköts installationen manuellt.
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

REPO_URL="https://github.com/obra/superpowers.git"
DEST="${HOME}/.claude/skills/superpowers"

log() { printf '[install-superpowers] %s\n' "$1" >&2; }

if [ -d "${DEST}/.git" ]; then
  # Redan installerat med git-historik: uppdatera om möjligt (best effort).
  log "uppdaterar befintlig installation i ${DEST}"
  git -C "${DEST}" pull --ff-only >/dev/null 2>&1 || log "pull misslyckades, behåller befintlig version"
elif [ -f "${DEST}/.claude-plugin/plugin.json" ]; then
  # Redan installerat utan git-historik: lämna som det är.
  log "redan installerat i ${DEST}, hoppar över"
else
  # Färsk installation.
  log "klonar ${REPO_URL} till ${DEST}"
  rm -rf "${DEST}"
  mkdir -p "$(dirname "${DEST}")"
  git clone --depth 1 "${REPO_URL}" "${DEST}" >&2
fi

# Säkerställ att pluginets hook-scripts är körbara.
chmod +x "${DEST}/hooks/run-hook.cmd" "${DEST}/hooks/session-start" 2>/dev/null || true

if [ -f "${DEST}/.claude-plugin/plugin.json" ]; then
  version="$(grep -o '"version"[^,]*' "${DEST}/.claude-plugin/plugin.json" | head -1 | grep -o '[0-9][0-9.]*' || echo '?')"
  log "klar: superpowers@skills-dir v${version} tillgängligt i ${DEST}"
else
  log "VARNING: installationen verkar ofullständig (saknar plugin.json)"
fi
