# Local resume validation

Run `bash tests/jump.sh resume` in the development shell. The disposable
app presses Enter on a Parked row. The test checks the native arguments,
working directory, missing-directory refusal, focus and Return, a second
Jump, failure with retained tags, and Retry after the original Rex session
disappears. A synthetic reporter also clears its records just before exit.

## Installed client trial

On Linux x86-64 with Rex 1.1.0-preview.4, Codex CLI 0.180.0 and Claude Code
2.1.347, we repeated the following with separate temporary homes, projects,
state directories and Unix sockets. The model endpoint was a loopback
fixture returning a fixed, distinctive reply. We used no personal accounts
or history.

1. Start a restore-enabled disposable server with the installed plugin and
   Bash on PATH. Install the Rex Claude Code hooks in the temporary home.
2. Start each client in an interactive project shell. Empty Codex reported
   Idle without a resume ID. Empty Claude Code reported a chosen, trusted ID.
3. Submit a prompt, wait for Done and record the verified ID. Quit normally
   and expand Parked in Agents. Press Enter from a disposable app.
4. Both clients reported the same ID and displayed the earlier prompt and
   reply. Quitting each a second time brought it back to Parked.
5. Repeat Claude Code without submitting a prompt. The native client
   reported no conversation found. Agents offered Retry.

These checks exposed two differences from the synthetic reporters. Claude
Code could display the exchange without reporting its ID when launched
directly. An interactive Bash parent fixed that here. Keeping Bash running
after a successful exit also let Rex confirm the agent had left. Resume
therefore uses Bash without profile or rc files. Both Bash and the agent
must be available on the server's PATH. A failed tab stays open for
inspection. Agents checks the ID for about twelve seconds before warning
on an unconfirmed launch. Check that tab before retrying.

This trial used a control client on Linux. It did not test the Mac UI,
ARM, or remote execution.
