# Lens: surfaces

Enumerate every way a person or system reaches the repository's capabilities,
then compare them.

Entry points include each binary's or app's command tree, HTTP routes per
listener, bots and chat apps, UIs (web, desktop, terminal), notifications,
`scripts/`, task-runner entries (`mise.toml`, `Makefile`, `package.json`),
schedules and deploy units.

Produce a matrix: rows are capabilities, columns are surfaces, cells name the
command, route or handler. Then report:

- one capability exposed on several surfaces in different shapes, where one
  shape would do;
- surfaces that duplicate each other (a script beside a subcommand, two
  browsers of the same data, a bot command beside a CLI command);
- surfaces that are thin pass-throughs adding nothing over another;
- commands whose names or flags differ across binaries for the same act;
- surfaces with no evidence of use in `usage.md` or of being invoked by a
  schedule or deploy script.

For each overlap, say which surface should survive and why.
