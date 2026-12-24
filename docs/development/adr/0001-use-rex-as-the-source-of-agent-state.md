# Use Rex as the source of agent state

Only agents that identify themselves through Rex Program Status appear in
the Agents block. This excludes silent agents, but keeps the UI and block
methods consistent without guessing from process names, terminal output or
conversation history. Rebuild the list from Rex after startup and reconnects
so the block needs no separate database or background service.
