# Using Agents

| Key | Action |
| --- | --- |
| ↓ / ↑ or `j` / `k` | Next / previous pane |
| `g` / `G` | First / last pane |
| `p` | Check why Park is unavailable |
| Enter | Jump to the selection |
| `/` | Filter by machine, agent, title, session, tab, label or directory |
| Escape | Close help, dismiss a warning or clear the filter |
| `r` | Refresh |
| `?` | Toggle help |

Press `/` to open Rex’s filter prompt. Shortcuts such as `j` and `r` type
text there. **Enter applies the query** and closes the prompt. Escape cancels
the edit and keeps the previous filter. Outside the prompt, Escape closes
help, dismisses a warning or clears the filter, in that order.

Use the movement keys to choose a match, then **press Enter to jump**.
If a filter or refresh hides the selection, choose a row to enable jumping again.

## Park

Press `p` to see why Agents cannot safely quit the selected agent. Park
never sends terminal input or closes a pane. Even Idle or Done can be
stale. Rex cannot guarantee that the same conversation still owns the
prompt and is ready to quit when input arrives.

If Agents verifies the local tab and pane, the warning offers **Enter**
to jump there. Check the prompt before quitting manually. Otherwise
dismiss the warning with Escape and use the normal navigation controls.
Moving to another row also dismisses the warning.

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
