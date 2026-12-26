# API feedback for Superlogical

Can a long-lived Lua block use Rex's existing connections to monitor
registered servers and ask the invoking app to focus a remote pane?
We want to show a live list of reporting agents without launching a
CLI process per host or maintaining our own map of app connections.

## A registered host can be unavailable to the callback

On Rex Server 1.1.0-preview.3 (API 65), we registered a second disposable
server as `other`. In the Lua block runtime, we compared three calls.

| Call | Observed result |
| --- | --- |
| `rex.call("hosts.list", {})` | Included `other` and its endpoint |
| `rex.servers()` | Empty list |
| `rex.server("other")` | Raised an error saying the request did not list the server |

The [Lua reference](https://www.superlogical.com/rex/docs/reference/lua#rexservers)
scopes server availability to the running action or script.
[Remote calls](https://www.superlogical.com/rex/docs/reference/lua#rexserverlabel)
already exist. How should a block request access to a registered host
at startup and keep receiving events after the initiating action ends?
If this is supported today, a minimal example would help.

## Why this matters

Agents reads local state through Rex calls. For remote discovery, a
[configuration action](../../agents/remote.lua) starts a persistent
[`rex do` worker](../../agents/scan.lua) per host. The worker attaches to
sessions, takes a snapshot and watches for changes. We manage process
lifetime, retries and stale results. Navigation also needs a
[connection](../../agents/connection.lua) and [client pairing](../../agents/pairing.lua).

On macOS, both hosts answered from an interactive shell while Agents
marked both unreachable. The GUI server's PATH lacked the CLI.
[`rex.exec.start`](https://www.superlogical.com/rex/docs/reference/lua#rexexecstartargv-opts)
launches the program directly, so shell startup files never ran.
We reproduced the failure with a restricted PATH. Supplying the
[absolute CLI path](https://github.com/junr03/rex-agents/pull/18)
restored discovery, including a successful empty snapshot from one host.
This is our V1 workaround.

## What would let us retire the workers

1. **Access a registered host from a block.** Let the block request
   an authorized handle by stable host identity, reuse Rex's connection
   where possible and distinguish denied access from an offline host.
2. **Subscribe across servers.** Provide a snapshot and a way to follow
   status and layout events without missing changes during startup.
   Signal when a reconnect requires a fresh snapshot. Let a block cancel
   its subscription without affecting other clients.
3. **Focus a pane from the invoking app.** Accept the session owner's
   server identity and the exact session and block IDs. Resolve the tab
   at jump time, even if the shell runs on a third machine. A reconnect
   should preserve the invoking device's identity. If the pane has closed
   or the client cannot be identified, fail without switching another app.

The existing [cross-server agent list request](https://discord.com/channels/1546797889009881158/1578710876905668728)
describes the user workflow. The [Mac trial](navigation.md#verification-record)
found warm jumps acceptable. Whether native connection reuse would reduce
cold jump latency remains an open question.

## Observe conversations while the block is closed

Draft for [Rex Discord](https://www.superlogical.com/rex/docs/community/discord).

A user can start and exit a coding agent while our custom block is closed.
On Rex 1.1.0-preview.4 a [standalone listener](parked.md#observation-without-a-block)
can observe that conversation. Can Rex support a server-scoped Lua
subscription so users don't have to supervise a separate CLI process?

- Start the subscription with the server, keep it independent of panes
  and clients, and replace it once on config reload. Can a listener read
  current records and follow changes without a gap or duplicate handlers?
- Can the event carry a stable conversation ID and agent type without
  exposing command arguments or environment variables? Today the record
  can disappear before a second call retrieves it.
- Can Rex distinguish a conversation switch, exit and native archive?
  Can we reconcile missed changes after a disconnect, including an
  archive that happened after the last terminal closed?
- Can a terminal accept a graceful quit request only if the expected
  agent and conversation still own the prompt? A stale request could
  otherwise type into a shell or a different conversation.
- How should a configuration action reach the execution host when a
  different server owns the Rex session?
