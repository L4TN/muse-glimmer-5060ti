#!/usr/bin/env bash
# Open Claude Code using Muse instead of Claude. Only this session is affected; plain `claude` stays as it is.
# Works on its own: copy just this file to another Linux or macOS machine.
#   ./claude-muse.sh                                             # Muse on this machine
#   MUSE_URL=https://<machine>.<tailnet>.ts.net ./claude-muse.sh   # Muse on another machine, through the password proxy
# The password is read from MUSE_KEY, or from the file ~/.config/muse/key, or typed when neither exists.
set -euo pipefail
MUSE_URL="${MUSE_URL:-http://127.0.0.1:18080}"
MUSE_URL="${MUSE_URL%/}"; MUSE_URL="${MUSE_URL%/v1}"      # Claude Code adds /v1/messages itself
MODEL="${MUSE_ALIAS:-Muse-Glimmer-1.5-30B}"
KEY_FILE="${MUSE_KEY_FILE:-$HOME/.config/muse/key}"
KEY="${MUSE_KEY:-}"
if [ -z "$KEY" ]; then
  case "$MUSE_URL" in
    http://127.0.0.1:*|http://localhost:*) KEY=local ;;   # no password on the machine itself
    *) if [ -s "$KEY_FILE" ]; then KEY="$(tr -d '\r\n' < "$KEY_FILE")"
       else read -rsp "Muse password: " KEY; echo; fi ;;
  esac
fi
export ANTHROPIC_BASE_URL="$MUSE_URL"
export ANTHROPIC_AUTH_TOKEN="$KEY"
export ANTHROPIC_MODEL="$MODEL"
export ANTHROPIC_DEFAULT_HAIKU_MODEL="$MODEL"             # Claude Code also calls these three by itself
export ANTHROPIC_DEFAULT_SONNET_MODEL="$MODEL"
export ANTHROPIC_DEFAULT_OPUS_MODEL="$MODEL"
export CLAUDE_CODE_MAX_CONTEXT_TOKENS="${MUSE_CTX:-262144}"   # otherwise it assumes 1M and compacts too late
exec claude "$@"
