# Agent backend for the `claude` CLI (Claude Code).
# Sourced by dev-loop.sh. Must export:
#   AGENT_BIN              binary to run
#   AGENT_ARGV_PREFIX      bash array of argv elements before the prompt
#   AGENT_CLEANUP_PATTERN  pattern for pkill -f on EXIT
AGENT_BIN="${CLAUDE_BIN:-claude}"
AGENT_ARGV_PREFIX=("$AGENT_BIN" "-p")
AGENT_CLEANUP_PATTERN="claude -p"
