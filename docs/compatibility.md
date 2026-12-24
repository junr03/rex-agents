# Agent compatibility

**An agent appears only when Rex receives a recognizable
[Program Status](https://www.superlogical.com/rex/docs/build/program-status)
record (OSC 7501) from its terminal.** The block uses the
application identity that Rex reports. A running process, terminal title,
notification or saved conversation alone cannot put a pane on the list.

The table covers upstream reporting support as of December 23, 2026.
Only Codex was also verified against a running Rex server.

| Interactive CLI | Native reporting | What to expect |
| --- | --- | --- |
| Codex | Yes, from [0.163.0](https://github.com/openai/codex/pull/52725) | The first version reported Idle, Working and Awaiting input. Use [0.164.0 or later](https://zellij.dev/documentation/inbox-integrations.html) for Done, Error and reasons for blocking. [Codex 0.179.0](https://github.com/openai/codex/blob/rust-v0.179.0/codex-rs/tui/src/terminal_program_status.rs) reports `codex` without a conversation title in the status record. |
| Claude Code | Yes, from [2.1.295](https://github.com/anthropics/claude-code/releases/tag/v2.1.295) | Run the interactive CLI directly in Rex. No status hook is needed. If reports are missing, check whether [terminal title updates are disabled](https://zellij.dev/documentation/inbox-integrations.html). |
| Pi | Yes, from [1.1.0](https://pi.dev/changelog/releases/1.1.0) | Pi checks terminal support first. [Pi's terminal setup guide](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/terminal-setup.md) describes `PI_PROGRAM_STATUS=1` to force reporting and `0` to disable it. Try a direct Rex pane if using tmux or screen. |
| OpenCode | [2.x TUI](https://github.com/anomalyco/opencode/pull/55172) with status support. [1.x lacks it](https://areweosc7501yet.com/). | Expect Working, Awaiting input and Idle. In builds with [Terminal result badges](https://github.com/anomalyco/opencode/pull/71422), enable that option in Experiments for unread Done and Error results. Focusing a session clears its unread result. |
| Gemini CLI | No released native reporter verified | The [implementation proposal](https://github.com/google-gemini/gemini-cli/pull/29918) closed without merging. Expect no row unless a separate integration sends a recognized status record. |

Other tools also speak OSC 7501. Examples include [Crush 0.98.0](https://github.com/charmbracelet/crush/releases/tag/v0.98.0)
and [GitHub Copilot CLI 1.0.106](https://github.com/github/copilot-cli/releases/tag/v1.0.106).
The [Zellij compatibility guide](https://zellij.dev/documentation/inbox-integrations.html)
lists Cursor CLI and Aider as notification-only for this purpose. See the
[protocol adoption tracker](https://areweosc7501yet.com/) for more tools.
An additional agent's reported application ID must be in the block's
[configured list](discovery.md) before it appears.
