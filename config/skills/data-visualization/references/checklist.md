# Checklist

Run this, then your target file's *Definition of done*, before calling any chart finished. It is short on purpose;
a long checklist gets skimmed. Answer each one out loud with the evidence, not with
"yes".

## The claim

- [ ] The title is a **sentence stating the finding**, not the chart type.
- [ ] The subtitle names the **measure, units and scope**.
- [ ] There is exactly **one** claim. If you can name a second, the figure splits.
- [ ] Nothing in the figure is decorative. Every mark is doing work.

## Honesty

- [ ] **Measured, derived, interpreted and recommended** are visibly distinct, and
      the figure says which is which.
- [ ] **Uncertainty is shown**, not hidden — bands, intervals, or an explicit
      statement that it is unquantified.
- [ ] No causal language or arrow that the study design does not support.
      Association is labelled association.
- [ ] Compositional data (relative abundances) is labelled relative.
- [ ] Confounders that change the reading — depth, season, protocol, land use —
      are stated.
- [ ] The axis starts where the encoding requires (zero for length encodings), and
      any truncation is flagged rather than quiet. Log scales are labelled; no dual
      axes; sizes scale by area.
- [ ] A benchmark or percentile **names its reference set, the matching criteria,
      and its *n***.
- [ ] The provenance block is present: measure, units, *n*, source/protocol, date,
      assumptions.
- [ ] A conceptual figure is marked **schematic** rather than implying data.

## The house look

- [ ] Colour is by role — Lime subject, Gold comparison, neutral context, ink
      structure, functional hues for status only.
- [ ] No blue except register A azure for a peer series; Info blue is status, never a series.
- [ ] **No hex values.** Every colour is a token by name, and every missing
      treatment is flagged rather than filled.
- [ ] Status hues are not being used as a categorical series.
- [ ] Every number is **IBM Plex Mono, tabular**; every word is Inter.
- [ ] The chart form is one from `chart-forms.md`, or the departure is named
      as a decision for a person.
- [ ] Stroke weights, radii, spacing and motion come from the token scale.
- [ ] You **looked at the Graphs board export** (`board/`) for your theme and the figure sits
      next to it without looking foreign.
- [ ] Editorial figure: transparent, unboxed, no shadow. Dashboard tile: a real
      design-system card, not a hand-rolled one.

## Reachability

- [ ] Colour is never the only encoding — position, length, shape, dash, opacity,
      or a direct label carries it too.
- [ ] Readable in **greyscale**.
- [ ] Text contrast clears AA on its actual background (remember Lime on white is
      1.66:1 and carries no words).
- [ ] The static, reduced-motion, keyboard-only reading carries the claim; hover
      and animation only add detail.
- [ ] Where the figure carries numbers, the numbers are also available as a table
      or text.

## It actually works

- [ ] **You rendered it and looked at it** — at the size and in the theme the
      reader will see, at desktop and mobile width for web, at 100 % zoom for
      print.
- [ ] Deterministic: seeded, no timestamps, no render-time network call. Running it
      twice gives the same bytes.
- [ ] The project's own gate is green (`mise run check`, or a clean Typst compile).
- [ ] You stated which palette you used, and flagged any unresolved decision you
      ran into rather than deciding it silently.
