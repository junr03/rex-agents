# Store conversation tags on the execution host

For [Parked conversations](../parked.md), extend [ADR 0001](0001-use-rex-as-the-source-of-agent-state.md)
to remember identities reported through Rex after their terminal blocks
disappear. Store user tags on the execution host by agent and conversation
ID so every client sees the same tags without syncing client databases.
Prefer Rex protocols and Lua actions, and limit coverage to observed
conversations while Rex lacks history and archive APIs.
