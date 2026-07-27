---
name: claude-usage-report
description: >
  Generate a Claude Code seat and usage report for the team. Answers, per
  person: what their Claude Code usage cost at API rates, what extra usage was
  actually billed on their current seat, and what the same usage pattern would
  have cost on a premium seat instead of a standard one. Also breaks the usage
  pattern down into the part that is structural and the part that has an
  optimisation lever attached. Use whenever someone asks about Claude Code
  spend, seat mix, standard versus premium seats, extra usage, usage credits,
  overages, "are we on the right plan", "who is burning the most", "should
  X move to a premium seat", cost per developer, or Claude Code cost
  optimisation. Also use to produce a monthly or quarterly usage review.
---

# Claude Code seat and usage report

Produces a per-person report that answers one commercial question: is each
person on the seat that costs the company least, given what they actually do?

The script is `scripts/claude_usage_report.py`. Standard library only, Python
3.9 or later, no install step.

## What the report can and cannot know

This matters more than the mechanics, because the central number in the report
is derived rather than measured.

| Class | Content | Where it comes from |
| --- | --- | --- |
| measured | Tokens by model, API-rate value of those tokens, sessions, lines of code, commits, pull requests, tool accept and reject counts | `GET /v1/organizations/usage_report/claude_code` |
| operator-supplied | Seat tier per person, extra usage actually billed | A CSV the operator fills in from claude.ai billing |
| assumed | Seat prices, API rate card, ratio between the premium and standard allowance | `scripts/pricing.json` |
| derived | Weekly allowance calibration, premium counterfactual, optimisation levers, unavoidable usage range | The script |

Two gaps are worth stating before anyone acts on the output.

**Billed extra usage has no Team-plan API.** The Spend Limits API exposes
`period_to_date_spend` per member, but it is Claude Enterprise only. On a Team
plan an owner has to read the figures out of claude.ai billing settings and
type them into the roster CSV. Without them the report still produces a bound
on the answer, but not a point estimate.

**Only Claude Code usage is measured.** Claude on web, desktop, mobile, and
Cowork draws on the same per-person limit, so it contributes to a bill this
report cannot see. Where someone's bill is large relative to their measured
Claude Code usage, the script detects it, flags that person, and excludes them
from the allowance calibration rather than letting them distort it.

## Running it

1. Get an Admin API key. Console organisations create one under
   **Console > Settings**; Claude Enterprise organisations create a scoped key
   in claude.ai. If the organisation is on a Team plan and cannot create one,
   the API path is closed and the usage figures have to come from the claude.ai
   usage screen instead.

   ```bash
   export ANTHROPIC_ADMIN_KEY=sk-ant-admin...
   ```

2. Build the roster. Copy `scripts/seats.example.csv` and fill it in. Only
   `email` is required, but the seat comparison needs `seat`, and the point
   estimate needs `billed_extra_usage_usd` for the same period.

   ```csv
   email,seat,billed_extra_usage_usd,note
   dev.one@soilytix.com,standard,142.80,
   dev.two@soilytix.com,standard,0,
   lead@soilytix.com,premium,31.20,
   ```

3. Run it for a completed billing month. Extra usage resets at 00:00 UTC on the
   first of each calendar month, so `--month` lines the report up with the
   invoice.

   ```bash
   python3 scripts/claude_usage_report.py \
     --month 2026-06 \
     --seats seats.csv \
     --cache raw-2026-06.json \
     --out claude-usage-2026-06.md \
     --html claude-usage-2026-06.html \
     --json claude-usage-2026-06.json
   ```

The endpoint returns one day per request, so a month is 30 calls. `--cache`
stores the raw responses and re-reads them on the next run, which makes
re-running with different assumptions free. Add `--offline` to work from the
cache with no network access at all.

### Options worth knowing

| Flag | Effect |
| --- | --- |
| `--month YYYY-MM` | Whole billing month, clipped to yesterday. Preferred over `--start` and `--end`, because the billed extra usage in the roster is a monthly figure. |
| `--start` / `--end` | Arbitrary window. Seat fees are prorated by the share of a calendar month covered, and the report says so. Supply billed extra usage covering the same window or the two sides of the comparison measure different spans. |
| `--billing annual` | Price seats at the annual rate. Default is monthly. |
| `--premium-ratio N` | Override the assumed premium to standard allowance ratio. Default comes from `pricing.json`. |
| `--substitution-share N` | Share of Opus-tier work priced against the cheaper model in the routing lever. Default 0.25. |
| `--default-seat standard` | Treat people missing from the roster as being on that seat. |
| `--offline` | Cache only, no API calls. Days absent from the cache are reported as a data-completeness warning at the top of the output, because a gap understates every total. |

Outputs are independent: `--out` for Markdown, `--html` for a self-contained
page in the Soilytix palette, `--json` for anything downstream. With no `--out`
the Markdown goes to stdout.

## Reading the seat decision

Three columns carry different weight.

**Max saving** is `billed extra usage - seat price gap`. It holds without any
assumption about allowances, because a premium seat costs the gap whether or
not the person ever exceeds its allowance. When it is negative, no allowance
model can make a premium seat pay for that person, and the verdict is settled.

**Modelled premium extra** is the derived figure. It comes from a weekly
allowance fitted to observed behaviour, described in
`references/methodology.md`. Treat it as an estimate with a stated error
direction, not as a quote.

**Delta** is positive when the other seat would have been cheaper for the
period. Premium seats are checked in the same way, in the opposite direction.

## Reading the usage pattern

The pattern section exists to separate usage that is a cost of doing the work
from usage that responds to a change in habit or configuration.

- **Peak week share.** Limits reset weekly, so a bill can come from one heavy
  week while the monthly total looks ordinary. A high share with a modest total
  points at scheduling rather than volume.
- **Cache-read share.** Cache reads as a fraction of all context tokens. A low
  share means context is being re-sent at full input price. Frequent restarts,
  a churning `CLAUDE.md`, and switching models mid-session all push it down.
- **Reject rate.** Output tokens behind a rejected edit were paid for and then
  discarded.
- **Opus-tier cost share.** How much of the spend sits on the most expensive
  models.

**Unavoidable usage** is reported as a range, not a point. The two ends come
from different directions: the habitual weekly run rate with spikes removed,
and what is left once every lever in the report lands in full. They are not
averaged, because they measure the same thing badly in opposite ways. The gap
between the top of that range and the total is the part worth working on.

Lever values are indicative. Model routing trades capability for cost, the
cache figure is an upper bound, and the rework figure is a ceiling. None of
them is a committed saving.

## Before acting on the output

- Run two or three periods before moving anyone between seats. One month is a
  short sample for a per-person allowance, and the calibration is only as good
  as the billed figures typed into the roster.
- A seat change alters behaviour. Someone who currently self-limits to avoid
  extra usage will use more on a premium seat, which the counterfactual does
  not model.
- Re-check `scripts/pricing.json` against the sources listed inside it before
  quoting any figure outside the company, and bump `as_of` when you do.

## Files

| Path | Purpose |
| --- | --- |
| `scripts/claude_usage_report.py` | The script |
| `scripts/pricing.json` | Seat prices, API rate card, allowance ratio, all dated |
| `scripts/seats.example.csv` | Roster template |
| `references/methodology.md` | How the allowance is fitted, and where the model breaks |
