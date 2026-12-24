# Agents for Rex

The block is called **Agents**. Its identifier is `com.junr03.agents`
and its project name is `rex-agents`.

## The essential interaction

Select a coding agent and press Enter once. The Rex app where you pressed
Enter shows the agent's existing session and tab, with keyboard focus in
the exact pane. The next keystroke goes there. No picker opens and no
second copy of the agent starts.

For example, a Mac displays the Agents block on Foo. A session on Bar
contains a tab with two agents, one running on Baz. Selecting the pane running
on Baz must take the Mac to that pane in Bar's tab.
The location of the command center has no bearing on the destination.

## Agreed scope

- Support the Mac app first and run the block on macOS first. Keep Linux
  hosting in scope so the same Mac can use a remotely hosted block.
- The Agents block works like any other custom block. Users can put it in a
  dedicated session, in a tab, beside another pane or in a floating layer.
  Expose a return action users can bind to a key anywhere in Rex.
  Return to the last Agents block used by the invoking client. If that
  choice is unavailable, focus the only instance, offer a picker for
  several instances or create a new one in the current session for none.
- V1 covers discovery, monitoring and navigation. Users send prompts,
  approve requests and cancel tasks in the agent's original terminal.
- Include the block's own Rex server and every directly accessible server
  registered with its Rex installation. Reuse Rex's host list and access.
- Require a program status record with a recognized application identity,
  including identities Rex supplies through inheritance. Exclude silent
  agents. See [agent compatibility](../compatibility.md).
- Show one selectable row per terminal block. Summarize child activities
  under their parent. A blocked child puts the row in Awaiting input.
- Show the machine executing the agent after `@`. The server
  that owns the session may be on a different machine.
