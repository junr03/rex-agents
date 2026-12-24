# Agents for Rex

See which coding agents need your input across local and remote [Rex](https://www.superlogical.com/rex/) sessions.
Select a row and press **Enter** to jump to its terminal pane.

![Agents groups three panes by status. A Codex pane awaiting input is selected above two working agents.](docs/assets/agents.svg)

## Get started

[Install Agents](docs/install.md) on your Rex server, then open a split
from a terminal in the Rex session where you want the list.

```sh
rex block new com.junr03.agents
```

Start a [supported agent](docs/compatibility.md) in another pane.
Agents lists panes that report Program Status to Rex. By default it
watches the local server and all directly registered servers.

Use **j/k** to move, **/** to filter, and **Enter** to jump.
Use your [Return shortcut](docs/return.md) to get back to the list.

## Guides

- [Keyboard controls and filtering](docs/input.md) · [Jump across machines](docs/remote.md)
- [Choose agents and hosts](docs/discovery.md) · [Troubleshoot a missing agent](docs/discovery.md#check-a-missing-agent)
- [Customize the rows](docs/layout.md) · [Call block methods](docs/methods.md)

[Development](docs/development/) · [MIT license](LICENSE)
