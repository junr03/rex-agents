# One-row navigation experiment

The Agents block shows one configured label. Press Enter to jump to an
existing terminal block. This proof of concept isolates focus routing
before automatic discovery. Use disposable sessions and a test configuration.
The [integrated block](architecture.md) uses native keys. Only this
experiment binds Enter across the hosting server and passes it through
for other blocks. Avoid combining it with another Enter binding.

## Try it on a Mac

### 1. Start a disposable server

Run `nix develop` from the repository root. Keep that shell open for the
whole trial. The server uses its own configuration, state and Unix socket.

```sh
TEST_CONFIG_DIR=$(mktemp -d /tmp/rex-agents.XXXXXX)
TEST_SERVER="unix://$TEST_CONFIG_DIR/rex.sock"
cp -R agents "$TEST_CONFIG_DIR/"
touch "$TEST_CONFIG_DIR/init.lua"
rex server run --listen "$TEST_SERVER" --state-dir "$TEST_CONFIG_DIR/state" \
  --config "$TEST_CONFIG_DIR/init.lua" --restore=false --log-level error &
echo "$TEST_SERVER"
```

### 2. Connect the Mac app

In Rex, press **⌘⇧P**, choose **Add Remote Host…** and paste the full
`unix:///tmp/…/rex.sock` endpoint printed above. Name the host
`agents-trial`. In the Mac trial, `rex hosts add` alone made the server
reachable from the CLI but left the app disconnected.

Check the connection from the original shell. Look for the Rex app in
the client list. A row for another Rex server alone doesn't confirm that
the app is connected.

```sh
rex -S "$TEST_SERVER" client ls
```

### 3. Create two terminals and an Agents pane

Capture the target ID while the session has just one terminal. The split
creates a second terminal so you can start with focus away from the target.

```sh
SESSION_ID=$(rex -S "$TEST_SERVER" new agents-trial)
TARGET_ID=$(rex -S "$TEST_SERVER" block ls -s "$SESSION_ID" --short=false -q)
rex -S "$TEST_SERVER" split -b "$TARGET_ID"
sed -e "s/session:REPLACE_ME/$SESSION_ID/" -e "s/block:REPLACE_ME/$TARGET_ID/" \
  examples/target.lua > "$TEST_CONFIG_DIR/agents/target.lua"
cp examples/prototype.lua "$TEST_CONFIG_DIR/agents/init.lua"
cp examples/prototype-init.lua "$TEST_CONFIG_DIR/init.lua"
rex config check "$TEST_CONFIG_DIR/init.lua"
```

Check that the module path points into the temporary directory and resolve
any errors before reloading.

```sh
rex -S "$TEST_SERVER" config reload
for attempt in 1 2 3 4 5; do
  sleep 1
  rex -S "$TEST_SERVER" block types | awk '$1 == "com.junr03.agents" && $3 == "available" {print; found=1} END {exit !found}' && break
done
```

Reload starts plugins in the background. If no row appears, check the
server diagnostics before continuing.

When the plugin shows as `available`, run this command **once**. If the
pane is missing, check the app connection and selected session before
retrying. Each successful call creates another pane.

```sh
rex -S "$TEST_SERVER" block new -s "$SESSION_ID" com.junr03.agents
```

### 4. Test keyboard focus

1. Press **⌘K** in Rex and choose the `agents-trial` session on the trial host.
2. Run `cat` in the leftmost terminal.
3. Click **Jump to demo** in the Agents pane and press **Enter** once.
4. Without clicking anywhere, type `x`. It should appear only in the
   leftmost terminal. Check that the jump created no pane, tab or session.

### Other destinations

Edit the copied `agents/target.lua` using the [target example](../../examples/target.lua).
Get full IDs with `rex -S HOST session ls --short=false` and
`rex -S HOST block ls -s SESSION --short=false` on the server owning
the session, even when the terminal runs elsewhere. Repeat the config
check and reload above after changing the target.

For another server, set `server` to a Rex host label or endpoint known
to the hosting account. Ensure the hosting service can run `rex` on its
PATH. Connect the same Mac app to both servers. Omit `server` and the
pairing for local jumps.

