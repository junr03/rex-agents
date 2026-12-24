# V1 verification record

## Mac app

The [one-row prototype trial](navigation.md#verification-record) passed
these six physical checks. The same-tab trial used Rex for Mac
1.0.2-preview.2. The other app builds and physical server versions were
not recorded. The requirement for Remote Control remains unknown.

| Destination | Observed in the prototype |
| --- | --- |
| Another pane in the same tab | The target received the next character. |
| Another tab | The app switched tabs and the target received the next character. |
| Another session | The jump succeeded. |
| Another server | Warm jumps worked. Cold latency remains unmeasured. |
| Another execution host | The remote shell in the Mac-owned tab received the next character. |
| Two physical clients | Only the invoking client switched sessions. |

Reconnecting worked without editing the pairing. An unavailable
destination failed without redirecting another client.

### Integrated list

Rex for Mac 1.0.2-preview.2 connected to Rex Server 1.1.0-preview.3
as a remote host over a Unix socket. With simulated reports, jumps and
directly bound ⌘⇧A returns passed within a tab, across tabs and across
sessions. The palette did not show the remote Return action. Keyboard
navigation, filtering, resizing, live reordering and selection removal
also passed. The long filter kept the newest characters visible after
the rendering fix.

Still to verify on the integrated list are a real agent, cross-server
and remote execution jumps, remote Return with two clients, minimized
panes, reconnects and inline recovery instructions.

## Automated checks

On Apple Silicon macOS, `nix flake check --offline -L --no-update-lock-file` passed with Rex Server
1.1.0-preview.4 and disposable Unix sockets. The control clients
acknowledge app requests in software. This run did not test a physical
keyboard or run the Linux checks.

| Scope | Evidence |
| --- | --- |
| Distribution | Checked registration, loaded the packaged Lua files and example on a clean server, read a reporting row, jumped and returned in tiled and floating layouts, upgraded with custom settings and removed the plugin while retaining an unrelated host. |
| State and rendering | Tested explicit records, grouping, ordering, selection and filters, plus narrow and wide frames measured in Rex cells with Unicode text. |
| Native keys | Checked all default keys in the block API, rebound and unbound a shortcut, typed shortcuts in the prompt, applied and cancelled filters, and checked that Enter has no global binding. |
| Integrated list | Exercised multiple servers, a distinct execution host, client pairing, Return, block methods, close and undo, outage messages and reconnects with stale destinations. |
| One-row routing harness | Exercised all six routes, minimized layers, disconnected clients, refusal, detached panes and close races using the shared navigation code. |

For a source-only install check, run `nix develop -c bash tests/jump.sh install`.
The flake runs the same check against the Nix output.

## Jump latency

Run `nix develop -c bash tests/jump.sh latency` to compare local and
cross-server jumps over disposable Unix sockets. Each trial starts with
a different pane focused. The timer covers sending Enter through replying
to the app’s selection request. The test checks exact focus separately.
It alternates between two sessions on the second server and requires one
preconnected navigation worker across all ten remote jumps.

Timing is diagnostic. To assess perceived latency, repeat the [Mac trial](navigation.md)
with the integrated block on separate machines. The socket test excludes
network round trips, app rendering and the next keystroke.

## Pointer probe

Run `nix develop -c bash tests/jump.sh pointer` in disposable sessions.
The same client sends two click pairs and a wheel event to a mouse-enabled
terminal and a Lua block. The probe checks the terminal’s SGR sequences
and prints Lua events. Only the final `j` reached Lua on preview.3 and
preview.4. The preview.4 `rex.tui` viewer could scroll programmatically.

A double-click jump needs the invoking client’s identity and two clicks
on the same pane, even if rows wrap or reorder between clicks.
