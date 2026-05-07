# spec.md — Improve dev-loop.sh

## What

Add a `-new` mode to `dev-loop.sh` that bootstraps a fresh dev-loop session, and externalise the embedded spec template to a sibling file.

Behaviour:
- `bash ../dev-loop.sh -new` — replaces this manual idiom: `rm -f .amp-dev-loop/*.*; rm -f status.txt; bash ../dev-loop.sh`
  - Backs up the existing `.amp-dev-loop/spec.md` (if any) to `<dev-loop-dir>/spec-bkup/<branch>-spec.md`. If that filename exists, suffix-increment: `<branch>-spec-2.md`, `<branch>-spec-3.md`, … `<dev-loop-dir>` is the directory containing `dev-loop.sh`.
  - Wipes everything matching `${MEMORY_DIR}/*.*` (includes `loop.log`, `iteration-*.out`, `spec.md`) and `status.txt` in `$PWD`.
  - Seeds `${MEMORY_DIR}/spec.md` from `<dev-loop-dir>/working-spec.md`.
  - Then proceeds with the normal loop using existing iteration/sleep/timeout defaults.
- `bash ../dev-loop.sh -new "some prompt text"` — same as above, except the seed is built in memory: take `<dev-loop-dir>/template-spec.md` and insert `"some prompt text"` on the line immediately after the `## Initial prompt (expand into below template):` heading. Write the result to `${MEMORY_DIR}/spec.md`.
- Without `-new`: behaviour unchanged. If `spec.md` is missing, it is created from `<dev-loop-dir>/template-spec.md` (replaces the previous embedded heredoc init).

`-new` must be the first positional argument. Remaining positional args (`iterations`, `sleep_seconds`, `timeout_seconds`) shift accordingly.

## Why

- Repeated manual incantation (`rm -f .amp-dev-loop/*.*; rm -f status.txt; bash ../dev-loop.sh`) is error-prone and loses prior spec history.
- Backing up the prior spec keyed on branch name preserves work-in-progress context across loop resets.
- Externalising the template makes editing the spec scaffold trivial without touching shell code.
- Letting `-new` accept an inline starter prompt removes the manual edit-then-run step for kicking off a new task.

## Files

Read:
- [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh) — current implementation; embedded heredoc template at lines 56–140, prompt at 153–230.

Create:
- `/Users/michael.e/work/dev-loop/template-spec.md` — extracted template (current heredoc body verbatim, lines 58–138).
- `/Users/michael.e/work/dev-loop/working-spec.md` — copy of `template-spec.md` with the line under `## Initial prompt (expand into below template):` left blank (cursor lands here when editing).
- `/Users/michael.e/work/dev-loop/spec-bkup/.gitkeep` — empty file to ensure the directory exists.

Modify:
- [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh):
  - Resolve `DEV_LOOP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"` near the top so the script works when invoked via `bash ../dev-loop.sh` from a sibling working directory.
  - Parse `-new [optional prompt string]` as the first positional arg; shift remaining args.
  - Replace the embedded heredoc init block with: if `${SPEC_FILE}` missing → `cp "${DEV_LOOP_DIR}/template-spec.md" "${SPEC_FILE}"`.
  - Add `-new` handling that runs before the existing `mkdir -p "$MEMORY_DIR"` / `touch "$LOG_FILE"` lines so backup happens before wipe.
  - Update the `Usage:` comment block to document `-new`.

## Steps

- [ ] Extract current embedded template (lines 58–138 of [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh)) verbatim into `template-spec.md`.
- [ ] Create `working-spec.md` as a copy of `template-spec.md` (blank line under the `## Initial prompt` heading).
- [ ] Create `spec-bkup/.gitkeep`.
- [ ] Modify `dev-loop.sh`:
  - [ ] Add `DEV_LOOP_DIR` resolution from `${BASH_SOURCE[0]}`.
  - [ ] Add arg parser: if `$1 == "-new"`, set `NEW_SESSION=1`, shift; if next arg is non-empty and does not look like a number, treat it as `NEW_PROMPT`, shift.
  - [ ] Implement `backup_existing_spec`:
    - Resolve branch via `git rev-parse --abbrev-ref HEAD 2>/dev/null || echo nogit`; sanitize `/` → `-`.
    - Target `${DEV_LOOP_DIR}/spec-bkup/${branch}-spec.md`; if exists, increment suffix `-2`, `-3`, … until free.
    - `cp` only if `${SPEC_FILE}` exists.
  - [ ] Implement `wipe_memory`: `rm -f "${MEMORY_DIR}"/*.* "$PWD/status.txt"`.
  - [ ] Implement `seed_spec_from_working`: `cp "${DEV_LOOP_DIR}/working-spec.md" "${SPEC_FILE}"`.
  - [ ] Implement `seed_spec_with_prompt "$prompt"`: use `awk` to copy `template-spec.md` to `${SPEC_FILE}`, inserting the prompt on the line after the `## Initial prompt (expand into below template):` heading.
  - [ ] If `NEW_SESSION=1`: backup → `mkdir -p "$MEMORY_DIR"` → wipe → seed (prompt variant if `NEW_PROMPT` set, else working-spec variant).
  - [ ] Replace existing missing-spec heredoc init with `cp "${DEV_LOOP_DIR}/template-spec.md" "${SPEC_FILE}"`.
  - [ ] Update `Usage:` comment block: document `-new` and `-new "prompt"` forms.
  - [ ] Preserve: `set -euo pipefail`, `MEMORY_DIR` / `AMP_BIN` env overrides, perl alarm timeout idiom, `.git/info/exclude` local ignore, `log()` helper, `cleanup_amp` trap.

## Tests

No automated tests — personal shell harness. Verify manually:

1. `bash ../dev-loop.sh -new "Add foo to bar"` from a fresh working dir: confirm `${MEMORY_DIR}/spec.md` matches `template-spec.md` with `Add foo to bar` inserted on the line after `## Initial prompt (expand into below template):`. Confirm loop starts.
2. Run `-new` again with existing `spec.md` present: confirm prior spec backed up to `spec-bkup/<branch>-spec.md`. Run a third time: confirm `<branch>-spec-2.md` is created.
3. `bash ../dev-loop.sh -new` (no prompt): confirm `${MEMORY_DIR}/spec.md` byte-equals `working-spec.md`.
4. `bash ../dev-loop.sh` (no `-new`): confirm prior behaviour — existing `spec.md` reused; missing `spec.md` created from `template-spec.md` (no embedded heredoc).
5. `bash ../dev-loop.sh -new "prompt" 5 2 600`: confirm positional iteration args still parse correctly (loop runs 5 iterations, 2s sleep, 600s timeout).
6. From a non-git directory, `-new` still works (branch falls back to `nogit`).
