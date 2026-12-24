# GitHub Issues

Track issues and specs in [junr03/rex-agents](https://github.com/junr03/rex-agents/issues).
Use the GitHub CLI from this checkout. Before publishing, run
`gh repo view --json nameWithOwner` and verify the target is
`junr03/rex-agents`. Check public issue bodies for private details.

## Working with issues

- Read the full issue and discussion with `gh issue view NUMBER --json number,title,body,labels,comments`.
- List candidates with `gh issue list --state open --label ready-for-agent`.
- Publish with `gh issue create --title TITLE --body-file -` and supply the body on standard input. Apply the appropriate [triage label](triage-labels.md) with `--label`.
- For a parent issue, use `--parent NUMBER` at creation or `gh issue edit PARENT --add-sub-issue CHILD` afterward.
- Use `gh issue edit NUMBER --add-label LABEL` or `--remove-label LABEL` to update triage.
- Explain decisions with `gh issue comment NUMBER --body TEXT`. When closing an issue, post the explanation before running `gh issue close NUMBER`.

## Blocking relationships

Use GitHub's native issue dependencies. Pass `--blocked-by 12,14` when
creating an issue, or run `gh issue edit CHILD --add-blocked-by BLOCKER`.
Use actual GitHub issue numbers. A parent groups work and does not
automatically block its children.

A ticket can start once every blocker has closed. The label alone
does not indicate that work can start. Check for open blockers with

```sh
gh issue view NUMBER --json blockedBy --jq '[.blockedBy.nodes[] | select(.state == "OPEN")]'
```

## Pull requests as a triage surface

**PRs as a request surface: no.**

Keep external pull requests out of the issue triage queue. Issues and
pull requests share a number sequence on GitHub.
