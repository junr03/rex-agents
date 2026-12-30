# How Agents uses Rex

An open Agents pane watches many sessions. Pressing Enter targets just
one pane in one session. These operations use separate connections so
that switching destinations leaves the status feed running.

![Local discovery and remote scanners feed shared snapshots. Each Agents pane filters the rows and redraws independently.](../assets/architecture.svg)

## What runs where

The [Agents block](../../agents/init.lua) registers with `rex.block_type`.
Rex dispatches keys to its [block methods](../methods.md) and calls its draw handler.
Each pane has its own filter and selection. All panes in the plugin share
the [live snapshots](../../agents/live.lua). Opening the first pane starts
discovery. Closing the last stops the subscriptions.

On preview.4 the [native actions](../../agents/input.lua) declare default
keys. Rex handles per-client overrides and edits the filter with `b:input`.
Enter in the prompt applies the query. Outside it, Enter invokes
[`jump_selected`](../../agents/methods.lua) with the calling client’s ID.
The block checks the app and selection, handles local jumps directly and
asks the configuration to handle remote jumps. The configuration no longer intercepts Enter.

The [tag editor](../../agents/tags.lua) uses `b:pick` when available and
reserves space above it for the selection. In short panes and on preview.4
it uses `b:input` for a single tag and a pane-local checklist for several.
Enter in that checklist saves the choices and leaves the agent selected.

Single edits toggle one name against the latest index. The checklist sends
both the original and requested tag lists to the execution host. Under the
index lock, the host checks that the original tags still match before
writing the entire result once. A stale checklist leaves the index alone.

## How the list stays current

1. **Read local state.** [Discovery](../../agents/discovery.lua) calls
   `session.list`, `session.view` and `session.list_blocks` directly through
   `rex.call`. It reads [Program Status](../compatibility.md) from terminal
   blocks. [Rex events](../../agents/events.lua) trigger fresh reads so a
   delayed event cannot overwrite newer state after an undo.
2. **Watch registered hosts.** Agents reads `hosts.list` and applies the
   [host filters](../discovery.md). The block calls the configuration’s
   [`agents_snapshot` action](../../agents/remote.lua) through `client.action`.
   The action uses `rex.exec.start` to launch a local `rex -S HOST do`
   process. Its [scanner](../../agents/scan.lua) subscribes with
   `session.attach_all` before taking the first snapshot. It batches events
   for 20 ms and writes complete snapshots as JSON lines.
3. **Publish changes.** The action keeps the latest rows and a revision
   per host. The block checks that local action every 50 ms until the first
   snapshot and every 250 ms thereafter. Only a changed revision returns
   rows. Each pane applies its own [view state](../../agents/state.lua)
   to the combined list and calls `b:redraw()`. Rex invokes the
   [draw handler](../../agents/render.lua), which uses `rex.text` to fit
   labels to the pane, `rex.tui.style` for status and selection, and
   `frame:print` to paint the visible rows.

## What the connection pool reuses

| Operation | Reuse and lifetime |
| --- | --- |
| Remote discovery | One active scan job per registered host label, shared across panes. Each process has a 300-second limit. The action tries the next endpoint on exit. |
| Remote Enter or `jump` | When the first agent appears, the configuration starts one navigation worker on the scanner’s active endpoint. All sessions and Agents panes share it. It stops when the host has no agents, the scan stops or the 300-second timeout expires. |
| Explicit remote Return | The configuration can reuse a detached navigation worker for the same endpoint and session for up to 300 seconds. |
| Local discovery or jump | Uses Rex calls directly. No CLI worker is needed. |

If discovery exhausts a host’s endpoints, Agents retains the last rows
and blocks jumps immediately. It waits two seconds before showing the
outage. Retries start at half a second and double up to 30 seconds.

## Jump to a remote pane and return

This sequence follows one Mac app connected to both servers. The Agents
pane lives on the local server. The destination session belongs to the
remote server. The arrows show calls in order, with replies omitted.

![Enter reads the selection and matches the app on both servers before focusing the remote pane. Return uses two local rex do calls to find and focus Agents, then queues session.select.](../assets/jump.svg)

### Enter

Rex ends commands started by a block method when the method returns.
The configuration owns the long-lived connection instead. Its
`agents_remote_jump` action verifies the calling Unix peer’s process ID
against the running Agents plugin in `server.status` before accepting the
forwarded app ID. It checks the destination against the current snapshot.
The worker reports the connected server’s instance ID so a different
server at the same endpoint cannot receive the jump.

The jump worker exchanges JSON lines over private pipes. It accepts a
small set of Rex calls scoped to the target session. On every remote
jump, Agents refreshes both app lists with `client.list` and
[matches the invoking client](../../agents/pairing.lua). Ambiguous matches
stop the jump. A failed client list read can be retried once. Agents
never automatically repeats a focus or selection request after losing
the reply.

Agents calls `session.describe_block` to find the current tab, then
`session.focus_block` to focus the pane. When the client needs to switch
tabs or servers, `client.perform` asks that app to run `session.select`.
Agents checks the destination again in case the pane moved or closed.

### Return

The block remembers the source pane for the invoking client.
In a remote session, direct Rex calls would reach the remote server.
The [Return action](../../agents/return.lua) instead calls
[`rex do` locally](../../agents/home.lua) twice.

1. Find open Agents panes with `session.list` and `session.list_blocks`.
   Prefer the remembered pane or the only available one. If several
   remain and none matches, Rex opens a picker.
2. Check that the chosen block is still an Agents pane in the expected
   tab with `session.describe_block`, then call `session.focus_block`.

Finally, `rex.client.queue("session.select", location)` switches the app
back to the local session and tab. See [Return](../return.md) for setup.

See [the API feedback](superlogical-api-feedback.md) for the Rex capabilities
that could simplify remote subscriptions and focus routing.

## Conversation metadata

The plugin listens for terminal reports even when every Agents block is
closed. A failed owner registration retries that block with fresh reports
and exponential backoff up to 30 seconds. An exit can park all the verified
IDs seen from one process. A plugin restart loses the in-memory set of
superseded IDs. Rex can only replay the current report.

Tag edits and owner registrations increment a revision on the execution
host. Open blocks and their scanners check that revision once a second so
quiet terminals can receive edits. They stop checking when discovery stops.

Before launching, the owner reserves the conversation in the execution
host's index under the same lock as tag changes. A verified observation
clears the reservation. On failure Agents requests release with the same
token. If the client or connection disappears, the reservation expires
after 30 seconds. Check the destination before retrying a timed-out launch.
