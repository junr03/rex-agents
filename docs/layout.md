# Customize thread layouts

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

## Components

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
