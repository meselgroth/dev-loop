# spec.md — Pluggable agent backend (`-a amp` / `-a claude` / `-a codex`)

## What

Make the agent CLI pluggable in [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh).

- Extract all agent-specific bits (binary name, invocation argv, env override, cleanup pattern) from `dev-loop.sh` into sourced backend files:
  - `dev-loop/amp.sh` — backend for the `amp` CLI (current behaviour).
  - `dev-loop/claude-code.sh` — backend for the `claude` CLI (Claude Code).
  - `dev-loop/codex.sh` — backend for the `codex` CLI (Codex CLI; uses the `exec` subcommand).
- Add `-a <agent>` flag to `dev-loop.sh` accepting `amp` (default), `claude`, or `codex`.
- Keep the shared `system-prompt.md` as-is — its content is agent-agnostic.

Behaviour:
- `bash dev-loop.sh` → `-a amp` (default), byte-identical to today.
- `bash dev-loop.sh -a claude` → uses `claude -p "<prompt>"`.
- `bash dev-loop.sh -a codex` → uses `codex exec "<prompt>"`.
- `-a` may appear before or after `-new` (both orderings supported); positional args (`iterations sleep timeout`) follow.
- Unknown agent → hard error.

## Why

- Lets me A/B different agents in the same loop harness without forking the script.
- Cleanly isolates the agent-specific surface (binary, flag, env override, kill pattern) so adding a future agent is a one-file change.
- Sets up the next todo (`-private` / `--visibility private`) — that flag can live in the per-agent backend file.

## Files

