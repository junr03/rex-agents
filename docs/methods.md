# Agents block methods

Set `session` and `agents` to the Rex session and Agents block IDs.

```sh
rex block inspect -s "$session" "$agents" --json
rex block call -s "$session" -b "$agents" list_agents
```

For the control API, call `block.method` with the Agents block’s
`session_id`, `block_id`, `method` and `args` (use `{}` for no arguments).

| Method | Arguments | Result |
| --- | --- | --- |
| `list_agents` | None | `rows` in the current filter and group order, and an `unreachable` map of unavailable server labels to true |
| `get_selection` | None | Selected `row` if present, and `can_jump` indicating whether Enter is enabled |
| `select` | Destination | `ok: true` and the selected `row`. Focus stays put. |
| `jump` | Destination | `ok: true` and the destination `row` after focus and app selection succeed |
| `refresh` | None | `scheduled: true`. Read the list again as each server responds. |

## Select and jump

1. Call `list_agents`. Copy full string IDs from one row. Labels and positions
   can change. Omit `server` locally. Include `server_id` if present to require
   the same server instance.
2. Call `select` with that destination. A remote request uses this shape.

   ```json
   {"server":"studio","session_id":"session:…","block_id":"block:…"}
   ```

3. Call `jump` with the same destination from the connected app’s control
   connection. Rex supplies the caller ID. A CLI can select but cannot jump,
   even with a client ID argument.

A jump sends no terminal input. Success updates [Return](return.md).
Refresh preserves selection by identity, including across healthy aliases.
If the selection changes, disappears or switches aliases, list and select
again before jumping.

## Rows and errors

Rows report execution `host`, session and tab labels, status `records`,
aggregate `state`, `group`, `children` and `child_states` counts.
Use `unreachable` for availability. It becomes true immediately on retained
rows, two seconds before their group changes.

Failed `select` and `jump` calls return `ok: false`, `message` and `reason`.
Rex can reject malformed requests before dispatch.

| Reason | Check |
| --- | --- |
| `invalid` | Supply both IDs. |
| `stale` | List and select again. Old aliases also fail. |
| `identity` | Verify the requesting app and pairing. |
| `unreachable`, `detached`, `closed` | Verify server access and pane placement. |
| `focus`, `permission`, `select` | Check focus and permissions. Focus can change before selection fails. |

Internally, the binding reads its result with `notice`. Return reads
`last_jump` per client. Neither accepts a caller-supplied navigation result.

## Pair remote apps

Enter and `jump` use [automatic matching](remote.md#automatic-matching).
Missing or ambiguous matches stop before focus changes.

To override a server, return the inner `routes` table from the
[Return example](return.md#optional-explicit-routes) in the installed
`agents/routes.lua` and reload Rex. Use the registered label and unique
connected identities on both servers. Explicit pairs disable automatic
fallback.

The block method uses the endpoint that supplied the current snapshot.
Enter and Return share the file by default. Their action overrides apply
only to those actions.
