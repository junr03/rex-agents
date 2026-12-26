# Agents for Rex

> [!IMPORTANT]
> **Agents targets preview releases of Rex Server.** The server hosting
> the block must run **1.1.0-preview.4** or later for native block shortcuts
> and the filter prompt. [Check your server before installing](docs/install.md).

The Agents block is a native [Rex](https://www.superlogical.com/rex/) pane that shows
which coding agents need your input across local and remote sessions.
Split, resize or float it like any other Rex pane.
Select a row and press **Enter** to jump to its terminal pane.

![The Agents block in Rex jumps to a neighboring pane, another tab, a different session and a remote host, returning after each jump.](docs/assets/demo.gif)

*Rendered Rex window with sample terminals and Agents captures from two Rex servers. [Static block preview](docs/assets/agents.svg).*

## Get started

[Install Agents](docs/install.md) on your Rex server, then open a split
from a terminal in the Rex session where you want the list.

```sh
rex block new com.junr03.agents
```

Start an agent that reports [Program Status (OSC 7501)](docs/compatibility.md)
in another pane. By default, Agents watches the local server and all
directly registered servers.

Use **j/k** to move and **Enter** to jump. To filter, press **/**, type a
query and press **Enter** to apply it.
Use your [Return shortcut](docs/return.md) to get back to the list.

## Learn

[Why the prototype pairs the Agents block with a standalone listener](docs/learn.md)

## Privacy

Agents reads Rex status records, pane labels, working directories and
connection details. Task titles and paths can be sensitive. Remote rows
come back to the server hosting Agents and are available through
[block methods](docs/methods.md). Agents keeps snapshots in memory,
doesn’t scrape terminal output and sends no telemetry.

To limit discovery to the local server, add `hosts = { include = { "local" } }`
to the table returned by [`agents/settings.lua`](docs/discovery.md) before reloading.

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

- [Keyboard controls and filtering](docs/input.md)
- [Jump across machines](docs/remote.md)
- [Choose agents and hosts](docs/discovery.md)
- [Troubleshoot a missing agent](docs/discovery.md#check-a-missing-agent)
- [Customize the rows](docs/layout.md)
- [Call block methods](docs/methods.md)

[Development](docs/development/) · [MIT license](LICENSE)
