# spec.md — Move AMP_PROMPT to a separate file

## What

Externalise the embedded `AMP_PROMPT` heredoc in [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh) (currently lines ~163–238) into a sibling file `<dev-loop-dir>/amp-prompt.md`.

Behaviour:
- The prompt template lives in `<dev-loop-dir>/amp-prompt.md` with `${SPEC_FILE}` written verbatim as a placeholder.
- At loop startup, `dev-loop.sh` loads the file and substitutes `${SPEC_FILE}` with the resolved spec path, producing the runtime `AMP_PROMPT` string fed to `amp -x`.
- No change to runtime behaviour; the assembled prompt must be byte-identical to the current heredoc output.
- Missing `amp-prompt.md` is a hard error (consistent with how `template-spec.md` is treated).

## Why

- Editing the prompt currently requires editing shell code (risk of breaking quoting / heredoc).
- A standalone `.md` file is easier to read, diff, and iterate on.
- Sets up the next todo cleanly: making the agent swappable (`-a amp` / `-a claude`) — each agent gets its own prompt file.

## Files

Read:
- [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh) — current `AMP_PROMPT="$(cat <<EOF ... EOF)"` block.

Create:
- `/Users/michael.e/work/dev-loop/amp-prompt.md` — verbatim extract of the current heredoc body, with `${SPEC_FILE}` left as a literal placeholder string.

Modify:
- [dev-loop.sh](file:///Users/michael.e/work/dev-loop/dev-loop.sh):
  - Define `AMP_PROMPT_FILE="${DEV_LOOP_DIR}/amp-prompt.md"` alongside the other `${DEV_LOOP_DIR}/...` paths.
  - Replace the heredoc with: read file → substitute `${SPEC_FILE}` placeholder → assign to `AMP_PROMPT`.
  - Hard error if `AMP_PROMPT_FILE` missing (mirrors `template-spec.md` handling).

## Steps

- [x] Extract current heredoc body verbatim into `system-prompt.md` (kept the literal token `${SPEC_FILE}`; unescaped `\`` → `\`` since markdown doesn't need shell escaping).
- [x] In `dev-loop.sh`:
  - [x] Added `SYSTEM_PROMPT_FILE="${DEV_LOOP_DIR}/system-prompt.md"` alongside other `${DEV_LOOP_DIR}/...` paths.
  - [x] Removed the `AMP_PROMPT="$(cat <<EOF ... EOF)"` block.
  - [x] Replaced with sed-based loader (errors hard if file missing):
    ```
    if [[ ! -f "$SYSTEM_PROMPT_FILE" ]]; then
      echo "ERROR: system-prompt not found at $SYSTEM_PROMPT_FILE" >&2
      exit 1
    fi
    AMP_PROMPT="$(sed "s|\${SPEC_FILE}|${SPEC_FILE}|g" "$SYSTEM_PROMPT_FILE")"
    ```

## Decisions

- **Substitution mechanism:** `sed` with `|` delimiter, substituting only `${SPEC_FILE}`. Avoids `envsubst` portability concerns on macOS, and avoids `eval` (the prompt body contains backticks that would break under eval).
- **Placeholder syntax:** keep `${SPEC_FILE}` (matches the current heredoc) — readable and grep-able.
- **Filename:** `amp-prompt.md` — agent-name-prefixed to keep room for `claude-prompt.md` etc. in the next todo.

## Tests

No automated tests — personal shell harness. Verify manually:

1. `diff` check: from a fresh working dir, `bash ../dev-loop.sh -new "test" 1 0 30` with the stub `amp` on PATH → confirm loop runs and exits on `<promise>COMPLETE</promise>`.
2. Capture the assembled prompt: temporarily add `echo "$AMP_PROMPT" > /tmp/new-prompt.txt; exit 0` after assembly, run, then diff against a snapshot of the old heredoc output (`/tmp/old-prompt.txt`). Must be byte-identical.
3. Delete `amp-prompt.md` and re-run: confirm hard error message and non-zero exit.
4. `bash ../dev-loop.sh -new 1 0 30`: still works end-to-end (stub `amp` on PATH terminates the loop).

## Q&A

1. **Filename:** `amp-prompt.md` (vs `prompt.md`, `amp.prompt`, etc.) — confirm OK? no: `system-prompt.md`
2. **Placement:** alongside `template-spec.md` in the dev-loop dir (not under a `prompts/` subdir) — confirm OK? yes
3. **Substitution scope:** only `${SPEC_FILE}` is substituted today; future placeholders would need explicit additions. OK, or should I use `envsubst` (with the macOS portability caveat) for general `${VAR}` substitution? only spec_file
