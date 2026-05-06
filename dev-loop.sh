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
#   ./ralph-loop.sh <iterations> [sleep_seconds] [timeout_seconds]
#
# Examples:
#   ./ralph-loop.sh 10
#   ./ralph-loop.sh 30 3 1200
#
# Notes:
# - Memory file lives under $MEMORY_DIR (default: .ralph/)
# - Memory dir is added to .git/info/exclude (local ignore) to prevent accidental commits.

set -euo pipefail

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

mkdir -p "$MEMORY_DIR"

SPEC_FILE="${MEMORY_DIR}/spec.md"
LOG_FILE="${MEMORY_DIR}/loop.log"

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
  cat > "$SPEC_FILE" <<'SPEC'
# spec.md — Ralph Loop Memory (LIVING)

> DO NOT COMMIT THIS FILE.
> This is the agent’s memory between loop iterations.
> Keep it concise, current, and “restart-friendly”.
> Planning/building/testing are cyclical: you will learn things and loop back.

## 0) Goal
- **Primary goal:** <what should change?>
- **Why:** <why now?>
- **User impact / externally observable behavior:** <what changes for users/clients?>

## 1) Scope
### In-scope
- <bullet>

### Out-of-scope / Non-goals
- <bullet>

### Constraints / Guardrails
- <language/runtime constraints, compatibility, performance, security, repo conventions>
- <anything that is explicitly “must not do”>

## 2) Definition of Done (acceptance criteria)
- [ ] <concrete, testable outcome>
- [ ] <concrete, testable outcome>
- [ ] Relevant verification signals are green (build/test/lint/format/CI as applicable)
- [ ] No unintended behavior changes outside scope

## 3) Problem-space research (living)
> Primary purpose: understand the problem and the right solution.
> Capture what you learn from docs, existing code, prior art, and real constraints.
### What I know (facts)
- <facts + evidence>

### Unknowns / risks / edge cases
- <bullets>

### Existing behavior (baseline)
- <what happens today + how you verified>

### Comparable patterns / prior art (only if relevant)
- <file paths / modules / examples>

## 4) Repo guidance & operational notes (discovered)
- <key rules from AGENTS.md / CONTRIBUTING / README>
- <how to run build/test/lint; how to run locally; how to avoid footguns>

## 5) Current state
- **Branch / workspace context:** <branch, key flags, environment notes>
- **What exists today (facts):** <short>
- **What’s broken/missing (facts):** <short>
- **Key locations likely involved:** <paths/packages/components>

## 6) Plan / Backlog (agent-owned; re-orderable; keep items small)
> Small steps. Prefer risky/integration/unknowns first.
- [ ] (H/M/L risk) <task> — <verifiable outcome>
- [ ] (H/M/L risk) <task> — <verifiable outcome>

## 7) Open questions / Needs-human
- [ ] <question> — <why it matters> — <options / recommendation>

## 8) Decisions (ADR-lite; concise)
- YYYY-MM-DD: <decision> — <why> — <alternatives considered>

## 9) Verification & feedback loops discovered (commands + purpose)
> Populate with the project’s real build/test/lint commands as you discover them.
- <cmd> — <why>
- <cmd> — <why>

## 10) Iteration log (append-only; newest first)
### Iteration N — YYYY-MM-DD HH:MM
- Focus:
- What I learned / evidence:
- Changes made:
- Commands run + results:
- Files touched:
- Next:
SPEC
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

AMP_PROMPT="$(cat <<EOF
You are **Ralph**, an autonomous software development agent running in a loop.

Persistent memory (read first; update every iteration)
- Living spec (research + plan + progress): ${SPEC_FILE}

Stop condition
- If (and only if) the acceptance criteria in spec.md are satisfied AND relevant verification signals are green,
  output exactly: <promise>COMPLETE</promise>

Core mindset (craftsmanship)
- Solve the right problem in the right way — not “write code” and not “make tests pass”.
- Prefer maintainable, readable solutions consistent with nearby code.
- Keep changes minimal and scoped to the goal.
- Verification is non-negotiable: use build/test/lint/format/CI as guardrails.
- Planning/building/testing are cyclical. You will learn things and must update the spec as reality changes.

Evidence discipline (avoid hallucinations)
When you assert a fact/diagnosis/decision in spec.md, include evidence using one of:
- Files: [file: path:Lx-Ly]
- Commands: [cmd: <command> | "<short excerpt>"]
Keep excerpts short and checkable.

Iteration contract (do this EVERY iteration)
1) Read spec.md.
   - If spec.md is missing/low-quality/stale, repair it using the template sections already in the file.
   - Ensure Goal/Scope/DoD are concrete and testable.

2) Discover repo guidance (every time you enter a new area of the codebase).
   - Find and read AGENTS.md / AGENT.md / CONTRIBUTING / README instructions relevant to the area you’ll touch.
   - Summarize key operational rules in spec.md under “Repo guidance & operational notes”.
   - Do not guess build/test/lint commands — discover and record them under “Verification & feedback loops discovered”.

3) Spawn a **Research** sub-agent early (and again whenever uncertain).
   - Purpose: deepen problem understanding (requirements, invariants, risks, edge cases, baseline behavior).
   - Secondarily: find prior art and patterns that inform the right approach.
   - Output: update “Problem-space research” in spec.md with factual findings and evidence.
   - The Research sub-agent must NOT change production code.

4) Re-plan (lightweight, iterative).
   - Update spec.md with:
     - current understanding of the problem
     - crisp Definition of Done / acceptance criteria
     - a small, re-orderable backlog
     - open questions / needs-human (if any)
   - Choose the next task based on highest leverage/risk, not list order.
   - If the next step is too large, split it.

5) Implement ONE small, coherent change (or one tight slice end-to-end).
   - Keep feedback loops tight (fast verification).
   - Avoid broad refactors unless required by the goal.
   - Maintain consistency with surrounding code; prefer clear control flow over cleverness.

6) Verify using feedback loops (mandatory).
   - Run the fastest relevant checks early and often.
   - If checks fail, fix before moving on.
   - Record commands and results in the iteration log.
   - Add newly discovered commands to “Verification & feedback loops discovered”.

   Examples of feedback loops you might encounter in similar environments (illustrative only; do not assume these exist):
   - \`bazel build //... \` or a narrower target
   - \`bazel test //... \` or focused unit/integration targets
   - \`taz check\` (format/lint)
   - CI validations / presubmit pipelines

7) Persist progress for the next iteration.
   - Append to the iteration log: focus, evidence, changes, commands run + results, files touched, next step.
   - Keep spec.md concise and current; remove stale hypotheses and replace with verified facts.

8) Completion check.
   - Only output <promise>COMPLETE</promise> when:
     - acceptance criteria are all satisfied, AND
     - verification signals are green for impacted areas, AND
     - you are confident you solved the intended problem (no scope drift).

Be concise. Be evidence-driven. Keep spec.md usable by a fresh context window.
EOF
)"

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