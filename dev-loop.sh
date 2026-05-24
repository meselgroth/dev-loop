#!/usr/bin/env bash
# ralph-loop.sh
# Self-contained Ralph-style autonomous development loop harness for the `amp` CLI.
#
# What this is:
# - Runs the SAME agent prompt in a loop.
# - The agent uses a single *living* spec.md as persistent memory (plan + research + progress).
# - The agent chooses the next task based on priority/risk and current evidence.
# - The loop stops early only when the agent outputs: <promise>COMPLETE</promise>
#
# Usage:
#   ./dev-loop.sh [iterations] [sleep_seconds] [timeout_seconds]
#   ./dev-loop.sh -new [iterations] [sleep_seconds] [timeout_seconds]
#   ./dev-loop.sh -new "starter prompt text" [iterations] [sleep_seconds] [timeout_seconds]
#
# `-new` modes (must be the first argument):
#   -new                  Backup existing ${MEMORY_DIR}/spec.md to <dev-loop-dir>/spec-bkup/<branch>-spec.md
#                         (suffix-incrementing on collision), wipe ${MEMORY_DIR}/*.* and ./status.txt,
#                         then seed ${MEMORY_DIR}/spec.md from <dev-loop-dir>/working-spec.md.
#   -new "prompt"         Same as above, but seed by inserting "prompt" on the line after the
#                         "## Initial prompt (expand into below template):" heading of
#                         <dev-loop-dir>/template-spec.md.
#
# Examples:
#   ./dev-loop.sh 10
#   ./dev-loop.sh 30 3 1200
#   ./dev-loop.sh -new
#   ./dev-loop.sh -new "Add foo to bar"
#   ./dev-loop.sh -new "Add foo to bar" 30 3 1200
#
# Notes:
# - Memory file lives under $MEMORY_DIR (default: .amp-dev-loop/)
# - Memory dir is added to .git/info/exclude (local ignore) to prevent accidental commits.
# - When `spec.md` is missing (without `-new`), it is seeded from <dev-loop-dir>/template-spec.md.

set -euo pipefail

