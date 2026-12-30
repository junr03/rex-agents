# Tag a conversation

Tagging works independently of the Park action. See [how Agents identifies a
conversation](../learn.md#conversation-identity).

## Add and find a tag

1. Select a live or [Parked conversation](../learn.md#parked-conversations).
2. Press **t** and add `future work`. The row shows the new tag
   alongside existing tags and stays in its current group.
3. Press **/** and search for `future work` or use `tag:"future work"`
   to match the whole tag. Matches appear even in collapsed groups.
4. Remove the last tag. The conversation stays in the list and its
   archive state stays unchanged.

If a pane lacks a verified conversation ID, keep Jump available and explain
why tagging is unavailable. Never match by title or directory.

## Suggest tags across hosts

Collect names from reachable configured execution hosts through Rex.
Merge them in memory, preserving spaces and ignoring case. If one host
offers `Future Work` and another offers `future work`, suggest it once.
Selecting it writes only to the [conversation’s execution host](adr/0003-store-tags-on-the-execution-host.md).
An offline host can contribute suggestions again when it reconnects.

The [storage experiment](parked.md#what-the-experiment-establishes)
covers concurrent updates and combining names from two servers.
