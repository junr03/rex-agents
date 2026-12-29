# Why Park cannot request exit yet

[Issue #44](https://github.com/junr03/rex-agents/issues/44) is blocked on
conditional graceful exit in Rex. On 1.1.0-preview.4, run `rex api list`
and inspect these methods with `rex api describe <method>`.

| Method | What Rex checks or accepts |
| --- | --- |
| `com.superlogical.terminal.input` | Writes `parts` together so other keys cannot interleave. |
| `com.superlogical.terminal.write` | Queues `data` for the terminal. |
| `block.event` | Targets an event by Rex session and block ID. |

A ready agent can exit between a record lookup and the write. The shell
or another agent can then read the quit command in that same block.
This race exists locally and across servers. Keep Park unavailable until
Rex can deliver a graceful quit only to a matching, resumable conversation
whose foreground owner generation and prompt readiness still match at
delivery. A mismatch must discard the request without typing anything.

Even a successful request would need separate exit confirmation. A clear
can signal a conversation switch, and an outage can hide a live owner.
Reconcile remaining locations before showing Parked. Never close the
terminal to force a transition.

Run `bash tests/jump.sh park` in the development shell. Synthetic Codex and
Claude Code reporters hold verified Idle and Done prompts. The test checks
the warning, unchanged terminal output with input echo enabled, and the
original shell after a manual Codex clear and exit or Claude owner exit.
It checks for one Parked row per conversation. This exercises refusal and
manual exit. A local and remote Park-to-resume trial still requires the
Rex capability above.
