# Development

[Explore the current architecture](architecture.md) to trace discovery and navigation.

From the checkout, use Nix with flakes enabled on Apple Silicon macOS,
x86-64 Linux or ARM64 Linux.

```sh
nix flake check -L
nix develop
```

The shell includes Rex Server 1.1.0-preview.4, Lua, Busted, StyLua,
Luacheck, ShellCheck, jq, nixfmt and Python with WebSockets. See
[validation](validation.md), [design](DESIGN.md) and the
[glossary](GLOSSARY.md).

Start with [the block and listener](../learn.md). Review the designs for
[tags](tags.md) and [Parked conversations](parked.md) separately.

Read the [architecture decisions](adr/) for the reasoning behind
[status discovery](adr/0001-use-rex-as-the-source-of-agent-state.md) and
[the navigation prototype](adr/0002-prove-navigation-in-lua-first.md).
See the [Mac trial](navigation.md) and [Rex API feedback](superlogical-api-feedback.md)
for details on cross-server navigation.

[Project instructions](../../AGENTS.md) cover domain terminology, issue
tracking and triage. Keep user guides in `docs/` and development notes here.

[Run the isolated demo](demo.md) to try Agents with synthetic conversations
or record a feature walkthrough without using your own sessions.