- Follow the [Rex Program Status Protocol](https://www.superlogical.com/rex/docs/build/program-status).
  Group rows by Awaiting input (`blocked`), Error, Done, Working and Idle.
  Keep completed and failed results as long as Rex retains them, including
  after process exit. Apply `clear` as removal. Keep no separate history.

## What the user sees

Use only explicit structured metadata from Rex. Never parse terminal
output, interpret status messages or derive a conversation name from
a directory, process or task.

By default, show `session / tab / pane` using Rex labels on the first line.
Right-align the child count when positive and shorten it to `+N` in
narrow views. Align a dim `Agent @ Machine · directory · age` line
beneath the path. Use the foreground process directory from Rex or the
terminal's reported directory if unavailable. Use the newest status
timestamp including child reports. Refresh ages every 30 seconds.
Use only Rex metadata and omit fields that Rex cannot supply.
Omit empty components. Shorten long paths from the left so the pane
name stays visible. Reverse both selected lines across the full width.
Leave no blank lines between panes in a group. Prefix unselected paths with a dim
dot and a space when the view is at least six columns wide.
Leave a blank line between status groups when the whole list fits.
Use the terminal palette for status headings and pair each color with
a symbol and text.

Show the nonempty groups in order of Awaiting input, Error, Done, Working
and Idle. Within each group, put recent updates first using the timestamp
Rex reports. Use the root state unless a child is blocked. For example,
a working parent stays in Working when a child finishes or fails. Changing
this rule in settings is a possible future feature. If there is no
recognized root, use the first group in that same priority order among
recognized child records. Ignore records without a recognized identity.

**Never scroll horizontally.** Measure text in terminal cells. Keep the
agent and machine visible and shorten the path first. Short panes drop
the header and shortcuts before clipping the selection. Apply the same width limit
to filters, help, key hints and errors. Distinguish initial loading, no
reporting agents, unavailable servers and no filter matches.

Keep the selection on the same block as rows move. If that block vanishes,
require a new selection before Enter can jump. When a server disconnects,
block jumps immediately and reconnect automatically. Keep its last known
rows in place for two seconds. If it remains offline, show the Unreachable
heading even if the server has no rows. Retries do not extend the delay.
Clear the warning as soon as the server recovers.

| Input | Effect |
| --- | --- |
| Up, Down, k, j | Move the selection |
| Enter or double-click | Jump to the selected pane |
| / | Open the Rex filter prompt. Enter applies the query without jumping. |
| Escape | Cancel the prompt, close help or clear the applied filter |
| g, G | Select the first or last agent |
| r | Refresh |
| ? | Show shortcuts |
| Mouse wheel | Scroll the list |

## Block methods

Expose `list_agents`, `get_selection`, `select`, `jump` and `refresh`.
They cover the same monitoring and navigation operations as the UI.
Jumping never sends input to the target agent.

## Focus and block lifetime

Use Rex's own focus behavior. Ask only the invoking client to select the
session. Other clients viewing the same session may see its active tab
or focused pane change. Restore a minimized floating layer when jumping
to a block in it, then focus the exact target. Label detached agents
as Detached and explain why a jump is unavailable. Leave placement to
the user.

Follow [Rex events](https://www.superlogical.com/rex/docs/reference/events)
and the [server's close and undo rules](https://www.superlogical.com/rex/docs/reference/api).

- On status removal, recompute the row from the remaining recognized
  records. Remove the row when none remain. A program exit by itself
  can leave a result visible in an open pane.
- On `block_closed`, remove the block from that session. On
  `session_destroyed`, invalidate all its rows, even if Rex sends no
  individual close events.
- A pane held for Undo disappears from the layout before its final
  close event. Invalidate its old jump destination immediately. Refresh
  the layout and block list after Undo, including a restored session
  with the same ID. Discard older responses still in flight.

## Architecture

Build a [Lua block first](adr/0002-prove-navigation-in-lua-first.md).
Evaluate Rex's experimental `rex.tui` widgets and `rex.text` cell
measurement in the first prototype, including resizing a narrow pane.
Use native block actions for navigation. Rex supplies the invoking client
to the method. Keep Return in the configuration so it works from other panes.
Prefer working without Remote Control. If tests show it is required, document the setting and let
users enable it themselves.

[Rex owns agent state](adr/0001-use-rex-as-the-source-of-agent-state.md).
Keep a curated registry of verified coding-agent application IDs.
Users can include and exclude agents and hosts, and bind the return
action to a key of their choice. Default to the curated agents and all
directly accessible registered hosts plus the local server. Users can arrange Rex metadata
on either line in [layout settings](../layout.md).
Keep group order and child precedence independent of the layout.
Persist only appropriate UI preferences and navigation state through Rex.

Build each server's view from a snapshot and changes reported by Rex.
Cover the interval while loading the snapshot so updates cannot be lost.
Reconcile after reconnects, missed events and manual refresh. Prefer
events over repeated scans. A slow server must not delay the other rows.

## When a jump fails

Keep the selected row visible if the target still exists. Show a themed
inline message with a brief explanation and a concrete recovery step.
Escape dismisses it. Offer Enter to retry only for a recoverable failure
and only for the original target. Attempt supported reconnection where
possible. Never redirect a jump to a different client or launch another
agent as a fallback.

Normal closes are silent. If a close races with Enter, refresh the
destination, remove the stale row and explain that the pane closed
only when Rex confirms it. Never apply the keypress to its replacement.

## First feasibility test

Start with one destination row. In each case, press Enter once and verify
that the invoking Mac shows the exact existing pane and the next keystroke
lands there. Start with another pane focused so a tab-only jump cannot
pass. Use disposable test panes for typing.

1. Switch panes in one tab.
2. Switch tabs in one session.
3. Switch sessions on one server.
4. Switch to a session owned by a different server.
5. Target a pane whose execution host differs from the session owner.
6. Repeat with a second client connected. Verify which app receives the
   session selection and check what both clients see.

Rex documents [selecting a session and tab](https://www.superlogical.com/rex/docs/reference/mac-actions)
and [focusing a block](https://www.superlogical.com/rex/docs/reference/api)
separately. The [Lua API](https://www.superlogical.com/rex/docs/reference/lua)
identifies the client for a key binding. The [Mac trial](navigation.md#verification-record)
verified all six scenarios, including cross-server jumps after reconnection
and isolation between two physical clients.

## Options for faster jumps after V1

Warm cross-server jumps were fast enough for V1. In the Mac trial, jumping
to a locally owned pane running a remote shell felt faster. The Mac could
focus that pane locally while the remote machine handled terminal I/O.
Keep both options open for further exploration.

1. **Keep sessions on the Mac and run shells remotely.** Test what happens
   to long-running agents and access from other devices when the Mac
   sleeps, disconnects or restarts.
2. **Let the invoking app switch directly across servers.** Keep sessions
   on their current owners. Explore whether the app can reuse its open
   connections and cached layout to show the destination promptly. Verify
   the exact pane before routing input, including when a pane moves or closes.

Before building more routing code, check Superlogical's Rex API updates.
The documented [session.select](https://www.superlogical.com/rex/docs/reference/mac-actions#action-session-select)
accepts a session and optional tab. A [community request](https://discord.com/channels/1546797889009881158/1578710876905668728)
proposes cross-server agent discovery and client selection by server or
block. Superlogical has not confirmed delivery in that discussion.

See [API feedback for Superlogical](superlogical-api-feedback.md)
for the Lua block reproduction, the CLI workaround and the behavior
we need from native remote subscriptions and navigation.

## Distribution and development

Publish the project as `junr03/rex-agents` under the MIT license. Keep
personal configuration outside the public repository. Distribute the
self-contained `agents/` Lua module with an example registration and an
optional Nix package. Manual installation requires only Rex and the module.

Keep `examples/` and `tests/` at the project root. Store architecture
decisions in `docs/development/adr/`. Provide a
development shell through `flake.nix` with Rex, Lua tools, formatting,
linting and tests. End users can install the block without Nix.

## Validation

| Layer | Evidence |
| --- | --- |
| Unit | Exercise state grouping, filtering, ordering and stable selection with explicit status records. |
| Rendering | Resize from wide to narrow, including Unicode labels, empty states, errors and long text. Check that every line fits its width in terminal cells. |
| Integration | Run isolated Rex servers with disposable state and configuration. Exercise real events, close and undo, reconnects and block methods. |
| Mac acceptance | Run the six navigation cases above, then check Return, minimized panes and actionable errors. Record the client and server versions tested. |

## Delivery sequence

Keep each pull request small enough to review separately. Use the result
of the second pull request to confirm or revise the Lua architecture
before building the remaining features.

1. Project foundation, documentation and development environment
2. Single-row navigation proof of concept
3. Agent discovery and state grouping
4. Live events and reconnection
5. Native UI and responsive rendering
6. Keyboard and mouse navigation, filtering and the return action
7. Programmatic block methods
8. Packaging and installation guide
