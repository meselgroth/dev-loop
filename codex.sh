# Agent backend for the `codex` CLI (Codex CLI; uses the `exec` subcommand).
# Sourced by dev-loop.sh. Must export:
#   AGENT_BIN              binary to run
#   AGENT_ARGV_PREFIX      bash array of argv elements before the prompt
#   AGENT_CLEANUP_PATTERN  pattern for pkill -f on EXIT
AGENT_BIN="${CODEX_BIN:-codex}"
AGENT_ARGV_PREFIX=("$AGENT_BIN" "exec")
AGENT_CLEANUP_PATTERN="codex exec"