DEV_LOOP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- Parse `-new` (first arg only) -------------------------------------------
NEW_SESSION=0
NEW_PROMPT=""
if [[ "${1:-}" == "-new" ]]; then
  NEW_SESSION=1
  shift
  # Treat the next arg as the starter prompt iff it's non-empty and not numeric.
  if [[ $# -gt 0 && -n "${1:-}" && ! "${1}" =~ ^[0-9]+$ ]]; then
    NEW_PROMPT="$1"
    shift
  fi
fi

ITERATIONS="${1:-50}"
SLEEP_INTERVAL="${2:-10}"
TIMEOUT_SECONDS="${3:-1500}"

AMP_BIN="${AMP_BIN:-amp}"
MEMORY_DIR="${MEMORY_DIR:-.amp-dev-loop}"

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
#cd "$REPO_ROOT"

if ! command -v "$AMP_BIN" >/dev/null 2>&1; then
  echo "ERROR: 'amp' CLI not found. Install it or set AMP_BIN=/path/to/amp" >&2
  exit 127
fi

SPEC_FILE="${MEMORY_DIR}/spec.md"
LOG_FILE="${MEMORY_DIR}/loop.log"
STATUS_FILE="${PWD}/status.txt"
TEMPLATE_SPEC="${DEV_LOOP_DIR}/template-spec.md"
WORKING_SPEC="${DEV_LOOP_DIR}/working-spec.md"
BACKUP_DIR="${DEV_LOOP_DIR}/spec-bkup"
SYSTEM_PROMPT_FILE="${DEV_LOOP_DIR}/system-prompt.md"

# --- `-new` helpers ----------------------------------------------------------
backup_existing_spec() {
  [[ -f "$SPEC_FILE" ]] || return 0
  mkdir -p "$BACKUP_DIR"
  local branch
  branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || branch=""
  if [[ -z "$branch" || "$branch" == "HEAD" ]]; then
    branch="nogit"
  fi
  branch="${branch//\//-}"
  local target="${BACKUP_DIR}/${branch}-spec.md"
  if [[ -e "$target" ]]; then
    local n=2
    while [[ -e "${BACKUP_DIR}/${branch}-spec-${n}.md" ]]; do
      n=$((n + 1))
    done
    target="${BACKUP_DIR}/${branch}-spec-${n}.md"
  fi
  cp "$SPEC_FILE" "$target"
  echo "Backed up prior spec to: $target"
}

wipe_memory() {
  # Glob may not match; suppress and ignore.
  rm -f "${MEMORY_DIR}"/*.* 2>/dev/null || true
  rm -f "$STATUS_FILE" 2>/dev/null || true
}

seed_spec_from_working() {
  if [[ ! -f "$WORKING_SPEC" ]]; then
    echo "ERROR: working-spec not found at $WORKING_SPEC" >&2
    exit 1
  fi
  cp "$WORKING_SPEC" "$SPEC_FILE"
}

seed_spec_with_prompt() {
  local prompt="$1"
  if [[ ! -f "$TEMPLATE_SPEC" ]]; then
    echo "ERROR: template-spec not found at $TEMPLATE_SPEC" >&2
    exit 1
  fi
  awk -v p="$prompt" '
    { print }
    !done && /^## Initial prompt \(expand into below template\):/ {
      getline next_line
      print p
      print next_line
      done = 1
    }
  ' "$TEMPLATE_SPEC" > "$SPEC_FILE"
}

if [[ "$NEW_SESSION" -eq 1 ]]; then
  backup_existing_spec
  mkdir -p "$MEMORY_DIR"
  wipe_memory
  if [[ -n "$NEW_PROMPT" ]]; then
    seed_spec_with_prompt "$NEW_PROMPT"
  else
    seed_spec_from_working
  fi
fi

mkdir -p "$MEMORY_DIR"
touch "$LOG_FILE"

# Local-only ignore (prevents accidental commits; does not modify shared .gitignore).
if [[ -d ".git" ]]; then
  EXCLUDE_FILE=".git/info/exclude"
  touch "$EXCLUDE_FILE"
  if ! grep -qxF "$MEMORY_DIR" "$EXCLUDE_FILE" 2>/dev/null; then
    echo "$MEMORY_DIR" >> "$EXCLUDE_FILE"
  fi
fi

# Initialize spec.md if missing (living memory + research + progress tracker).
if [[ ! -f "$SPEC_FILE" ]]; then
  if [[ ! -f "$TEMPLATE_SPEC" ]]; then
    echo "ERROR: template-spec not found at $TEMPLATE_SPEC" >&2
    exit 1
  fi
  cp "$TEMPLATE_SPEC" "$SPEC_FILE"
fi

log() {
  local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $1"
  echo "$msg" | tee -a "$LOG_FILE"
}

cleanup_amp() {
  # Best-effort cleanup of orphan amp processes.
  pkill -9 -f "amp -x" 2>/dev/null || true
}
trap cleanup_amp EXIT

if [[ ! -f "$SYSTEM_PROMPT_FILE" ]]; then
  echo "ERROR: system-prompt not found at $SYSTEM_PROMPT_FILE" >&2
  exit 1
fi
# Only ${SPEC_FILE} is substituted; use `|` delimiter so `/` in the path is safe.
AMP_PROMPT="$(sed "s|\${SPEC_FILE}|${SPEC_FILE}|g" "$SYSTEM_PROMPT_FILE")"

log "Starting ralph-loop (iterations=${ITERATIONS}, sleep=${SLEEP_INTERVAL}s, timeout=${TIMEOUT_SECONDS}s)"
log "Repo root: ${REPO_ROOT}"
log "Memory dir: ${MEMORY_DIR}"
log "Spec: ${SPEC_FILE}"
log "Log: ${LOG_FILE}"

iteration=0
while [[ "$iteration" -lt "$ITERATIONS" ]]; do
  iteration=$((iteration + 1))
  log "=== Iteration ${iteration}/${ITERATIONS} ==="

  ITER_OUT="${MEMORY_DIR}/iteration-${iteration}.out"
  : > "$ITER_OUT"

  # Run amp with a portable timeout (perl alarm). Do not hard-fail the loop on amp errors/timeouts.
  set +e
  perl -e 'alarm shift; exec @ARGV' "$TIMEOUT_SECONDS" "$AMP_BIN" -x "$AMP_PROMPT" 2>&1 | tee -a "$LOG_FILE" "$ITER_OUT"
  amp_rc=${PIPESTATUS[0]}
  set -e

  if [[ "$amp_rc" -ne 0 ]]; then
    log "amp exited non-zero (rc=${amp_rc}); continuing loop"
  fi

  if grep -q "<promise>COMPLETE</promise>" "$ITER_OUT"; then
    log "Detected <promise>COMPLETE</promise>. Exiting."
    exit 0
  fi

  if [[ "$iteration" -lt "$ITERATIONS" ]]; then
    log "Sleeping ${SLEEP_INTERVAL}s..."
    sleep "$SLEEP_INTERVAL"
  fi

  # Truncate loop.log if too large (>10MB).
  if [[ -f "$LOG_FILE" ]]; then
    size_bytes="$(stat -f%z "$LOG_FILE" 2>/dev/null || stat -c%s "$LOG_FILE" 2>/dev/null || echo "0")"
    if [[ "$size_bytes" -gt 10485760 ]]; then
      tail -n 1500 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv "${LOG_FILE}.tmp" "$LOG_FILE"
      log "Log truncated to last 1500 lines"
    fi
  fi
done

log "Max iterations (${ITERATIONS}) reached without completion."
exit 1
