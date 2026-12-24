# Using Agents

Use ↓ and ↑ or j and k to choose a pane. Use g and G for the first
and last pane. Enter jumps to the selection. Press r to refresh or ?
to open and close help.

Press / to filter as you type. Search includes the machine, agent,
title, session, tab, label and directory. Shortcut letters become
search text. Use the arrows to select a result and Escape to clear
the filter. If filtering or a refresh hides the selection, select a
row again before pressing Enter.

## Read a row

The first line shows the Rex session, tab and pane names with a child
count on the right when present. The dim second line shows the agent,
execution host, directory name and time since the latest status update
from the pane or its children. Agents uses only metadata from Rex.
Narrow views drop the directory first, then the age.

Rename a pane to
distinguish agents in the same tab. Narrow views shorten the path from
the left to keep the pane name visible. A dim dot marks each unselected
row. A blank line separates status groups when space permits.

[Customize the layout](layout.md) to change either line.

## Pointer support

Use the keyboard to scroll and jump on Rex 1.1.0-preview.3 and
1.1.0-preview.4. Neither build delivered clicks or wheel events to
the Lua callbacks we tested. On preview.4, the `rex.tui` text viewer
can scroll programmatically, but we found no way for it to receive
wheel events. See [#10](https://github.com/junr03/rex-agents/issues/10).

A safe double-click jump needs the clicked row and the identity of
the client that clicked it. Both clicks must resolve to the same
pane, even if a row wraps or the list changes between clicks.
Agents never guesses which connected client to move.

Run `bash tests/jump.sh pointer` in the development shell to check
the pinned version against disposable Rex sessions. The same client
sends two click pairs and a wheel event to a terminal with mouse
reporting enabled and a Lua block. The probe verifies the terminal's
SGR mouse sequences and prints which events reach the Lua handlers.
On both builds the only event the handlers received was the final
keypress, j.