Read:
- [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh) — current `AMP_BIN`, `command -v` check, `perl -e 'alarm…' amp -x` invocation, `cleanup_amp` trap.
- [system-prompt.md](file:///Users/michael.e/work/dev-loop/system-prompt.md) — verify it's agent-agnostic (no `amp`-specific instructions) and can be reused for claude.

Create:
- `/Users/michael.e/work/dev-loop/amp.sh` — backend exporting `AGENT_BIN`, `AGENT_ARGV_PREFIX` (bash array), `AGENT_CLEANUP_PATTERN`.
- `/Users/michael.e/work/dev-loop/claude-code.sh` — same shape, for `claude`.
- `/Users/michael.e/work/dev-loop/codex.sh` — same shape, for `codex exec`.

Modify:
- [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh):
  - Parse `-a <agent>` (accept either order vs `-new`).
  - Default `AGENT="amp"`.
  - Map `AGENT` → backend file (`amp` → `amp.sh`, `claude` → `claude-code.sh`, `codex` → `codex.sh`); hard error on anything else.
  - `source` the backend file (which sets `AGENT_BIN`, `AGENT_ARGV_PREFIX`, `AGENT_CLEANUP_PATTERN`).
  - Replace `AMP_BIN` references with `AGENT_BIN`.
  - Replace `"$AMP_BIN" -x "$AMP_PROMPT"` with `"${AGENT_ARGV_PREFIX[@]}" "$AMP_PROMPT"`.
  - Replace hardcoded `pkill -9 -f "amp -x"` with `pkill -9 -f "$AGENT_CLEANUP_PATTERN"`.

## Steps

- [x] Create `amp.sh` (`AGENT_BIN`/`AGENT_ARGV_PREFIX`/`AGENT_CLEANUP_PATTERN`, honours `AMP_BIN` env).
- [x] Create `claude-code.sh` (honours `CLAUDE_BIN`, invokes `claude -p`).
- [x] Create `codex.sh` (honours `CODEX_BIN`, invokes `codex exec`).
- [x] In `dev-loop.sh`:
  - [x] Added `-a <agent>` / `-new` parser (either order; positional args follow).
  - [x] Validates `AGENT` ∈ {`amp`, `claude`, `codex`}; maps to backend file; hard error otherwise.
  - [x] Hard errors if backend file missing.
  - [x] Sources `$AGENT_FILE` after parsing.
  - [x] Removed `AMP_BIN="${AMP_BIN:-amp}"`; per-agent env vars live in their backend files.
  - [x] `command -v "$AGENT_BIN"` with generic error message that names the agent + backend file.
  - [x] Perl/exec uses `"${AGENT_ARGV_PREFIX[@]}" "$AMP_PROMPT"`.
  - [x] `cleanup_amp` → `cleanup_agent` using `$AGENT_CLEANUP_PATTERN`; `amp_rc` → `agent_rc`.
  - [x] Startup log includes `agent=${AGENT}` and `Agent backend: ${AGENT_FILE}`.
  - [x] Header usage comment documents `-a <agent>` with examples.

## Decisions

- **Backend mechanism:** sourced shell files (vs subcommand dispatch or env-var-only config). Keeps shared loop logic in one place; agent files are tiny config (~3 lines each) and live next to `dev-loop.sh`.
- **Interface (small + boring):** three variables — `AGENT_BIN`, `AGENT_ARGV_PREFIX` (bash array), `AGENT_CLEANUP_PATTERN`. No functions needed; the `perl alarm | tee` pipeline stays inline in `dev-loop.sh` so `PIPESTATUS[0]` capture is unaffected.
- **Filename for claude backend:** `claude-code.sh` (matches the user's todo text).
- **Filename for amp backend:** `amp.sh` (matches the user's todo text).
- **Shared prompt:** keep one `system-prompt.md` for both agents — content is agent-agnostic. No per-agent prompt file for now.
- **Env override naming:** `AMP_BIN` and `CLAUDE_BIN` (per-agent override stays in each backend, not a single `AGENT_BIN` env var, so users can have both configured simultaneously).
- **Arg-parse order:** support `-a` and `-new` in either order before positional args — using a small loop, not `getopts` (so `-new` can keep its current "consume optional starter prompt" semantics).
- **Unknown agent:** hard error with a message listing valid choices.

## Tests

No automated tests — personal shell harness. Verify manually:

1. **Default unchanged.** Stub `amp` on PATH that prints `<promise>COMPLETE</promise>`; run `bash dev-loop.sh 1 0 30` from a fresh tmp dir → completes on iteration 1.
2. **`-a amp` explicit.** Same stub; `bash dev-loop.sh -a amp 1 0 30` → completes.
3. **`-a claude`.** Stub `claude` on PATH; `bash dev-loop.sh -a claude 1 0 30` → completes. Verify `loop.log` shows it ran the claude stub (e.g., stub also echoes `RAN_CLAUDE`).
4. **`-a codex`.** Stub `codex` on PATH; `bash dev-loop.sh -a codex 1 0 30` → completes. Stub asserts `$1` is `exec` and `$2` is the prompt.
5. **Argv inspection.** Stub `claude` writes `"$@"` to `/tmp/argv.txt`; confirm first arg is `-p` and second arg is the assembled prompt text. Same check for codex (`exec` + prompt).
6. **Order independence.** `bash dev-loop.sh -new "test" -a claude 1 0 30` and `bash dev-loop.sh -a claude -new "test" 1 0 30` both work and produce equivalent behaviour.
7. **Unknown agent.** `bash dev-loop.sh -a gemini 1 0 30` → hard error, non-zero exit, message lists valid choices.
8. **Missing backend file.** Temporarily rename `amp.sh` → confirm hard error.
9. **Cleanup.** After a `-a claude` run, verify EXIT trap calls `pkill` with `claude -p` pattern (use `bash -x` and grep the trace for the pkill line).

## Q&A

1. **Agent CLI assumption — claude.** I confirmed `claude -p "<prompt>"` is the non-interactive equivalent of `amp -x "<prompt>"` via `claude --help`. OK to use `-p` as the only flag, or do you want `--dangerously-skip-permissions` (or similar) baked in by default? My default: just `-p`, leave permissions to the user's claude config. **OK?** No enable dangerously-skip-permissions
1b. **Agent CLI assumption — codex.** Confirmed `codex exec "<prompt>"` is the non-interactive form (`codex exec --help`). My default: just `exec <prompt>`, no extra flags — leave sandbox/approval mode to the user's `~/.codex/config.toml`. (Alternatives: bake in `--sandbox workspace-write` or `--ask-for-approval never` for an unattended loop.) **OK?** bake in `--sandbox workspace-write`
2. **Shared system-prompt.md.** The current prompt is agent-agnostic (no `amp`-specific text). Keep a single shared `system-prompt.md`, vs splitting into `amp-system-prompt.md` / `claude-system-prompt.md`? My default: single shared file. **OK**
3. **Filename for the claude backend.** Todo says "claude-code.sh" — keeping that. **OK** (Alternative: `claude.sh` for consistency with `-a claude`.)
4. **`-a` flag value vs file.** I'm mapping `-a amp` → `amp.sh` and `-a claude` → `claude-code.sh` (asymmetric). Or should I make `-a claude-code` the canonical form? My default: the short value `claude` maps to `claude-code.sh`. **OK**
5. **Backwards compat for AMP_BIN env var.** Keep honouring `AMP_BIN` (only when `-a amp` is selected). **OK**
