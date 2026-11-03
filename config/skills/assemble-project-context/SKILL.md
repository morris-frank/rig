---
name: assemble-project-context
description: Assemble the scattered context for one Soilytix customer project, or one cross-cutting question (e.g. a project code), into a vault folder. Finds what lives where across meeting transcripts, Slack, HubSpot, SharePoint, Notion, Linear, the lab sheet and local files, then captures it with provenance. Use for "stand up a doc-dump for project X", "gather everything on X", "concentrate the context for X", "what do we have on customer X", "find the docs and papers for X", or "check code X against every system". Read-only on every upstream system. Not for writing reports (use soilytix-document) or filing a single note (use obsidian-note).
---

# Assemble project context

Status: **draft** (2026-11-02), distilled from the Bayer yield drag doc-dump and the project-ID alignment sessions. See `2026-11-02 Where Soilytix project context lives.md` for the source map and its gotchas.

## Invariants

- **Read-only upstream.** Never post, react, edit, mint or write to Slack, HubSpot, SharePoint, Notion, Linear, Neon or the ledger. Local moves and deletions only on the user's say-so.
- **Provenance on everything.** Each captured file names its system, path or permalink or thread ID, and capture date. Quote verbatim; never paraphrase inside a captured source.
- **Facts vs reading.** Report contradictions between sources as contradictions. Label inferences as "my reading". Say when a claim rests only on the user's word.
- **Correct the brief.** If evidence shows a person, code or project was mislabelled in the request, say so before building on it.

## Layout

```
<vault>/team/cust/<customer>/            # customer-general material
  meetings/   files/   notes/
  <project>/                             # project-specific material
    meetings/                            # relative symlinks into vault/meetings
    files/{sharepoint,slack,papers}/     # originals or text extractions
    notes/                               # YYYY-MM-DD <Title>.md, one per meaningful text
    <date> <project> source register.md  # what lives where upstream
    code -> ~/code/soilytix/cust/<project>
```

## Steps

### 1. Inventory what is already local (inline, no agents)
- `vault/inbox/`, `~/Downloads/`, `vault/meetings/` (grep for customer, people, project terms).
- `cmp` suspected duplicates (inbox meeting exports are usually byte-identical to `vault/meetings/`).
- Score meetings for relevance (grep counts for project terms vs customer name). Split project-specific from customer-general.
- Symlink meetings relatively; link other local files. Do not move anything yet.

### 2. Locate upstream (parallel read-only agents, one per source)
Brief each agent with the people (and which side they are on), codes, sites, topics and search terms, and list what is already known so it gets skipped. Ask for a **location table**: name | URL / ID | folder or channel | date | author | one-line what | tag (project / customer-general / papers-refs), plus searches that found nothing.

| Source | Where to look | Tool notes |
|---|---|---|
| SharePoint (Company site) | `Soilytix GmbH/09 - Extern/P00xx - <Customer>`, `36 - Lab/Projects/L-xxx_*`, `02 - Intern/`, `00 customer projects status/`, Teams chat files (papers) | M365 `sharepoint_search`, `sharepoint_folder_search`, `read_resource` (text only, about 190k chars per sheet) |
| Slack | `#cust-<customer>-*`, `#svc-p00xx-*`, `#hubspot-deal-digest`, `#com-*`; files and links in threads | `slack_search_public_and_private`, `read_channel`, `read_thread`, `read_file` |
| HubSpot emails | `~/data/hubspot/hubspot.jsonl` (emails only, from mid-April 2026) | jq / `python3 -I`; group by `th`; trust signatures over `from` |
| HubSpot live | Deals, quotes, line items, notes, company record | HubSpot MCP; keep SQL ORs at 8 or fewer per query |
| Notion | Project page, account room, timeline rows, product use-case pages | `notion-search`, `notion-fetch` |
| Linear | `P00xx - <Customer>` or placeholder-named projects | `get_project`, `list_issues` |
| Lab sheet | `Incoming 2024.xlsx` Processing sheet: Company, projectID, INT/EXT, library number | Ask the user to download it; parse with openpyxl |

### 3. Report and let the user choose
Merge the tables into a `source register` note (SharePoint, Slack, Notion/Linear/Figma, HubSpot, papers, conflicts and open points). Give full, URL-encoded SharePoint links so the user can pick what to fetch. Flag contradictions (counts, amounts, dates, codes, deliverables) and billing gaps.

### 4. Capture (parallel agents again, scoped to what the user wants)
- **Files:** save originals when the tool returns binaries (Slack does); otherwise text extractions as `<original name>.md` with frontmatter.
- **Notes:** one per meaningful text (briefs, handovers, decisions, call summaries, key email threads, Notion pages, Linear project). Each has a 2–4 line "What this is" summary, then the source verbatim with author, timestamp and permalink. Logistics threads get one line per message.
- **Papers:** resolve DOIs via Unpaywall, curl only real PDFs (check with `file`), name `<FirstAuthor> <Year> - <short title>.pdf`, and write an index. List paywalled or blocked ones as DOI URLs for the user to fetch.

### 5. Consolidate
On the user's go: move local originals into the folder (replace the links), delete exact duplicates, and move code to `~/code/soilytix/cust/<project>` with a vault symlink. Keep big recreatable dependencies such as R or Python libraries out of the git-tracked vault. Fix stale paths in READMEs and the register.

## Frontmatter

```yaml
---
type: source | note
title: "<title>"
description: "<one line>"
resource: "<system> <path | permalink | th=<id>>; captured <YYYY-MM-DD>"
tags: [<customer>, <system>]
date: <date of the source>
---
```

## Known traps

- Inbox meeting exports duplicate `vault/meetings/`. Link the latter.
- The HubSpot export holds emails only; deal and contact records need the live MCP.
- SharePoint cannot give binaries through the connector and is not synced locally.
- Wiley and ScienceDirect block scripted PDF downloads.
- Placeholder names (`P???`, `PXXXXXX`, `…-id-pending`) hide the real code. Check the ledger or HubSpot `soilytix_project_code`.
- Same customer under several names, or one name used for two projects. Resolve with library numbers and emails.

## Open questions for this draft

- Should step 4 default to capturing everything, or always wait for the user's pick after step 3?
- Is there a SharePoint "Team" site the connector cannot see?
- Should the source register become a standing note per customer that is updated, not re-created?
