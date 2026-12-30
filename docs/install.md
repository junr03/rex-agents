# Install Agents

Agents targets preview releases of Rex Server. Use the Mac app and
**Rex Server 1.1.0-preview.4 or later** on the host running the block.
Check the running server with `rex server status` or `rex -S HOST server status`.
The CLI version alone doesn’t tell you which server is running.

Starting with Agents 0.2.1, a banner above the list warns when the hosting
server is too old for keyboard shortcuts. Upgrade and restart that server,
then reopen the block. Remote servers reporting agents can stay as they are.

![Agents warning on Rex Server 1.1.0-preview.2](assets/server-compatibility.png)

Rex supplies Lua. Remote access needs the Rex CLI on the server’s PATH or
[an absolute path](remote.md#troubleshooting).

## Copy the module

On the hosting server, [download or clone the repository](https://github.com/junr03/rex-agents).
From its root, run the installer.

```sh
sh install.sh
```

It copies the Lua module beside your Rex config and prints the next steps.
It leaves the config untouched, never reloads Rex and stops if `agents/`
already exists. See [Upgrade or remove](#upgrade-or-remove) for existing installs.

The installer uses `REX_CONFIG` or `$XDG_CONFIG_HOME/rex/init.lua`
(default `~/.config/rex/init.lua`). For a custom path, run
`sh install.sh /path/to/init.lua`.

<details>
<summary>Install from the Nix flake</summary>

```sh
dist="$(nix build .#default --no-link --print-out-paths)/share/rex-agents"
sh "$dist/install.sh"
```

</details>

## Register the block

Back up the config file printed by the installer. Append these lines,
creating the file if needed. Enter belongs to the Agents block. Only the
Return shortcut applies across panes.

```lua
rex.plugin({ name = "com.junr03.agents", module = "agents" })
require("agents.remote")
require("agents.return").setup({ shortcut = "cmd+shift+a" })
```

Choose an unused shortcut. The [action-only example](../examples/init.lua)
uses `setup()`, but some Mac palettes omit remote actions.
[Discovery](discovery.md) includes all directly registered hosts by default.

## Open a pane

1. Run `rex config check /path/to/init.lua` with the printed path. Fix diagnostics and verify the path ends in your new `agents/init.lua`.
2. Run `rex config reload`. Repeat `rex block types` until `com.junr03.agents` appears. A brief `plugin_restarting` is normal.
3. In the desired Rex session, open a split.

```sh
rex block new com.junr03.agents
```

Start a [reporting agent](compatibility.md) in another pane. Select its row,
press Enter, then use your [Return shortcut](return.md).

## Upgrade or remove

Close Agents panes and privately back up `agents/` and your Rex config.

- **Upgrade** — Move the old module aside, rerun the installer and restore
  `settings.lua` and `routes.lua`. Replace `require("agents.bindings")` with
  `require("agents.remote")`. If you used `agents.bindings.setup`, move its
  `routes` table into [agents/routes.lua](methods.md#pair-remote-apps).
  Repeat [Open a pane](#open-a-pane).
- **Remove** — Delete only the Agents registration, bindings and setup calls.
  Keep shared hosts. Check and reload, then move the module aside once
  `rex block types` no longer lists it.

## Identify conversations

Enable Rex session restore and install the plugin on each execution host
where you want to remember conversations. Select a row and press **?** to
check its identity. A missing, ambiguous or untrusted resume ID leaves Jump
and Return available. This includes Codex sessions that haven't reported a
resume command yet. Servers without the plugin still support live navigation.

The plugin listens for local status and resume changes with no Agents pane
open. It reads current records at startup. Remote scans and redraws run
only while panes are open. Rex may miss conversations that start and end
during downtime or disappear before the listener reads the record.

The local index at `~/.rex-agents/conversations.json` stores the application,
native conversation ID, last status time, directory and Rex location IDs.
Keep this directory private. Updates use `mkdir` and `rmdir` on the server
PATH for locking and replace the file by rename. A busy or stale lock
prevents writes. After a crash, check for active writers before removing
an empty `~/.rex-agents/lock` directory. Atomic replacement cannot guarantee
durability across power loss. See [the storage decision](development/adr/0003-store-tags-on-the-execution-host.md).

## Tag a live conversation on another host

Install the module and load both the plugin and `require("agents.remote")`
on every participating Rex server. Enable session restore on the execution
host. With restore disabled in Rex 1.1.0-preview.4, the disposable test shell
received no token for trusted resume reports.

Register both the session owner and execution host directly on the server
running your Agents pane. Allow both registrations in [discovery](discovery.md).
The owner also needs its own route to the execution host to run the terminal.
Agents checks the execution host’s Rex host ID on the connection used for
the edit. It never borrows an endpoint from the owner or saves a remote
edit locally. If the execution host is unavailable or lacks the plugin,
you can still jump through the owner.

Press **r** to pick up edits made through another server. If a connection
drops during an edit, refresh and check the tags before retrying. Entering
the same tag twice removes it.
