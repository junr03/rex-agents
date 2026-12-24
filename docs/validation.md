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

**Still to verify in the Mac app** — Repeat the six checks with the
installed list, using disposable reporting panes. Start each jump with
the wrong pane focused. Verify the next character and the other app's
session. Repeat after reconnecting, with a minimized target and with
the destination offline. Check the inline recovery instructions and
try Return from the destination using the configured shortcut. Record
app and server builds and the Remote Control setting for each run.

## Automated checks

On Apple Silicon macOS, `nix flake check -L` passed with Rex Server
1.1.0-preview.3 and disposable Unix sockets. The control clients
acknowledge app requests in software. This run did not test a physical
keyboard or run the Linux checks.

| Scope | Evidence |
| --- | --- |
| Distribution | Checked registration, loaded the packaged Lua files and example on a clean server, read a reporting row, jumped and returned in tiled and floating layouts, upgraded with custom settings and removed the plugin while retaining an unrelated host. |
| State and rendering | Tested explicit records, grouping, ordering, selection and filters, plus narrow and wide frames measured in Rex cells with Unicode text. |
| Integrated list | Exercised multiple servers, a distinct execution host, client pairing, Return, block methods, close and undo, outage messages and reconnects with stale destinations. |
| One-row routing harness | Exercised all six routes, minimized layers, disconnected clients, refusal, detached panes and close races using the shared navigation code. |

For a source-only install check, run `nix develop -c bash tests/jump.sh install`.
The flake runs the same check against the Nix output. Run
`nix develop -c bash tests/jump.sh pointer` separately for the
[pointer probe](input.md#pointer-support). Wheel and click delivery
remain unresolved on preview.3 and preview.4.
