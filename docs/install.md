# Install Agents

Use the Mac app and [Rex Server 1.1.0-preview.3](development/validation.md).
Rex supplies Lua. Remote access needs the Rex CLI on the server’s PATH or
[an absolute path](remote.md#troubleshooting).

## Copy the module

On the hosting server, [download or clone the repository](https://github.com/junr03/rex-agents).
From its root, run `dist=.` or, with Nix flakes,
`dist="$(nix build .#default --no-link --print-out-paths)/share/rex-agents"`.

Back up your config. For a custom path, change the first line.
If `agents/` already exists beside your Rex config, stop and [check for an earlier install](#upgrade-or-remove).

```sh
config="${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}"
dir=$(dirname "$config")
mkdir -p "$dir" &&
  mkdir "$dir/agents" &&
  cp "$dist"/agents/*.lua "$dir/agents/" &&
  chmod u+w "$dir"/agents/*.lua
```

## Register the block

Append these lines to `$config`, creating it if needed. Check for an
existing Enter binding first. Agents passes Enter through in other panes.

```lua
rex.plugin({ name = "com.junr03.agents", module = "agents" })
require("agents.bindings")
require("agents.return").setup({ shortcut = "cmd+shift+a" })
```

Choose an unused shortcut. The [action-only example](../examples/init.lua)
uses `setup()`, but some Mac palettes omit remote actions.
[Discovery](discovery.md) includes all directly registered hosts by default.

## Open a pane

1. Run `rex config check "$config"`. Fix diagnostics and verify the path ends in your new `agents/init.lua`.
2. Run `rex config reload`. Repeat `rex block types` until `com.junr03.agents` appears. A brief `plugin_restarting` is normal.
3. In the desired Rex session, open a split.

```sh
rex block new com.junr03.agents
```

Start a [reporting agent](compatibility.md) in another pane. Select its row,
press Enter, then use your [Return shortcut](return.md).

## Upgrade or remove

Close Agents panes and privately back up `agents/` and `$config`.

- **Upgrade** — Move the old module aside, copy the new one and restore
  `settings.lua` and `routes.lua`. Compare with the example, avoid duplicate
  bindings and repeat [Open a pane](#open-a-pane).
- **Remove** — Delete only the Agents registration, bindings and setup calls.
  Keep shared hosts. Check and reload, then move the module aside once
  `rex block types` no longer lists it.
