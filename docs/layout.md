# Customize thread layouts

Add `layout` to the installed `agents/settings.lua`, keeping other settings.
Run `rex config reload`. Omit a line to keep its default or remove `layout`
to reset both. Layout affects display only.

```lua
return {
    layout = {
        first = { "pane", "tab", separator = " / ", right = { "age" } },
        second = { "identity", "dir", right = { "children" } },
    },
}
```

<details>
<summary>Compact example with one line, optional brackets and no dots</summary>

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

</details>

## Components

Each line takes a nonempty list of fields in display order. Use `right`
for a second list aligned to the right edge.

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

- Set `separator` on a list or field (default ` · `). Missing fields omit
  their separator, `prefix` and `suffix`. Include a reliable field like `path`.
- Custom lines clip on the right. Put essentials first. The right list
  needs its own width plus one space and eight cells of left content.
- The default first line is `{ "path", right = { "children" } }`.
  See [default rows](input.md#read-a-row) for narrow panes.
