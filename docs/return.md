# Return to Agents

[The example configuration](../examples/init.lua) registers the **Return to
Agents** action. To give it a shortcut, replace its setup call with the
following and reload Rex. Choose a key that suits your setup.

```lua
require("agents.return").setup({ shortcut = "cmd+shift+a" })
```

The shortcut forwards the key directly to the handler with the invoking
client ID. It works even when the Mac palette omits the remote action.

Return remembers the Agents pane where this client last pressed Enter,
successfully called `jump` or landed after Return. Closing that pane leaves the other panes
available. Return focuses the only remaining pane or opens a picker when
there are several. Cancel to keep the current focus. If there are none,
Return creates a split in the current session. Move it wherever you like.

The Rex configuration and block each keep a block ID and timestamp per
client in memory. Return uses the more recent choice.
Reloading the configuration or reconnecting with a new client ID can reset
the preference. Other clients sharing the session can see the focus change.
Only the invoking client receives a session selection request.

## Return across servers

Install the module and register Return on both servers. On the server
where you press the shortcut, configure the route **back** to the server
hosting Agents. Use its registered Rex host label as the key. For example,
replace the example's setup call with this one for a host named `studio`.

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

Return skips servers excluded in `agents/settings.lua`. For each enabled
route it tries registered endpoints in order until it can read the list of
Agents panes for the paired app.

Use the actual identities from each server's client list. Both entries
must identify the same app uniquely. Keep the pairs in your own config.
The Mac must be connected to both servers and the server running Return
must have `rex` on its PATH. The read-only `agents_instances` action lists
placed Agents panes and the requested client's last choice. Return compares
timestamps across servers, so keep their clocks synchronized.

If a route fails, Return can still focus a reachable pane. When no pane is
reachable, check the connection and pairing before retrying. Return avoids
creating a duplicate while it cannot check a configured server.
