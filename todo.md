[x] Move the AMP_PROMPT to a separate file
[] In dev-loop.sh pull out anything amp specific into an amp.sh file. The idea is that amp can be replaced with another agent. Build a similar claude-code.sh. Add a param to dev-loop.sh -a that accepts the agent eg `-a amp` or `-a claude`. Default to amp.
[] add optional param `-private` to set this param on the agent, eg. on amp `--visibility private`