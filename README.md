# Agents for Rex

Agents is a native [Rex](https://www.superlogical.com/rex/) block that shows
which coding agents need your input across local and remote sessions.
Split, resize or float it like any other Rex pane.
Select a row and press **Enter** to jump to its terminal pane.

![Agents groups three panes by status. A Codex pane awaiting input is selected above two working agents.](docs/assets/agents.svg)

## Get started

[Install Agents](docs/install.md) on your Rex server, then open a split
from a terminal in the Rex session where you want the list.

```sh
rex block new com.junr03.agents
```

Start an agent that reports [Program Status (OSC 7501)](docs/compatibility.md)
in another pane. By default, Agents watches the local server and all
directly registered servers.

Use **j/k** to move, **/** to filter, and **Enter** to jump.
Use your [Return shortcut](docs/return.md) to get back to the list.

## How it works

[Discovery, rendering and connection pooling](docs/development/architecture.md) · [Jump and Return sequence](docs/development/architecture.md#jump-to-a-remote-pane-and-return)

Agents draws the list with Rex’s Lua UI tools and uses native Rex commands
behind the scenes. It reads [agent status from Rex](docs/development/adr/0001-use-rex-as-the-source-of-agent-state.md)
and runs `rex do` to watch remote servers.

Today, a [cross-server jump](docs/development/adr/0002-prove-navigation-in-lua-first.md)
requires Agents to match your Rex app across servers, focus the pane and
select its tab. As Superlogical formalizes the custom block API, we expect
to simplify much of this code. A [single Rex command to jump to a remote pane](docs/development/superlogical-api-feedback.md#what-would-let-us-retire-the-workers)
could handle all three steps.

## Guides

- [Keyboard controls and filtering](docs/input.md) · [Jump across machines](docs/remote.md)
- [Choose agents and hosts](docs/discovery.md) · [Troubleshoot a missing agent](docs/discovery.md#check-a-missing-agent)
- [Customize the rows](docs/layout.md) · [Call block methods](docs/methods.md)

[Development](docs/development/) · [MIT license](LICENSE)
