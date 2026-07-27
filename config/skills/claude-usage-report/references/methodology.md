# Methodology

How the seat comparison is computed, and the conditions under which it stops
being trustworthy.

## The problem

Anthropic publishes seat limits as session and weekly caps expressed as
multiples of the Pro plan, not as a token or currency allowance. Extra usage
beyond those caps is billed at standard API rates. So the quantities that
decide the commercial question are on two different scales:

- Usage is observable in currency, through the API-rate value that the Claude
  Code Analytics endpoint reports per model per day.
- The allowance is published as an opaque multiplier.

Comparing a standard seat against a premium seat needs both on the same scale.
The allowance therefore has to be recovered from behaviour rather than read off
a price list.

## Fitting the allowance

For each person with a non-zero bill, the script solves for the weekly
allowance `A` that reproduces the bill:

```
sum over weeks of max(0, weekly_value - A * days_in_week / 7) = billed_extra
```

`weekly_value` is the API-rate value of the tokens that person consumed in that
week. The right-hand side is what the company was actually charged.

The left-hand side is continuous and non-increasing in `A`: raising the
allowance can only reduce or hold the modelled overage. It equals the full
period value at `A = 0` and reaches zero at `A = peak weekly rate`. A bisection
over that interval converges on the unique solution.

Weekly windows rather than a monthly pool is the part that matters. Limits
reset weekly, so a person can be billed for one heavy week while their monthly
total sits well inside a monthly-pool model. Fitting on a monthly total would
attribute that bill to volume when it came from timing.

Partial weeks at the period edges are handled by scaling the allowance by
`days_in_week / 7`.

### Tier allowance

Per-person fits are noisy, so the tier allowance is the median across the
people on that tier whose fit is usable. A fit is discarded when the bill
accounts for 80 percent or more of that person's measured Claude Code usage,
because the implied allowance then collapses towards zero. In practice that
pattern means the bill came mostly from Claude on web or desktop, which this
report cannot see. Including it would drag the tier estimate down for everyone.

Where one tier has no usable sample, it is derived from the other using the
premium ratio. Where both tiers have samples, the report prints the observed
ratio alongside the assumed one, and warns when they disagree by more than 1.0.
The observed ratio is the better number once the sample covers more than a few
people.

### When nothing was billed

A zero bill is consistent with any allowance at or above that person's peak
weekly usage. The fit returns no value and the report states the lower bound
instead. This is a genuine limit of the method, not a gap to be filled with an
assumption.

## The counterfactual

For a standard-seat person, the modelled extra usage on a premium seat is:

```
premium_extra = sum over weeks of max(0, weekly_value - A_premium * days_in_week / 7)
```

with `A_premium` the calibrated premium tier allowance. The comparison is then:

```
current  = standard_seat_price + billed_extra
premium  = premium_seat_price  + premium_extra
delta    = current - premium
```

A positive delta means the premium seat would have been cheaper for the period.
Premium seats are evaluated the same way in the opposite direction.

Seat fees are priced per calendar month while the report window is arbitrary,
so the seat price is prorated by the share of a calendar month the window
covers. Each calendar month the window touches contributes the fraction of its
own days that fall inside the window, which gives exactly 1.0 for a whole month
and 0.5 for a fortnight. Without that, a two-week window would compare two weeks
of usage against a full month of seat fee and bias every verdict towards the
cheaper seat. The billed extra usage in the roster has to cover the same window
for the comparison to hold, which is why `--month` is the safer mode.

### The assumption-free bound

One result needs no allowance model at all. A premium seat costs the seat price
gap whether or not the person ever exceeds its allowance, and the modelled
extra can never fall below zero. So:

```
max_saving = billed_extra - (premium_price - standard_price)
```

is a ceiling on any saving from moving that person up, and a negative value
settles the question. This bound survives every criticism of the calibration,
which is why the report prints it next to the modelled figure rather than
behind it.

## Optimisation levers

Three levers are dollarised. Each is bounded in a stated direction.

**Model routing.** Prices a share of Opus-tier and Fable-tier input and output
tokens against the substitution model in the rate card. Cache reads and cache
writes stay where they are. This uses the rate card rather than the reported
cost, so it is an assumed counterfactual. It also trades capability for cost,
which the number does not express.

**Cache discipline.** Where a person's cache-read share sits below the team
median, the shortfall in context tokens is priced at the difference between the
full input rate and the cache-read rate. The team median is only computed when
at least three people have enough volume to form one. This is an upper bound:
part of the gap is driven by Claude Code itself rather than by the user.

**Rework.** The reject rate applied to output cost, as a ceiling on output
spend that produced discarded edits. It assumes rejected actions consumed
output in proportion to their share of all actions, which over-attributes,
because rejected edits are usually smaller than accepted ones.

The rate card in `pricing.json` prices Sonnet 5 at the standard 3.00 and 15.00
per million tokens rather than the introductory rate, which understates the
routing saving. That is the conservative direction.

## Unavoidable usage

Reported as a range with two independent ends.

- **Habitual baseline.** The median weekly run rate, normalised so a part week
  at the period edge does not distort the median, then scaled by the period
  length. Spikes drop out, so what is left is the ordinary week.
- **Lever floor.** Period value minus every lever, assuming all of them land in
  full.

They are not reconciled or averaged. One is empirical and ignores the levers;
the other is model-based and assumes perfect execution. Both are capped at the
person's actual usage value. The pair brackets the quantity; a single number
would imply a precision neither estimate has.

## Where the model breaks

Ordered by how much damage each does.

1. **Usage outside Claude Code.** The single largest error source. Claude on
   web, desktop, mobile, and Cowork shares the per-person limit and is not
   measured. Any bill driven by that usage produces a fitted allowance that is
   too low, and therefore a modelled premium extra that is too high. The
   80 percent guard catches the severe cases and nothing catches the mild ones.
2. **The premium ratio.** Taken from the published per-session multipliers,
   6.25 against 1.25 relative to Pro. Session multipliers and weekly caps are
   different mechanisms, and there is no published basis for assuming they
   scale together. Prefer the observed ratio once the sample supports one.
3. **Sample size.** A month gives four or five weekly observations per person.
   That is thin for a per-person fit and the reason the tier median exists.
4. **Fixed weeks.** Windows are Monday to Sunday. The documented reset is
   rolling from the start of a session, so weeks near a period boundary are
   approximate.
5. **Behaviour is not static.** Someone who self-limits to stay inside a
   standard allowance will use more on a premium seat. The counterfactual holds
   the usage pattern fixed and therefore understates premium-seat spend.
6. **Hand-entered billing figures.** Billed extra usage is typed in from
   claude.ai. Transcription errors propagate straight into the fitted
   allowance.

## Sources

- Claude Code Analytics API: `platform.claude.com/docs/en/manage-claude/claude-code-analytics-api`
- Extra usage billing: `support.claude.com/en/articles/12005970-additional-usage-for-claude-for-work-team-and-enterprise-plans`
- Team seat pricing: `claude.com/pricing`
- Spend Limits API, Claude Enterprise only: `platform.claude.com/docs/en/manage-claude/spend-limits-api`
