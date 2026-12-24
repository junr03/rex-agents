# Agent compatibility

Agents uses the [Program Status Protocol (OSC 7501)](https://www.superlogical.com/rex/docs/build/program-status)
to find coding agents. A pane appears when Rex receives a status record
with an application ID that Agents recognizes. A terminal title or a
running process alone won't create a row.

If a pane is missing, [check what Rex received](discovery.md#check-a-missing-agent)
and [configure discovery](discovery.md) to include the reported ID.
