# Configure discovery

By default, Agents monitors `local` and all directly registered Rex servers
for [recognized IDs](../agents/discovery.lua) in [OSC 7501 reports](compatibility.md).

Edit the installed `agents/settings.lua` (initially `return {}`) and run
`rex config reload`. This example limits both agents and servers.

```lua
return {
    agents = { include = { codex = "Codex", ["my-agent"] = "My Agent" } },
    hosts = { include = { "local", "studio" } },
}
```

- `include` replaces that category’s defaults. An empty table selects none.
  Custom IDs follow the same status and jump rules.
- `exclude` removes exact, case-sensitive matches afterward.
  For example, `agents = { exclude = { "pi" } }` keeps all other defaults.
- `hosts` filters session owners by registered label. Exclude every alias,
  e.g. `hosts = { exclude = { "studio", "backup" } }`. Rex may still probe them.
  An excluded machine can appear after `@` when it runs a pane owned elsewhere.

## Check a missing agent

While the agent works, open another pane on the session owner.
Substitute the IDs returned by the first two commands.

```sh
rex session ls --short=false
rex block ls -s SESSION --short=false
rex block call -s SESSION -b BLOCK program_status
```

| Field | What to check |
| --- | --- |
| `records` | Empty means no report. Check CLI version and settings, then launch directly in Rex. |
| `effective_app` | Match this ID against your configured agents. It comes from `app` or an ancestor. |
| `state` | Reporters may skip states. Done or Error can persist after exit until the pane closes. |
| `title` | Optional searchable task title. Default rows show Rex labels. A conversation name can be absent. |

Neither [agent skills](https://www.superlogical.com/rex/docs/automate/agent-skill)
nor [session restore](https://www.superlogical.com/rex/docs/features/session-restore)
guarantees status reports.
