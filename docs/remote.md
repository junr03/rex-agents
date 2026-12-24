# Jump across machines

1. Connect your Mac app to its local Rex server and to the registered
   server that owns the remote session. [Install Agents](install.md) on the Mac.
2. In Agents, press / and filter by the machine name. Select a row
   and press Enter. The destination is the session owner, even when
   the agent runs on a third machine.
3. Use [Return](return.md#return-across-servers) to go back.

For a Mac connected locally over a Unix socket and remotely over
Tailscale, keep the default `return {}` in `agents/routes.lua`. Agents checks the remote
connection's Tailscale account and node against connected apps, then
matches the app name, platform and label. It repeats this lookup after
reconnects. Two local Unix sockets can also identify the same app by
user and process ID. A label alone never selects a destination.

If a host is unreachable but `rex -S HOST server status` works in a
terminal, the GUI-launched server may have a different PATH. Set
`rex_executable` in the installed `agents/settings.lua`, for example
`return { rex_executable = "/opt/homebrew/bin/rex" }`. Use the actual
absolute path on that machine and reload the configuration. Discovery,
jumps and Return share this setting. Agents retains stale rows while
reconnecting. Press r to refresh.

If a jump fails, check that the same app is connected on both sides.
Disconnect duplicate connections and try again. For other transports
see [optional pairing](methods.md#pair-remote-apps). Place detached panes in
a tab first. If the app refuses selection, check its permissions.
**The Remote Control requirement is unverified.** Agents leaves that
setting unchanged.
