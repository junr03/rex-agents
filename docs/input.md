# Using Agents

| Key | Action |
| --- | --- |
| ↓ / ↑ or `j` / `k` | Next / previous pane |
| `g` / `G` | First / last pane |
| `p` | Check why Park is unavailable |
| Enter | Jump to a live pane or resume a Parked conversation |
| `t` | Add, create or remove one conversation tag |
| `T` | Manage several existing tags together |
| `/` | Filter by machine, agent, title, session, tab, label, directory or tag |
| Escape | Close help, dismiss a warning or clear the filter |
| `r` | Refresh |
| `o` | Expand or collapse Parked outside a search |
| `?` | Toggle help |

Press `?` to open the shortcut drawer below the list. Inside help, use
`/` to search keys and descriptions, then press Enter. Escape clears the
shortcut search first. Press `?` to close the drawer at any time outside
the prompt. In small panes, scroll with `j` and `k` or the arrow keys.
Use `g` and `G` to jump to the top and bottom. Your agent selection and
list filter stay in place.

From the list, press `/` to open Rex’s filter prompt. Shortcuts such as `j` and `r` type
text there. **Enter applies the query** and closes the prompt. Escape cancels
the edit and keeps the previous filter. Outside the prompt, Escape closes
help, dismisses a warning or clears the filter, in that order.

Search for `future work` to match that phrase anywhere in a field or tag,
including `future workload`. Use `tag:"future work"` to match only the whole
tag. Both searches ignore case.

Use the movement keys to choose a match, then **press Enter to jump**.
If a filter or refresh hides the selection, choose a row to enable jumping again.

## Parked

Press `o` to show remembered conversations in order of most recent activity.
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
their metadata but stay out of Parked. Rex 1.1.0-preview.4 exposes no
archive signal in Program Status or Program Resume. Native archive and
unarchive changes are invisible on that version, so stale entries can remain.

Press **Enter** on a Parked row to resume by native ID. Agents checks
for a live copy first and jumps there if it finds one. Otherwise it opens
a tab in the original Rex session. If the owner confirms the session is
gone, Agents creates a session on that same server. Only the invoking app
receives the request to select the new tab. Return brings you back to Agents.

For a [remote conversation](install.md#tag-a-live-conversation-on-another-host),
connect the app to the session owner and keep both the owner and execution
host reachable. The owner needs its own registration for the execution host.
If the plugin missed the original tab location or cannot verify the route,
resume stops. A detached backing block cannot replace the original tab.

The execution host needs Bash and the agent executable on its PATH. A missing
directory stops launch. Restore the directory and press Enter to retry.
If the agent exits or fails to confirm its ID, inspect the new tab before
retrying. The Parked row and tags remain available. After a successful
resume, quitting the agent normally leaves an interactive Bash prompt.

## Tag a conversation

Select an identified Codex or Claude Code conversation. Both shortcuts
keep the selected agent visible. Escape cancels without saving.

- **Press t for one change.** Type to search tags from reachable hosts.
  Each match shows Add or Remove. Press Enter to apply the highlighted
  choice. To create a tag, type its name and choose **Use**.
- **Press T to manage existing tags.** The conversation’s tags start
  checked. Type to filter, move with the arrow keys and press Tab to toggle
  each choice. Enter saves all changes together. If another client changed
  the tags, reopen the checklist to review the latest set.

On Rex preview.4 or when the picker would cover the selected agent,
**t** opens a one-line prompt. Enter a name to add or remove it. When
space permits, type `#2` to choose the second suggestion or `##2` for a
literal `#2`. The prompt also handles the first tag on a new installation.
**T** opens a compact checklist. Move with the arrow keys or j/k and
press / to filter. Tab, Enter and Escape work as above.

Agents trims leading and trailing spaces and ignores ASCII letter case.

Tags appear in brackets before the pane path. They stay with the conversation
when the pane closes or the shell starts another agent. Removing the last
tag keeps the conversation in the index and leaves its archive state alone.
If Rex cannot verify the conversation or the execution host, you can
still jump to the live pane.

Agents stores tags in plain text in `~/.rex-agents/conversations.json` on
the execution host. The index includes agent and conversation IDs, Rex
location IDs, working directory and activity time. It omits resume commands,
environment variables and transcripts. Keep secrets out of tag names.
Other clients using that user’s Rex server can see the tags.

Writes take a directory lock and replace the index by rename. If saving
fails, check permissions and available space before retrying. An interrupted
writer can leave `~/.rex-agents/lock` behind. Only remove the empty lock
directory after stopping all writers for that user. Power-loss durability
has not been verified.

## Park

Press `p` to see why Agents cannot safely quit the selected agent. Park
never sends terminal input or closes a pane. Even Idle or Done can be
stale. Rex cannot guarantee that the same conversation still owns the
prompt and is ready to quit when input arrives. See the
[Rex API limitation](development/park.md).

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
