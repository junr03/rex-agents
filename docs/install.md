# Install Agents

Use Rex Server 1.1.0-preview.3 with the Mac app. See the
[verification record](development/validation.md) for tested versions and limits.
Remote operations need the Rex CLI on the server's PATH or an absolute
`rex_executable` path in `agents/settings.lua`. No separate
Lua runtime or build tools are needed.

Clone or download [the repository](https://github.com/junr03/rex-agents).
From its root, set `dist=.` in your shell. Alternatively, with Nix flakes, use
`dist="$(nix build .#default --no-link --print-out-paths)/share/rex-agents"`.
Run the following on the server that will host Agents. For a custom
server configuration, set `config` to the actual file path instead.

```sh
config="${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}"
dir=$(dirname "$config")
mkdir -p "$dir" &&
  mkdir "$dir/agents" &&
  cp "$dist"/agents/*.lua "$dir/agents/" &&
  chmod u+w "$dir"/agents/*.lua
```

If the directory already exists, stop and check whether it's an earlier
installation. Keep a backup of any existing configuration. Add these
lines adapted from [the example](../examples/init.lua) to your configuration,
creating the file if needed. Leave existing settings in place. Check
for another plain Enter binding first. Agents passes Enter through
outside its own panes.

```lua
rex.plugin({ name = "com.junr03.agents", module = "agents" })
require("agents.bindings")
require("agents.return").setup({ shortcut = "cmd+shift+a" })
```

Choose an unused shortcut. Calling `setup()` without options registers
only the actions. Some Mac clients omit remote actions from the command
palette, so we recommend the shortcut. Review [discovery settings](discovery.md)
before reloading. The default includes all directly registered hosts.

Run `rex config check "$config"` and resolve any diagnostics. Confirm
that the module path ends in your new `agents/init.lua`. Run
`rex config reload`, then `rex block types`. Wait until
`com.junr03.agents` is available. Reloading starts the plugin
asynchronously, so `plugin_restarting` can appear briefly.

From a terminal inside the desired Rex session, run this once.

```sh
rex block new com.junr03.agents
```

Rex creates a split. You can float the pane like any other block.
Start a [supported agent](compatibility.md) in another pane, select
its row in Agents and press Enter. Use your shortcut to return.

## Upgrade or remove

Close Agents panes first. Keep a private backup of the installed
`agents/` directory and the Rex configuration. For an upgrade, move the
old module aside, repeat the copy step from the new distribution, and
restore your `settings.lua` and `routes.lua` into the new directory.
Compare the registration with the new example and avoid duplicate
bindings. Check, reload, wait for availability and open a fresh pane.

To remove Agents, delete only its registration, bindings and setup
calls from your configuration. Check and reload. Confirm the block is
gone from `rex block types`, then move its module directory aside.
Keep shared host registrations and unrelated configuration intact.
