<img src="icons/icon.png" align="left" width="128" hspace="16" alt="outlook-markdown icon">

<h3>outlook-markdown</h3>

<p>
  <sub>A MAIL, AS MARKDOWN, ONE CLICK</sub>
  <br>
  <strong>Outlook add-in that copies the open mail to the clipboard as Markdown: headers, body and attachment names.</strong>
  <br>
  <br>
  <a href="https://github.com/morris-frank/outlook-markdown/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/morris-frank/outlook-markdown/ci.yml?style=flat-square&amp;label=CI&amp;labelColor=16211B&amp;color=1AB172" alt="CI">
  </a>
  <a href="https://outlook-markdown.maurice-frank.workers.dev">
    <img src="https://img.shields.io/badge/install-manifest%20file-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs from a manifest file">
  </a>
  <img src="https://img.shields.io/badge/permission-ReadItem%20only-1AB172?style=flat-square&amp;labelColor=16211B" alt="Asks only for ReadItem">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Where it runs](#where-it-runs)
- [Configuration](#configuration)
- [Development](#development)

## What it does

A *Copy as Markdown* button in Outlook's message toolbar. It opens a small pane with the mail
rendered as Markdown and copies it, ready to paste into a note, an issue or an agent.

```markdown
# Trial results

- **From:** Ana Ruiz <ana@example.com>
- **To:** b@example.com
- **Date:** 2026-12-04 09:05

Hi **team**, …

## Attachments

- results.pdf (1.5 MB)
```

- **Body through Turndown**: the HTML body, with `<head>`, `<style>` and scripts dropped, as ATX
  headings, `-` lists and fenced code.
- **Attachments by name and size.** Inline images are the body's own and are skipped; file
  contents are never read.
- **Pin the pane** and it follows you: every mail you select is converted and copied.
- **No sign-in.** The manifest asks only for `ReadItem`, so Office.js hands over the open message
  and nothing else. The conversion runs in your Outlook; the hosted site only serves static files.
- **Copy falls back** to a selection copy where a host denies the async clipboard, and says
  *Press Copy* when neither works without a click.

## Install

Download the manifest, then in Outlook: *Get Add-ins* → *My add-ins* → *Custom Addins* →
*Add from File*.

```sh
curl -O https://outlook-markdown.maurice-frank.workers.dev/manifest.xml
```

Microsoft has greyed out *Add from URL* in current Outlook builds, so the file is the route. A Microsoft 365 admin can turn custom add-ins off
for an organisation; then the dialog refuses the manifest.

## Where it runs

| Piece | Where |
|---|---|
| Manifest, task pane, icons | `dist/`, served as Cloudflare Workers static assets (`cf deploy dist`) |
| Conversion | In the Outlook client, `src/markdown.js` |
| Hosts | New Outlook (Mac, Windows), Outlook on the web, classic Outlook. Pinning needs Mailbox 1.5 |

## Configuration

| Variable | Default | Consumed by |
|---|---|---|
| `ADDIN_BASE_URL` | `https://outlook-markdown.maurice-frank.workers.dev` | `scripts/build.mjs`, stamped into `manifest.xml` |

See `.env.example`. Publishing uses the `cf` CLI's own sign-in.

## Development

Needs mise. Everything else comes from `mise.toml`.

```sh
git clone https://github.com/morris-frank/outlook-markdown
cd outlook-markdown
mise install          # tools, frozen pnpm install, git hooks
mise run build        # dist/
mise run publish      # build and upload to Cloudflare
```

`mise run check` is the definition of done: the prek hooks (Biome, gitleaks, file hygiene), the
tests, the build and a whole-tree secret scan. `AGENTS.md` is the working agreement.
