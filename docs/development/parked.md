# Tags and Parked conversations

Design in progress. The [current block](DESIGN.md) lists live panes only.

## Follow a conversation

Select an idle Codex conversation and press `t` to add `future work`.
The row stays in Idle and shows the tag. After the agent exits, the
conversation appears under Parked. Search with `/` for `future work` or
`tag:"future work"` to reveal it. Removing the tag leaves it in Parked.
Tagging never saves a conversation or changes its archive state.

Automatically remember each user conversation with a reliable identity
observed through Rex, including untagged conversations. This misses earlier history and conversations
that have never reported inside Rex. Exclude internal workers and subagents.
Collapse Parked by default, show its count
and list conversations by most recent activity first. Filtering reveals
matching rows even when the group was collapsed.

## Press Enter

Jump to an existing live terminal. For a parked conversation, use the
original execution host and working directory. Open a new tab in the
original Rex session if it still exists. Otherwise create a Rex session.

Resume the same conversation with `codex resume <id>` or
`claude --resume <id>`. Focus the new terminal in the invoking Rex client.
The conversation keeps its [tags](adr/0003-store-tags-on-the-execution-host.md).

## Tags across hosts

Combine tag suggestions from reachable, configured execution hosts in
memory. Match names case-insensitively and preserve spaces. Assigning a
suggested tag writes only to the selected conversation's execution host.
If a live pane lacks a verified conversation ID, keep Jump available and
explain why tagging is unavailable.

## Park and archive

Offer Park for idle agents only. Check identity and resumability before
asking the agent to quit through Rex. Preserve an existing interactive
shell. Sending input does not confirm exit. Neither a lost connection nor
a missing resume record alone establishes that a conversation is parked.

The coding agent owns archival. Exclude archived conversations and retain
their tags. Do not add a separate Forget action or hidden flag. Users archive
in the agent for now. A shortcut for native archival can follow later.
Without an archive signal, remembered entries can become stale.

## What the experiment establishes

Run `nix develop --command bash tests/jump.sh parked`. The
[test driver](../../tests/parked.py) uses disposable Rex servers and a
synthetic reporter. It never launches a real coding agent. On Rex Server
1.1.0-preview.4, Linux x86-64, we observed the following.

- With session restore disabled the fixture lacked `OSC7577_TOKEN`.
  With restore enabled the same terminal exposed Program Status (OSC 7501)
  and [Program Resume](https://www.superlogical.com/rex/docs/build/program-resume)
  (OSC 7577). Capture identity while the agent is running. Do not save raw
  resume commands or environment variables, which may contain secrets.
- The driver sent a quit request through Rex. The fixture explicitly cleared
  its record and exited. The same Bash shell started another conversation.
  Its record disappeared after exit even without an explicit clear.
- A [Lua configuration action](../../tests/parked.lua) stored both IDs,
  including one without tags, in host-local JSON via temporary file and
  rename. After config reload the driver read the tagged ID and launched
  the fixture with it in a new tab. This verifies identity transfer only.
- Eight concurrent writes to one server retained all tags. The driver merged
  suggestions from two test servers by lowercase name. The experiment uses
  ASCII tags, one writer per file and a private, preinitialized directory.
  It does not establish crash durability or coordination across server processes.

## Observation without a block

A [standalone Rex Lua script](../../tests/parked-watch.lua) registered
`rex.on("terminal.program_resume_changed", ...)` under `rex do --all`.
With no Agents block open, it received reports for a session created after
subscription, queried the terminal for both fixture IDs and distinguished
`clear` from `owner_exited`. The test driver handles persistence separately.

[Rex Lua events](https://www.superlogical.com/rex/docs/automate/lua-events)
are unavailable in `init.lua`. A configuration action can handle requests
to persist data, but can't listen there. A continuously running observer
would be a separate Rex CLI process per monitored server, with its own
startup and restart policy. No such process is installed by this experiment.

Start with block-lifetime observation unless continuous coverage is required.
Subscribe before reading existing records on open or reconnect. The
[event payload](https://www.superlogical.com/rex/docs/reference/events)
omits command arguments. Read the record promptly and handle its disappearance.
A conversation that reports and exits entirely between observations can be
missed. Never infer an archive or an exit from a gap.

## Manual trials with installed clients

On Linux x86-64 with Rex 1.1.0-preview.4, use disposable homes, session
restore enabled and a local model endpoint returning a fixed reply. Start
each interactive client in Bash. Compare status and resume records before
and after a completed turn, send `/exit` through Rex, then launch the
agent's resume command with the observed ID in a new tab. These trials
used real clients with synthetic replies and are separate from the CI test.

| Client | Empty conversation | After a turn | Exit and resume |
| --- | --- | --- | --- |
| Codex 0.180.0 | Idle status only | Trusted resume record, even without Rex-installed Codex hooks | `clear`, returned to Bash, same ID and prior exchange in new tab |
| Claude Code 2.1.347 with Rex hooks | Trusted record, but empty conversation failed to resume | Trusted resume record | `owner_exited`, returned to Bash, same ID in new tab |

Both clients reported `done` after the reply. This differs from `idle`.
The manual quit trial does not establish that arbitrary Done panes are safe
to target. A trusted command does not guarantee a saved conversation.
Handle resume failure without discarding tags or silently starting a new
conversation.

## Questions for Superlogical

Ask through [Rex Discord](https://www.superlogical.com/rex/docs/community/discord)
before adding independent integrations. Recheck these gaps on newer previews.

- Can Rex expose a stable conversation ID for Codex and Claude Code without
  returning command arguments? How should a block distinguish exit, clear,
  conversation switch, archive and temporary disconnect?
- Can a terminal request graceful exit conditional on the same program still
  owning the prompt? Sending text to a shell after the agent exits is unsafe.
- Can Rex list previously reported conversations and subsequent archive changes?
- How should a configuration action reach the execution host when a different
  server owns the Rex session?

Verify those remaining cases before enabling Park. Keep
ordinary live navigation available when identity or storage is unavailable.
