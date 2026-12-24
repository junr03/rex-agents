# Agents for Rex

**Agents** is a custom Rex block in development for finding coding agents
across servers. The goal is to press Enter on a row and start typing in
the agent's existing pane, even when another server owns its session.

**Navigation prototype** — The [one-row experiment](docs/navigation.md)
targets a configured terminal block. The Linux tests exercise the real
Rex control API with disposable clients. On Mac, Enter moved focus to another
pane in the same tab and the next keystroke reached that pane.
Automatic agent discovery and the full list are planned.
See the [design](DESIGN.md) and [glossary](GLOSSARY.md).

## Development

From the checkout, use Nix with flakes enabled on Apple Silicon macOS,
x86-64 Linux or ARM64 Linux.

```sh
nix flake check -L
nix develop
```

The shell includes Rex Server 1.1.0-preview.3, Lua, Busted, StyLua,
Luacheck, ShellCheck, jq, nixfmt and Python with WebSockets. The checks
cover formatting, linting, registration and routing. To run them separately
inside the shell, use `bash tests/registration.sh` and `bash tests/jump.sh`.

The navigation test starts two disposable Rex servers on private Unix
sockets with temporary configuration and state. It exercises Enter and
checks exactly which client receives the selection request. Python is
only needed by the test client.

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

### Configure discovery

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
- The machine pill names the execution host. A pane running on an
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
- A missing conversation name is normal. The optional `title` can name a
  task. The block leaves out names it cannot verify.

[Rex agent skills](https://www.superlogical.com/rex/docs/automate/agent-skill)
teach an agent to operate Rex. [Session restore](https://www.superlogical.com/rex/docs/features/session-restore)
lets Rex restart programs. Neither feature guarantees status reports.

## License

[MIT](LICENSE)
