# Using Agents

| Key | Action |
| --- | --- |
| ↓ / ↑ or `j` / `k` | Next / previous pane |
| `g` / `G` | First / last pane |
| Enter | Jump to the selection |
| `/` | Filter by machine, agent, title, session, tab, label or directory |
| Escape | Clear the filter or close help |
| `r` | Refresh |
| `?` | Toggle help |

While filtering, letters become search text. Use the arrows to move.
If a filter or refresh hides the selection, choose a row before pressing Enter.

## Read a row

- **Top** — Session / tab / pane, with a child count on the right.
  Rename panes to distinguish them. Narrow panes trim the path from the left.
- **Below** — Agent @ execution host, directory and age of the latest
  status from the pane or its children. Narrow panes drop directory, then age.

A dim dot marks unselected rows. Blank lines separate groups when space
permits. [Customize either line](layout.md).

## Pointer support

Use the keyboard on Rex 1.1.0-preview.3 and preview.4. The
[pointer probe](development/validation.md#pointer-probe) found no click
or wheel events in Lua callbacks. Track [#10](https://github.com/junr03/rex-agents/issues/10).
