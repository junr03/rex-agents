# Return to Agents

Replace the [example setup call](../examples/init.lua) with an unused
shortcut and reload Rex.

```lua
require("agents.return").setup({ shortcut = "cmd+shift+a" })
```

Return goes to the last Agents pane this client used for Enter, a successful
`jump` or Return. If that pane closed, Return focuses the only remaining
pane or opens a picker. Cancel to keep focus. With no panes and all servers
checked, it creates a split in the current session.

<details>
<summary>Client identity and shortcut handling</summary>

The shortcut prefers the bundled server’s named action and also registers
a forwarded binding. Both use the invoking app’s client ID. The config
and block each store a pane ID and timestamp per client in memory. Newest
wins. Reloading or reconnecting under a new ID can reset the choice.
Only the invoking app switches sessions. Others may see shared focus change.

</details>

## Return across servers

The Mac’s bundled action uses the [local CLI](development/architecture.md#return)
to verify the client, focus the original pane and queue session selection.
A missing client or local pane stops Return. This path needs no reverse
route or remote install.

### Optional explicit routes

If the remote server handles the shortcut, install Agents and register
Return on both servers. On the server receiving the shortcut, route back
to the host running Agents. Connect the Mac to both and
[check the CLI path](remote.md#troubleshooting).

<details>
<summary>Configure a reverse route to the registered host studio</summary>

Use the setup call below. Replace `studio` with the registered host label
and use the same app’s unique identity from each server’s client list. Keep these values private.
Preserve your `shortcut` option if used.

```lua
require("agents.return").setup({
    routes = {
        studio = {
            client_pairs = {
                {
                    source = { kind = "peer", uid = 501, platform = "macos", label = "My Mac" },
                    destination = {
                        kind = "tailscale", user_id = "REPLACE_ME", node = "REPLACE_ME",
                        platform = "macos", label = "My Mac",
                    },
                },
            },
        },
    },
})
```

</details>

Return skips [excluded servers](discovery.md) and tries registered endpoints
in order. The read-only `agents_instances` action reports placed panes and
the paired client’s last choice. Synchronize server clocks for timestamp
comparisons.

If a route fails, Return can use reachable panes. With none reachable,
it avoids creating duplicates. Check connectivity and pairing before retrying.
