# Agents for Rex

**Agents** lists coding agents reporting status to Rex. Choose a row
with j or k and press Enter to focus the existing terminal pane.

```text
◆ Awaiting input  1
portal / api / review                 +2 children
Claude @ laptop · portal · 3m ago

● Working  2
· store / tests / checkout
  Codex @ local · store · now
· store / tests / search
  Codex @ atlas · store-search · 1h ago
```

The first line shows the Rex session, tab and pane names with a child
count on the right when present. The dim second line shows the agent,
execution host, directory name and time since the latest status update
from the pane or its children. Agents uses only metadata from Rex.
Narrow views drop the directory first, then the age.

Rename a pane to
distinguish agents in the same tab. Narrow views shorten the path from
the left to keep the pane name visible. A dim dot marks each unselected
row. A blank line separates status groups when space permits.

See [custom layouts](#customize-thread-layouts), [keyboard controls and filtering](docs/input.md), [Return](docs/return.md)
and [block methods](docs/methods.md). Use the keyboard on Rex Server
1.1.0-preview.3 and preview.4. Neither delivered wheel events or clicks
to the tested Lua callbacks, so wheel scrolling and double-click jumps
remain open in [#10](https://github.com/junr03/rex-agents/issues/10).

## Install

Use Rex Server 1.1.0-preview.3 with the Mac app. See the
[verification record](docs/validation.md) for tested versions and limits.
Remote operations need the Rex CLI on the server's PATH or an absolute
`rex_executable` path in `agents/settings.lua`. No separate
Lua runtime or build tools are needed.

Download and unpack the repository. From its root, set `dist=.` in your
shell. Alternatively, with Nix flakes, use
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
lines from [the example](examples/init.lua) to your configuration,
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
palette, so we recommend the shortcut. Review [discovery settings](#configure-discovery)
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
Start a [supported agent](#agent-compatibility) in another pane, select
its row in Agents and press Enter. Use your shortcut to return.

### Jump across machines

1. Connect your Mac app to its local Rex server and to the registered
   server that owns the remote session. Install Agents on the Mac.
2. In Agents, press / and filter by the machine name. Select a row
   and press Enter. The destination is the session owner, even when
   the agent runs on a third machine.
3. Use [Return](docs/return.md#return-across-servers) to go back.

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
see [optional pairing](docs/methods.md#pair-remote-apps). Place detached panes in
a tab first. If the app refuses selection, check its permissions.
**The Remote Control requirement is unverified.** Agents leaves that
setting unchanged.

### Upgrade or remove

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

## Development

From the checkout, use Nix with flakes enabled on Apple Silicon macOS,
x86-64 Linux or ARM64 Linux.

```sh
nix flake check -L
nix develop
```

The shell includes Rex Server 1.1.0-preview.3, Lua, Busted, StyLua,
Luacheck, ShellCheck, jq, nixfmt and Python with WebSockets. See
[validation](docs/validation.md), [design](DESIGN.md) and the
[glossary](GLOSSARY.md).

## Agent compatibility

**An agent appears only when Rex receives a recognizable
[Program Status](https://www.superlogical.com/rex/docs/build/program-status)
record (OSC 7501) from its terminal.** The block uses the
application identity that Rex reports. A running process, terminal title,
notification or saved conversation alone cannot put a pane on the list.

The table covers upstream reporting support as of December 23, 2026.
Only Codex was also verified against a running Rex server.

| Interactive CLI | Native reporting | What to expect |
| --- | --- | --- |
| Codex | Yes, from [0.163.0](https://github.com/openai/codex/pull/52725) | The first version reported Idle, Working and Awaiting input. Use [0.164.0 or later](https://zellij.dev/documentation/inbox-integrations.html) for Done, Error and reasons for blocking. [Codex 0.179.0](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/terminal_program_status.rs) reports `codex` without a conversation title in the status record. |
| Claude Code | Yes, from [2.1.295](https://github.com/anthropics/claude-code/releases/tag/v2.1.295) | Run the interactive CLI directly in Rex. No status hook is needed. If reports are missing, check whether [terminal title updates are disabled](https://zellij.dev/documentation/inbox-integrations.html). |
| Pi | Yes, from [1.1.0](https://pi.dev/changelog/releases/1.1.0) | Pi checks terminal support first. [Pi's terminal setup guide](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/terminal-setup.md) describes `PI_PROGRAM_STATUS=1` to force reporting and `0` to disable it. Try a direct Rex pane if using tmux or screen. |
| OpenCode | [2.x TUI](https://github.com/anomalyco/opencode/pull/55172) with status support. [1.x lacks it](https://areweosc7501yet.com/). | Expect Working, Awaiting input and Idle. In builds with [Terminal result badges](https://github.com/anomalyco/opencode/pull/71422), enable that option in Experiments for unread Done and Error results. Focusing a session clears its unread result. |
| Gemini CLI | No released native reporter verified | The [implementation proposal](https://github.com/google-gemini/gemini-cli/pull/29918) closed without merging. Expect no row unless a separate integration sends a recognized status record. |

Other tools also speak OSC 7501. Examples include [Crush 0.98.0](https://github.com/charmbracelet/crush/releases/tag/v0.98.0)
and [GitHub Copilot CLI 1.0.106](https://github.com/github/copilot-cli/releases/tag/v1.0.106).
The [Zellij compatibility guide](https://zellij.dev/documentation/inbox-integrations.html)
lists Cursor CLI and Aider as notification-only for this purpose. See the
[protocol adoption tracker](https://areweosc7501yet.com/) for more tools.
An additional agent's reported application ID must be in the block's
configured list before it appears.

### Customize thread layouts

Add `layout` to the table returned by your installed `agents/settings.lua`
and run `rex config reload`. Keep any existing agent and host settings.
Omit either line to keep its default. Remove `layout` to restore both.

For example, lead with the pane name, put the age on the right, and
show the agent and directory below it.

```lua
return {
    layout = {
        first = { "pane", "tab", separator = " / ", right = { "age" } },
        second = { "identity", "dir", right = { "children" } },
    },
}
```

For a compact list, hide the dots and second line. This example adds
brackets only when Rex supplies a pane name.

```lua
return {
    layout = {
        first = {
            { field = "pane", prefix = "[", suffix = "]" },
            "agent",
            { field = "host", separator = " @ " },
            right = { "age" },
        },
        second = false,
        dots = false,
    },
}
```

### Components

Use any of these names on either line. Each line takes a nonempty list
in display order. The optional `right` list uses the same components.

| Component | What it shows |
| --- | --- |
| `session`, `tab`, `pane` | Individual Rex labels |
| `path` | Session / tab / pane, shortened from the left |
| `agent`, `application` | Agent display name or raw application ID, respectively |
| `host`, `server` | Execution machine or owning Rex server, respectively |
| `identity` | Agent @ Machine |
| `dir`, `cwd` | Last directory name or full reported working directory |
| `task` | Optional task title reported by the agent |
| `status` | Display group, such as Working or Awaiting input |
| `children` | Positive child count, abbreviated in narrow panes |
| `age`, `updated_at` | Time since the latest status report or its original timestamp |

The default separator is ` · `. Set `separator` on a list or on a
particular field to change what precedes it. A field can also have a
`prefix` and `suffix`. Missing values disappear with their decorations.
Include a reliable field such as `path` or `agent` if a task title or
other optional value might be missing.

Custom lines clip at the right edge. Put important fields first. A
right-aligned list needs room for itself, a space and eight cells of
left content. The default first line is `{ "path", right = { "children" } }`.
The default second line gives the agent and machine priority, dropping
the directory before the age. Customization only affects display.
Filtering, navigation and data sources stay the same.

## Configure discovery

By default, Agents recognizes these exact application IDs. The links
point to the upstream reporters.

| Agent | Application ID |
| --- | --- |
| [Codex](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/terminal_program_status.rs) | `codex` |
| [OpenCode](https://github.com/anomalyco/opencode/blob/dev/packages/tui/src/context/program-status.ts) | `opencode` |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/src/modes/interactive/program-status-reporter.ts) | [`pi` by default](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/src/config.ts) |
| [Crush](https://github.com/charmbracelet/crush/blob/main/internal/ui/model/program_status.go) | `crush` |

For another reporter, including Claude Code, check its actual ID below
before adding it. Protocol support alone does not establish the ID.

The installed `agents/settings.lua` returns `{}` by default. Edit that
copy and run `rex config reload`. Preserve your settings when upgrading.
For example, to list only Codex and a custom reporter on two servers:

```lua
return {
    agents = { include = { codex = "Codex", ["my-agent"] = "My Agent" } },
    hosts = { include = { "local", "studio" } },
}
```

- Each `include` replaces that category's defaults. An empty include
  selects none. Each `exclude` removes exact, case-sensitive names
  after inclusion. For example, `agents = { exclude = { "pi" } }` keeps
  the other defaults. Custom agents use the same status and jump rules.
- By default, Agents monitors the local Rex server and every directly
  registered server. Use `local` for the block's server and Rex host
  labels for other session owners. Exclude every alias of a server to
  skip it. For example, `hosts = { exclude = { "studio", "backup" } }`
  skips both registrations. Rex itself can still probe registered hosts.
- The machine after `@` is the execution host. A pane running on an
  excluded machine can still appear when a monitored server owns its
  session and reports its status.

### Check a missing agent

Run these commands from a second pane on the Rex server that owns the
session. Replace `SESSION` and `BLOCK` with the IDs from the first two
commands. Check while the agent is working.

```sh
rex session ls --short=false
rex block ls -s SESSION --short=false
rex block call -s SESSION -b BLOCK program_status
```

- An empty `records` array means Rex currently has no status for that pane.
  Check the CLI version and settings. Try launching it directly inside Rex.
- Check `effective_app` against the recognized agents. Rex supplies this
  field from the record's own `app` or an ancestor's application identity.
- Check `state` to see what the agent actually reported. Some clients skip
  states. Rex may retain Done or Error after the process exits while its
  pane remains open. Closing the pane removes the row.
- A missing conversation name is normal. The optional task `title` is
  searchable even though the first line only shows Rex names.

[Rex agent skills](https://www.superlogical.com/rex/docs/automate/agent-skill)
teach an agent to operate Rex. [Session restore](https://www.superlogical.com/rex/docs/features/session-restore)
lets Rex restart programs. Neither feature guarantees status reports.

## License

[MIT](LICENSE)
