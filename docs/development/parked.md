<a id="tags-and-parked-conversations"></a>

# Park and resume a conversation

This design includes [automatic quit](park.md). The [current block](../input.md)
requires you to quit the agent manually.

## Follow a conversation

Start with [the block and listener](../learn.md). Automatically remember
each verified Codex or Claude Code conversation reported through Rex,
including conversations without [tags](tags.md). Exclude internal workers
and subagents. Collapse Parked by default, show its count and order rows
by most recent activity. Reveal matches when filtering.

## Press Enter

Jump to an existing live terminal. For a parked conversation, use the
original execution host and working directory. Open a new tab in the
original Rex session if it still exists. Otherwise create a Rex session.

Resume the same conversation with `codex resume <id>` or
`claude --resume <id>`. Focus the new terminal in the invoking Rex client.
The conversation keeps its [tags](adr/0003-store-tags-on-the-execution-host.md).

<a id="tags-across-hosts"></a>

See [tag suggestions across hosts](tags.md#suggest-tags-across-hosts).

### When resume fails

Check the original working directory on the execution host before launch.
If it is missing, show a warning banner naming the host and directory.
Stop there. Never substitute another directory.

If the agent cannot resume the conversation, show the failure and offer
Retry. In either case, keep the Parked row, conversation ID, original
location and tags intact. Never infer archival or start a replacement
conversation.

## Park and archive

Offer Park when an Idle or Done agent is still running and ready for input.
Recheck the conversation ID, prompt ownership and resume information before
requesting a graceful exit through Rex. Preserve the interactive shell.
Wait for evidence of exit. A successful send, a missing record or a lost
connection alone cannot confirm it.

### When Park is unavailable

Keep the selection and scroll position. Show a compact warning above the
shortcut bar. Use a warning color and a text label so the message works in
monochrome. Wrap at narrow widths and keep the reason visible until the
user presses Escape or changes the selection. Send nothing to the terminal.

```text
╭─ ! Cannot park ────────────────────────────────╮
│ Codex is waiting for your approval.            │
│ Enter  Jump to the terminal       Esc  Dismiss │
╰────────────────────────────────────────────────╯
```

For a working agent, say “Claude Code is still working. Try again when
it finishes.” If the identity changed, say “The conversation changed.
Refresh the list and try again.” Offer Jump only for a verified destination.

### Native archival

The coding agent owns archival. Exclude archived conversations and retain
their tags. Do not add a separate Forget action or hidden flag. Users archive
in the agent for now. A shortcut for native archival can follow later.
Without an archive signal, remembered entries can become stale.

## Implementation sequence

1. Register the listener in the plugin and index verified conversation IDs.
   Test [mixed installations](../learn.md#the-listener) with a live-only server.
2. Ship [tagging and search](tags.md) for identifiable live conversations.
3. Add the Parked list. Reconcile live IDs on reconnect to avoid duplicates.
4. Add [resume](#press-enter) and test both [failure paths](#when-resume-fails).
5. Enable [Park](#park-and-archive) once the agent can safely receive the
   quit request. Test restricted actions without sending terminal input.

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

### Where the listener can run

[Rex Lua events](https://www.superlogical.com/rex/docs/automate/lua-events)
are unavailable in the server configuration file. The custom block plugin
has its own Lua runtime. Rex loads it before the first pane opens. The
[existing event handlers](../../agents/live.lua) already register at module
load, although live discovery stops when the last pane closes.

**Decision.** Register the conversation listener once when the Agents
plugin loads on each monitored server. Rex manages the plugin process.
Closing the last pane stops remote scans and redraws while the listener
continues to observe local conversations. Continuous observation requires
the plugin on that server.

### Lifecycle tests

The [plugin listener](../../tests/plugin-listener.lua) subscribes at module
load in the disposable plugin copy. It reads the synthetic conversation ID
from the reporting terminal and calls a configuration action. The test
counts observations before the first Agents block, with it open, after its
closure and after an unchanged config reload. Each fixture produced one
observation. Run the [same test as the storage experiment](#what-the-experiment-establishes).

We also ran manual trials on disposable Linux servers with Rex 1.1.0-preview.4.
The comparison used a top-level
[`rex.exec.start`](https://www.superlogical.com/rex/docs/reference/lua#rexexecstartargv-opts)
call with `detach = true` to launch `rex do --all`. The detached script
counted session creation events. The plugin tracked OSC 7577 reports.

| Test | Detached CLI process | Listener inside the plugin |
| --- | --- | --- |
| Cold start and last pane closed | Observed events | Observed events |
| Unchanged config reload | Old and new workers both handled the same event | One observation per report |
| Listener failure | Stopping the child left a gap until we invoked the start action again | After a forced crash Rex started a new plugin PID that handled the next report |
| Server restart | Old worker disconnected, new worker started | New plugin observed reports before any Agents pane opened |

A handle in a configuration action prevented duplicate starts within a
single config generation. Reload discarded that handle. Even
`rex config check` ran the top-level launch code in the test. Avoid
starting detached listeners as a side effect of loading a config file.

These results cover one crash and events after recovery. They do not
establish replay during downtime, recovery from repeated crashes, or
routing between a session owner and a separate execution host.

### Recovery

Subscribe before reading existing records on startup or reconnect. The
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
See [how to handle resume failures](#when-resume-fails).

## Questions for Superlogical

See the [draft questions about plugin subscriptions](superlogical-api-feedback.md#observe-conversations-while-the-block-is-closed).
