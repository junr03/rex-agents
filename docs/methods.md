# Agents block methods

Inspect a running block and read its current list with the Rex CLI.

```sh
rex block inspect -s "$session" "$agents" --json
rex block call -s "$session" -b "$agents" list_agents
```

The control API accepts `block.method` with the Agents block's `session_id`
and `block_id`, the method name in `method`, and an `args` object. Use
`{}` for methods without arguments.

| Method | Arguments | Result |
| --- | --- | --- |
| `list_agents` | None | `rows` in the current filter and group order, and an `unreachable` map of unavailable server labels to true |
| `get_selection` | None | Selected `row` if present, and `can_jump` indicating whether Enter is enabled |
| `select` | Destination | `ok: true` and the selected `row`. Focus stays put. |
| `jump` | Destination | `ok: true` and the destination `row` after focus and app selection succeed |
| `refresh` | None | `scheduled: true`. Read the list again as each server responds. |

Copy the full string IDs from a single row into the destination. Include
`server` for a remote session and omit it for a local one. For example,
a remote destination might look like this.

```json
{"server":"studio","session_id":"session:…","block_id":"block:…"}
```

If the row includes `server_id`, you can include it to require the same
Rex server instance. Selection follows a healthy alias for the same
instance. A method request naming the previous alias returns `stale`.
Read the updated destination before retrying.

Rows include the execution host (`host`), session and tab labels, explicit
status `records`, aggregate `state`, `group`, `children` count and
`child_states` counts. A disconnected server's retained rows have
`unreachable: true` immediately. For the first two seconds they keep their
previous group. Check `unreachable` to determine availability. Labels and positions can repeat or change.

Call `select` first. Send `jump` with the same destination directly from
the connected app's control connection. Rex supplies the caller ID.
A CLI can select a row but cannot direct an app to jump, even with a
client ID argument. A refresh preserves selection by identity. If the
row disappears or another selection replaces it, list and select again.
Jumping never sends input to the terminal. A successful jump updates
[Return](return.md) for the invoking app. The binding uses `notice` to
fetch its own result and Return reads `last_jump` for the client. Neither
method accepts a caller-supplied navigation result.

Failures from `select` and `jump` return `ok: false`, a human-readable
`message` and a `reason`. Missing IDs give `invalid`. Unlisted or changed
destinations give `stale`. Check the requesting app and its pairing for
`identity`. Navigation can report `unreachable`, `detached`, `closed`,
`focus`, `permission` or `select`. Focus can change before the app rejects
selection. Rex may reject malformed requests at the API boundary.

## Pair remote apps

Enter and the `jump` method use [automatic matching](../README.md#jump-across-machines)
by default. A missing or ambiguous match fails before focus changes.
If your transport lacks a shared device identity, you can override
matching for an individual server. An explicit mapping takes precedence
and never falls back to automatic selection on failure.

In the installed copy of `agents/routes.lua`, return the inner `routes`
table from the [Return example](return.md#return-across-servers). Use the
registered server label and the two identities for the same app. Reload
Rex. The block method uses the registered endpoint that supplied the
current snapshot and requires unique connected matches on both servers. Enter and Return use the same
file by default. Their configuration overrides apply only to those actions.
