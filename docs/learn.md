# Why Agents pairs a block with a listener

You finish a Codex task, close Codex and leave the shell running. Tomorrow
you want to pick up the conversation. The shell is still there, but how
would a newly opened pane know which conversation you meant?

The [installed plugin](install.md) listens for conversations even when the
block is closed. See [Using Agents](input.md) to tag, find and resume them.
The [prototype trials](development/parked.md#observation-without-a-block)
compare the plugin with a standalone listener.

## The Agents block

Open the block to see which agents need you. Rex reports each program’s
status in its terminal block. Select a row and press **Enter** to jump
there. You can [navigate live agents](input.md) without a listener.

## Conversation identity

One terminal block can run several conversations in succession. To tell
them apart, Agents needs the coding agent’s conversation ID. A program
can report how to resume a conversation while it runs. Rex may remove
that report when the program exits, even if the shell stays open.

<a id="the-standalone-listener"></a>

## The listener

Suppose you start and exit Claude Code while the Agents block is closed.
By the time you open the block, Rex may have removed the only report
containing the ID. The listener watches Rex events independently of the
block so it can remember that ID in time.

The [design](development/parked.md#where-the-listener-can-run) puts the
listener inside the existing Agents plugin. You won’t need to manage a
separate service. Install the plugin on each monitored Rex server where
you want persistent tags and Parked conversations. Servers without the
plugin still support live discovery and Jump.

A listener that starts late can discover
current reports, but it can miss a conversation that started and ended
while it was offline.

## Tags

A tag helps you find a conversation by a name you choose, such as
`future work`. It follows the conversation across terminal blocks.
See the [tagging design](development/tags.md).

## Parked conversations

When you quit the agent, the conversation can appear under Parked even
if you leave the shell open and never add a tag. An idle agent is still
live. Press **Enter** on a Parked row to try to resume it. See the
[parking and resumption design](development/parked.md#press-enter).
