# Configure discovery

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

## Check a missing agent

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
  searchable even though the default first line only shows Rex names.

[Rex agent skills](https://www.superlogical.com/rex/docs/automate/agent-skill)
teach an agent to operate Rex. [Session restore](https://www.superlogical.com/rex/docs/features/session-restore)
lets Rex restart programs. Neither feature guarantees status reports.