### Pair the Mac

Use `client_pairs` in your local [target file](../../examples/target.lua)
so a new connection works even before the first jump or after a reload.
Run this on each server, replacing `HOST` with its label or endpoint.

```sh
rex -S HOST client ls --json | jq '.clients[]
  | select(.info.kind == "app" and .connection_state == "connected")
  | {label: .info.label, platform: .info.platform}
    + (.principal | {kind, uid, user_id, node} | with_entries(select(.value != null)))'
```

Copy the source and destination fields into one pair per Mac. Use the
Unix account ID for a local socket or the Tailscale user ID and node name
for a Tailscale connection. Keep those details out of version control.
The binding requires exactly one connected match at each end. These
fields help route a jump. They do not authenticate a device.

### Reconnect the Mac

1. Disconnect the Mac from the destination and reconnect it. Leave the
   source server and its configuration running.
2. Confirm the destination has a connected app with the same label. The
   client ID may change. Leave `target.lua` untouched.
3. Return to Agents, press Enter and type `x`. Repeat after reconnecting
   the source, then both sides. Check which Mac received the jump.

If a label, account or node name changes, update the local pair and
reload. If two apps match, give them distinct labels before pairing.

Older configurations can still use `clients = { ["client:SOURCE_ID"] =
"client:DESTINATION_ID" }` instead of `client_pairs`. ID-based pairing
learns unique matches only after a successful jump. Reloading clears
that memory. If an ID changes before the first jump, refresh the IDs
or switch to `client_pairs`.

### Clean up

Press **Ctrl+C** in the target to exit `cat`. Remove the trial host from
the Mac app, then stop only the disposable server from the original shell.

```sh
rex -S "${TEST_SERVER:?Use the original trial shell}" server stop
echo "$TEST_CONFIG_DIR"
```

After the server stops, remove only the printed trial directory.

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
exact pane. Server focus alone can leave the Mac showing the previous
tab. For jumps across tabs or sessions, the binding asks the invoking
client to perform `session.select` with the session and tab IDs.
Rex shares session focus, so other clients already viewing that session
may see a change.

The first cross-server jump starts a `rex do` process attached to the
destination session. Subsequent jumps reuse its connection. Each jump
checks the current app connections and looks up the pane's current tab.
The process expires after five minutes by default, including when a
configuration reload leaves an old process idle. The next jump starts
another process as needed. Only the read-only client lookup can retry.
If a jump times out, check the destination before pressing Enter again.

Measure the first jump separately from repeat jumps. Record the time
from Enter until the target accepts input and whether the delay made you
want to retry. The automated test verifies reuse and expiry. It cannot
measure how quickly a Mac shows the destination.

The Mac may require Remote Control for the client action. The experiment
never changes this setting.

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
| Another pane in this tab | Focused block changes and Enter passes through in a regular pane | Enter moved focus and typing `x` sent it to the target |
| Another tab | The invoking client receives the target session and tab, and the server focuses the pane | Enter switched tabs and the target received `x`. |
| Another Rex session | The invoking client receives the exact session and tab | Jump passed |
| Another Rex server | The mapped client receives the selection and the server focuses the target | Warm jumps with a persistent connection were fast enough for V1. Cold latency remains open. |
| Different execution host | The owning server focuses a block created through a second server on the same test machine | Passed on separate machines. The remote shell received `x` in the Mac-owned tab. |
| Two clients | The bystander receives no selection request. Unmapped and disconnected destinations fail before changing focus. | Passed on two devices. Only the invoking client switched sessions. |

The physical trials also confirmed that a jump worked after reconnecting
without editing the pairing, and that an unavailable destination failed
without redirecting focus to another client.

For each Mac run, record the app build, both server versions, Remote
Control setting, initial focus, destination of the next character and
what the second client saw. Start each case with the wrong pane focused.
Also narrow the Agents pane and check that the label stays on one line.
The same-tab trial used Rex for Mac 1.0.2-preview.2. The Remote Control
requirement for cross-session jumps remains unverified.
