# Using Agents

| Key | Action |
| --- | --- |
| ↓ / ↑ or `j` / `k` | Next / previous pane |
| `g` / `G` | First / last pane |
| Enter | Jump to the selection |
| `/` | Filter by machine, agent, title, session, tab, label or directory |
| Escape | Clear the filter or close help |
| `r` | Refresh |
| `o` | Expand or collapse Parked outside a search |
| `?` | Toggle help |

Press `/` to open Rex’s filter prompt. Shortcuts such as `j` and `r` type
text there. **Enter applies the query** and closes the prompt. Escape cancels
the edit and keeps the previous filter. Outside the prompt, Escape closes
help or clears the filter.

Use the movement keys to choose a match, then **press Enter to jump**.
If a filter or refresh hides the selection, choose a row to enable jumping again.

## Parked

Press `o` to show local conversations in order of most recent activity.
Parked starts collapsed and shows a count. A filter reveals matches even
when collapsed. Clear the filter to return to the previous view.

The plugin remembers verified Codex and Claude Code conversations even
with no Agents block open. It waits for Rex to report the resume owner’s
exit or for both records to clear and the original shell to regain the
foreground. An idle prompt, Done status or temporary outage leaves the
conversation out of Parked. A resumed conversation leaves Parked too.

Rex may miss reports during downtime. An exit with no observable owner
change or return to the shell can also go unrecorded. Agents does not
import native history. Archive in the coding agent. Known archives keep
their metadata but stay out of Parked. Rex may supply no archive signal,
so stale entries can remain.

## Rebind a shortcut

Use the [block method names](methods.md) with Rex’s creator prefix
`com.junr03`. For example, to replace `k` with `n` in Agents, add these lines
to your Rex config and reload it.

```lua
rex.unbind("k", "com.junr03.select_previous")
rex.bind("n", "com.junr03.select_previous")
```

The footer and help list the defaults. Check `rex keymap` for overrides.

## Read a row

- **Top** — Session / tab / pane, with a child count on the right.
  Rename panes to distinguish them. Narrow panes trim the path from the left.
- **Below** — Agent @ execution host, directory and age of the latest
  status from the pane or its children. Narrow panes drop directory, then age.

A dim dot marks unselected rows. Blank lines separate groups when space
permits. [Customize either line](layout.md).

## Pointer support

Use the keyboard on Rex Server 1.1.0-preview.4. The
[pointer probe](development/validation.md#pointer-probe) found no click
or wheel events in Lua callbacks. Track [#10](https://github.com/junr03/rex-agents/issues/10).
