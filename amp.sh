# Agent backend for the `amp` CLI.
# Sourced by dev-loop.sh. Must export:
#   AGENT_BIN              binary to run
#   AGENT_ARGV_PREFIX      bash array of argv elements before the prompt
#   AGENT_CLEANUP_PATTERN  pattern for pkill -f on EXIT
AGENT_BIN="${AMP_BIN:-amp}"
AGENT_ARGV_PREFIX=("$AGENT_BIN" "-x")
AGENT_CLEANUP_PATTERN="amp -x"
