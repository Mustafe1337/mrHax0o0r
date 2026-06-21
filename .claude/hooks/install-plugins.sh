#!/bin/bash
# SessionStart hook: klonar och installerar Claude Code-plugins som
# skills-directory plugins under ~/.claude/skills/. Pluginen laddas som
# "<name>@skills-dir" vid sessionsstart.
#
# Claude Code on the web kör i en ny, ephemeral container för varje session
# (bara repot klonas på nytt, ~/.claude är tomt), så denna hook installerar om
# pluginen vid varje sessionsstart.
#
# Installerar:
#   - superpowers      (hela repot obra/superpowers)
#   - frontend-design  (underkatalog i anthropics/claude-plugins-official)
#
# Idempotent och non-interaktiv. All informativ utskrift går till stderr så att
# stdout hålls rent (SessionStart-stdout tolkas som kontext av Claude Code).
set -euo pipefail

# Kör bara i Claude Code on the web (remote). Lokalt sköts installationen manuellt.
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

SKILLS_DIR="${HOME}/.claude/skills"
mkdir -p "${SKILLS_DIR}"

log() { printf '[install-plugins] %s\n' "$1" >&2; }

# Installerar ett plugin vars innehåll utgör hela git-repot.
#   $1 = plugin-namn (målkatalog), $2 = git-url
install_full_repo_plugin() {
  local name="$1" url="$2" dest="${SKILLS_DIR}/$1"
  if [ -d "${dest}/.git" ]; then
    log "${name}: uppdaterar befintlig installation"
    git -C "${dest}" pull --ff-only >/dev/null 2>&1 || log "${name}: pull misslyckades, behåller befintlig version"
  elif [ -f "${dest}/.claude-plugin/plugin.json" ]; then
    log "${name}: redan installerat, hoppar över"
  else
    log "${name}: klonar ${url}"
    rm -rf "${dest}"
    git clone --depth 1 "${url}" "${dest}" >&2
  fi
}

# Installerar ett plugin som ligger som en underkatalog i ett större repo.
# Använder sparse checkout för att bara hämta den relevanta katalogen.
#   $1 = plugin-namn (målkatalog), $2 = git-url, $3 = sökväg i repot
install_subdir_plugin() {
  local name="$1" url="$2" subpath="$3" dest="${SKILLS_DIR}/$1"
  if [ -f "${dest}/.claude-plugin/plugin.json" ]; then
    log "${name}: redan installerat, hoppar över"
    return 0
  fi
  log "${name}: hämtar ${subpath} från ${url}"
  local tmp
  tmp="$(mktemp -d)"
  if git clone --depth 1 --filter=blob:none --sparse "${url}" "${tmp}" >&2 \
     && git -C "${tmp}" sparse-checkout set "${subpath}" >&2 \
     && [ -f "${tmp}/${subpath}/.claude-plugin/plugin.json" ]; then
    rm -rf "${dest}"
    cp -r "${tmp}/${subpath}" "${dest}"
    log "${name}: installerat i ${dest}"
  else
    log "${name}: VARNING: hämtning misslyckades"
  fi
  rm -rf "${tmp}"
}

install_full_repo_plugin "superpowers" "https://github.com/obra/superpowers.git"
install_subdir_plugin    "frontend-design" "https://github.com/anthropics/claude-plugins-official.git" "plugins/frontend-design"

# Säkerställ att superpowers hook-scripts är körbara (frontend-design har inga hooks).
chmod +x "${SKILLS_DIR}/superpowers/hooks/run-hook.cmd" "${SKILLS_DIR}/superpowers/hooks/session-start" 2>/dev/null || true

for p in superpowers frontend-design; do
  if [ -f "${SKILLS_DIR}/${p}/.claude-plugin/plugin.json" ]; then
    log "klar: ${p}@skills-dir tillgängligt"
  else
    log "VARNING: ${p} verkar inte korrekt installerat"
  fi
done
