# dev-loop

A Bash harness that runs a coding agent repeatedly until it reports completion or reaches an iteration limit. It supports Amp, Claude Code, and Codex, with a shared prompt and a Markdown spec that carries context between iterations.

## Quick start

Install and configure one supported agent CLI (`amp`, `claude`, or `codex`). The harness also needs Bash, Perl, and common Unix utilities including `pkill`. Git is used for repository and branch metadata when available.

From the root of the project you want the agent to work on:

```bash
# Clone the harness alongside your project.
git clone https://github.com/meselgroth/dev-loop.git ../dev-loop

# Start a task with Codex: up to 10 iterations, 5 seconds between runs,
# and a 1,200-second timeout for each agent invocation.
bash ../dev-loop/dev-loop.sh -a codex -new "Add CSV export with tests" 10 5 1200
```

Run the harness from your target project's directory: the agent inherits that working directory. The scripts and templates are loaded from the harness's own directory.

## How it works

1. Select the agent backend and initialize the session's spec, using the existing spec when resuming.
2. Load [system-prompt.md](system-prompt.md), replacing its `${SPEC_FILE}` placeholder with the session spec path.
3. Invoke the agent with that prompt. The prompt instructs it to read the spec, research and plan, implement a small change, verify it, and record progress for the next iteration.
4. Stream output to the terminal and save it in the session logs. Agent errors and timeouts are logged, and the loop continues within its iteration limit.
5. Stop successfully when the agent's output contains `<promise>COMPLETE</promise>`. Otherwise, wait and repeat with the same prompt.

The spec provides continuity between separate agent invocations. The prompt asks the agent to check acceptance criteria and verification results before reporting completion; the harness itself checks only for the completion marker. Reaching the iteration limit without that marker returns exit code `1`; detecting it returns `0`.

On exit, the harness also attempts to stop agent processes using the selected backend's `pkill -9 -f` pattern. That pattern can match other invocations of the same agent on your machine.

## Usage

```text
bash dev-loop.sh [-a <agent>] [-new ["starter prompt"]] [iterations] [sleep_seconds] [timeout_seconds]
```

| Argument | Default | Purpose |
| --- | --- | --- |
| `-a <agent>` | `amp` | Select `amp`, `claude`, or `codex`. |
| `-new` | Off | Back up the previous spec and reset session files. |
| `"starter prompt"` | Omitted | Seed a new spec with this task when supplied after `-new`. |
| `iterations` | `50` | Maximum number of agent invocations. |
| `sleep_seconds` | `10` | Pause between iterations. |
| `timeout_seconds` | `1500` | Timeout for each agent invocation. |

`-a` and `-new` can appear in either order, before positional arguments. A starter prompt must be nonempty, must not be entirely numeric, and must not begin with `-`.

Examples, run from your target project:

```bash
# Start a new task using Amp, the default backend.
bash ../dev-loop/dev-loop.sh -new "Fix the failing export test"

# Resume the current session using Claude Code for up to 10 iterations.
bash ../dev-loop/dev-loop.sh -a claude 10

# Start a new session using your edited working-spec.md.
bash ../dev-loop/dev-loop.sh -a codex -new
```

## Session files and resets

By default, session files live in `.amp-dev-loop/` under the current working directory, regardless of the selected agent:

| File | Contents |
| --- | --- |
| `spec.md` | Living task spec: goals, research, decisions, plan, and progress. |
| `loop.log` | Loop events and combined agent output. |
| `iteration-N.out` | Agent output for iteration N; overwritten when that iteration number is reused. |

Without `-new`, an existing session spec is reused. If it is missing, the harness copies [template-spec.md](template-spec.md). Use `-new` with a starter prompt to give a fresh session a task, or prepare the session spec before running.

With `-new`, the harness backs up the existing session spec to `spec-bkup/<branch>-spec.md` inside the harness directory. Repeated backups receive numeric suffixes; outside a Git branch, the name uses `nogit`. It then removes session files matching `MEMORY_DIR/*.*` and `status.txt` in the current directory. Only the previous spec is backed up, so save logs separately if you need them.

The replacement spec comes from [working-spec.md](working-spec.md) when no starter prompt is supplied, or from [template-spec.md](template-spec.md) with the starter prompt inserted. Edit `working-spec.md` to prepare a task in advance.

Set `MEMORY_DIR` to use a different session directory:

```bash
MEMORY_DIR=.dev-session bash ../dev-loop/dev-loop.sh -a codex 10
```

When run from a directory containing a `.git` directory, the harness adds `MEMORY_DIR` to `.git/info/exclude`. The harness repository also ignores its default session directory and spec backups through [.gitignore](.gitignore).

## Agent backends

| Agent | Backend | Invocation | Binary override |
| --- | --- | --- | --- |
| Amp | [amp.sh](amp.sh) | `amp -x "<prompt>"` | `AMP_BIN` |
| Claude Code | [claude-code.sh](claude-code.sh) | `claude -p "<prompt>"` | `CLAUDE_BIN` |
| Codex | [codex.sh](codex.sh) | `codex exec "<prompt>"` | `CODEX_BIN` |

For example, `CODEX_BIN=/path/to/codex bash ../dev-loop/dev-loop.sh -a codex 10` overrides the Codex executable. Configure authentication and permissions through your chosen CLI; the backends supply the invocation arguments shown above.

## Related Markdown files

- [system-prompt.md](system-prompt.md): shared instructions and the agent's iteration contract.
- [template-spec.md](template-spec.md): scaffold for task goals, acceptance criteria, research, planning, and progress.
- [working-spec.md](working-spec.md): editable seed used by `-new` without a starter prompt.
- [spec.md](spec.md): development notes and design decisions for the harness's pluggable backends, separate from a session's living spec.
- [todo.md](todo.md): development checklist and follow-up ideas.
