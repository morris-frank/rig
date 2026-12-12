<img src="icons/icon.png" align="left" width="128" hspace="16" alt="asn icon">

<h3>asn</h3>

<p>
  <sub>YOUR BANK HISTORY, ON YOUR DISK</sub>
  <br>
  <strong>Mirrors bank transactions from Lunch Flow locally and tags them with an LLM that never sees a name or a number.</strong>
  <br>
  <br>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <img src="https://img.shields.io/badge/needs-bash%20%C2%B7%20curl%20%C2%B7%20jq%20%C2%B7%20llm-1AB172?style=flat-square&amp;labelColor=16211B" alt="Needs bash, curl, jq and llm">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Configuration](#configuration)
- [Development](#development)

## What it does

One bash script with three commands. Named after the bank it was written for; it works with any
account [Lunch Flow](https://www.lunchflow.app/docs/api/personal-api-overview) connects.

**`asn sync`** fetches every account into `~/.local/share/asn` (directory 700, files 600):
`accounts.json`, an appended `balances.jsonl` (one snapshot per account per run) and
`transactions/<account id>.json`. The first run pulls full history, later runs re-fetch the last
30 days and merge by id. Stored transactions are never dropped, because banks serve a limited
window and the local copy is meant to outlive it. One bank being down skips that account and
exits 1.

**`asn tag`** gives every transaction one tag from a fixed list (groceries, eating-out,
transfer-own, income-client, …) by asking `llm` about each *counterparty* once, not each
transaction. What goes out is scrubbed first:

- IBANs, `RF` references, emails, card and terminal ids and long numbers become `<IBAN>`, `<REF>`,
  `<ID>`, `<NUM>`.
- Businesses and card merchants keep their name, city and merchant category code: that is the
  tagging signal. Private people become `PERSON_n`, and every token of their names is masked as
  `<NAME>` wherever it appears. Your own accounts never go out and are tagged `transfer-own`.
- Amounts go as a band (`10-50`, `1k-5k`), dates as a count of payments and of months.

Only untagged counterparties are sent, so later runs cost little. `tagged.json` holds every
transaction with its account, counterparty and tag. The scrub lowers exposure; it does not make
the data anonymous, since a rare merchant in a small town still says something.

**`asn report`** turns `tagged.json` into a budget note per month (`2026-11`) or quarter
(`2026-Q4`): spend per tag against your budget and the average of the 12 months before, income,
top counterparties and the latest balances. A period still running shows the day count and a
linear projection to its end. Monthly budgets per tag go in `budget.json` (`{"groceries": 500}`);
a tag without one is compared to its 12-month average. Transfers between your own accounts are
left out. With `-o DIR` and no period it writes this and last month and quarter as
`2026-12 Budget.md` and `2026 Q4 Budget.md`, so a closed period is rewritten once more after
late postings land.

**`asn`** on its own opens the budget on screen and syncs behind it (`asn sync && asn tag`,
skipped when the data is under 15 minutes old or with `--no-sync`); the list reloads when the
sync lands. Four views: budget per tag with a gauge against plan and a 12-month sparkline,
months, transactions, counterparties, each with block-character charts beside it. Enter drills
from a tag or counterparty into its transactions and esc backs out; `t` retags a counterparty
(the same `tags.json` entry `asn tag` would write), `b` sets a tag's monthly budget, `n` opens
the period's note, `S` syncs again. `asn 2026-Q3` opens on that period; `asn 2026-Q3 --print`,
or any run off a terminal, prints the plain table. The keys: `asn ui --help`.

## Install

```sh
brew tap morris-frank/rig https://github.com/morris-frank/rig
brew install --HEAD morris-frank/rig/asn
```

`tag` needs [`llm`](https://llm.datasette.io) with a model configured.

## Usage

```sh
asn                      # the budget on screen, synced behind it
asn 2026-11 --print      # one month's budget as a plain table
asn sync                 # fetch
asn tag -n               # print exactly what would be sent, send nothing
asn tag                  # tag what is new, print counts per tag
asn report 2026-Q3       # one quarter to stdout
asn report -o ~/notes    # this and last month and quarter as notes
jq -r '.[] | select(.tag == "eating-out") | [.date, .amount, .counterparty] | @tsv' \
  ~/.local/share/asn/tagged.json
```

Fix a wrong tag with `t` on screen, or by editing `tags.json` (counterparty key → tag); `tag`
never overwrites one.
Fix a wrong person/business guess in `overrides.json`:

```json
{
  "self": ["your name", "your other account"],
  "person": ["a friend the guess missed"],
  "business": ["a shop that looked like a name"],
  "accounts": {"12345": "self-employed business account"}
}
```

Keys are the counterparty lowercased with everything but letters squeezed to single spaces.
`people.json` maps each `PERSON_n` back to its key and never leaves the machine.

## Configuration

| Variable | Default | Consumed by |
|---|---|---|
| `LUNCHFLOW_API_KEY` 🔑 | — | `sync` |
| `ASN_KEY_FILE` | `~/.config/lunchflow-api.key` | `sync`, when the key is not in the environment |
| `ASN_DATA` | `$XDG_DATA_HOME/asn` or `~/.local/share/asn` | everything |
| `ASN_OVERLAP_DAYS` | `30` | how far back each later `sync` re-fetches |
| `ASN_MODEL` | `llm`'s default | `tag` |
| `ASN_BATCH` | `60` | counterparties per `llm` call |
| `ASN_API_BASE` | `https://www.lunchflow.app/api/v1` | `sync` |

## Development

Needs mise; `mise install` brings shellcheck, shfmt, prek and gitleaks and installs the hook.
`mise run check` is the definition of done. [`AGENTS.md`](AGENTS.md) is the working agreement.
