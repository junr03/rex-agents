# One-row navigation experiment

The Agents block shows one configured label. Press Enter to jump to an
existing terminal block. This proof of concept isolates focus routing
before automatic discovery. Use disposable sessions and a test configuration.
The binding receives plain Enter across the hosting server and passes it
through for other blocks. Avoid combining it with another Enter binding.

## Try it on a Mac

1. Open two terminal panes on the destination Rex server. Run `cat` in the
   intended target and focus the other pane. Use `rex session ls --short=false`
   and `rex block ls -s SESSION --short=false` to get the full session and
   block IDs. Run these commands on the server owning the session, even
   when the terminal runs on a different execution host.
2. Copy the [agents directory](../agents/) beside the hosting Rex server's
   test configuration. Copy the [target example](../examples/target.lua)
   to `agents/target.lua` in that copy. Set the label and both IDs.
3. For another server, set `server` to a Rex host label or endpoint known
   to the hosting account. Ensure the hosting service can run `rex` on its
   PATH. Connect the same Mac app to both servers. Run `rex client ls --json`
   on each. In `clients`, map that Mac's full client ID on the source to
   its full client ID on the destination. Use a separate pair for each Mac.
   If the connections are ambiguous, reconnect one Mac at a time to identify
   them. Recheck IDs after reconnects. For a local session omit both fields.
4. Add the [example registration and binding](../examples/init.lua) to the
   test configuration. Run `rex config check` on the hosting server,
   check the module path and diagnostics, then run `rex config reload`.
   Repeat after changing the target. Confirm `com.junr03.agents` appears
   as available in `rex block types`.
5. Run `rex block new com.junr03.agents` in the desired session. Focus the
   Agents block, verify the label and press Enter once. Type a single
   character manually. It should appear only in the original target pane.
   Check that no extra tab, pane or session appeared during the jump.

To remove the experiment, close the Agents blocks, remove the two lines
added to the test configuration, reload it and remove only the copied module.

## How the jump works

Rex supplies a `rex.tui.frame` to the Lua block. The block draws directly
on that frame with `rex.text.truncate`. One fixed row needs neither the
editable `rex.tui.field` nor a separate `rex.tui.text_view`. The test
resizes the block from 16 cells to 8. The full label `Narrow 界target`
fits at 16. At 8 the double-width character would straddle the edge,
so the visible text ends at `Narrow` and the second line stays empty.

In server preview.3 the block's key callback receives the key without
the pressing client's ID. Calling `rex.client.queue` there fails because
there is no client in scope. Rex also rejects queueing from a key handler.
A [function key binding](https://www.superlogical.com/rex/docs/reference/lua)
receives the invoking client's ID. The binding checks the source block's
flavor before handling Enter.

The owning server resolves the destination's current tab and focuses the
exact pane. Within one session that also activates the tab. Across sessions
the binding asks the invoking client to perform `session.select` with the
session and tab IDs. Across servers the binding calls the Rex CLI with the
configured endpoint and explicit client mapping. It checks the destination
connection before changing focus. Rex shares session focus, so other
clients already viewing that session may see a change.

The Mac may require Remote Control for the client action. The experiment
never changes this setting. If the app refuses or times out, inspect the
destination before retrying. Focus may already have changed on the server.

## Verification record

On x86-64 Linux, Rex Server 1.1.0-preview.3 (API 65) passed the isolated
control tests below. Each case starts with the wrong pane focused and
a second client watching the destination. The test client acknowledges
selection requests and attaches to the requested session. Both clients
check the active tab and focused block. The test compares session, tab
and block IDs before and after Enter, then sends a synthetic `x` through
the client without specifying a pane. The target must receive exactly
that character, followed by a separate test of ordinary Enter.
Only a Mac run can verify app selection and physical keyboard input.

| Scenario | Automated evidence | Mac acceptance |
| --- | --- | --- |
| Another pane in this tab | Focused block changes and Enter passes through in a regular pane | Pending |
| Another tab | Target tab and block become active | Pending |
| Another Rex session | The invoking client receives the exact session and tab | Pending |
| Another Rex server | The mapped client receives the selection and the server focuses the target | Pending |
| Different execution host | The owning server focuses a block created through a second server on the same test machine | Pending on separate machines |
| Two clients | The bystander receives no selection request. Unmapped and disconnected destinations fail before changing focus. | Pending |

For each Mac run, record the app build, both server versions, Remote
Control setting, initial focus, destination of the next character and
what the second client saw. Start each case with the wrong pane focused.
Also narrow the Agents pane and check that the label stays on one line.
The Mac build and Remote Control requirement remain unverified.
