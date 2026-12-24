# How Agents uses Rex

An open Agents pane watches many sessions. Pressing Enter targets just
one pane in one session. These operations use separate connections so
that switching destinations leaves the status feed running.

![Local discovery and remote scanners feed shared snapshots. Each Agents pane filters the rows and redraws independently.](../assets/architecture.svg)

## What runs where

The [Agents block](../../agents/init.lua) registers with `rex.block_type`.
Rex calls its key and draw handlers and exposes its [block methods](../methods.md).
Each pane has its own filter and selection. All panes in the plugin share
the [live snapshots](../../agents/live.lua). Opening the first pane starts
discovery. Closing the last stops the subscriptions.

The [Enter binding](../../agents/bindings.lua) runs in the Rex configuration,
in a separate Lua environment. It knows which client pressed Enter. It
calls `block.method` to read the selection and passes Enter through in
other panes. The server that owns the selected session handles the jump,
even when the agent runs on a different machine.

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
| Remote Enter | The [navigation cache](../../agents/navigate.lua) holds one current entry per endpoint, falling back to the server label. A second jump to the same session reuses its running worker. Changing sessions replaces the entry. |
| Remote `jump` block method | Opens a dedicated connection for that call and closes it after the jump. |
| Local discovery or jump | Uses Rex calls directly. No CLI worker is needed. |

For example, jumping from session A to B and back to A on one endpoint
creates three navigation workers. Replacing an entry does not explicitly
kill the previous detached process. Each [jump worker](../../agents/connection.lua)
has a 300-second default lifetime. A subsequent request starts a new
process if the cached worker has exited.

If discovery exhausts a host’s endpoints, Agents retains the last rows
and blocks jumps immediately. It waits two seconds before showing the
outage. Retries start at half a second and double up to 30 seconds.

## Jump to a remote pane and return

This sequence follows one Mac app connected to both servers. The Agents
pane lives on the local server. The destination session belongs to the
remote server. The arrows show calls in order, with replies omitted.

![Enter reads the selection and matches the app on both servers before focusing the remote pane. Return uses two local rex do calls to find and focus Agents, then queues session.select.](../assets/jump.svg)

### Enter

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

The Enter binding remembers the source pane for the invoking client.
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
