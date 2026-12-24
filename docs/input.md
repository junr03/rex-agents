# Using Agents

Use ↓ and ↑ or j and k to choose a pane. Use g and G for the first
and last pane. Enter jumps to the selection. Press r to refresh or ?
to open and close help.

Press / to filter as you type. Search includes the machine, agent,
title, session, tab, label and directory. Shortcut letters become
search text. Use the arrows to select a result and Escape to clear
the filter. If filtering or a refresh hides the selection, select a
row again before pressing Enter.

## Pointer support on Rex 1.1.0-preview.3

This build does not deliver mouse clicks or wheel events to the Lua
callbacks we tested. Use the keyboard for scrolling and jumping.
Agents never infers which client clicked from the connected clients.

Run `bash tests/jump.sh pointer` in the development shell to repeat
the check against disposable Rex sessions. The same client sends
two click pairs and a wheel event to a terminal with mouse reporting
enabled and a Lua block. The probe verifies the terminal's SGR mouse
sequences and prints which events reach the Lua handlers. On this build
the only callback received was the final control key, j.
