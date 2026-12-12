#!/usr/bin/env bun
/**
 * The asn screen (bare `asn`): walk the budget asn keeps, by keyboard. Spend per tag against budget or the
 * 12-month average, months over time, every transaction and counterparty, with plots in
 * block characters; retag a counterparty or set a budget without leaving the screen.
 *
 * Reads ~/.local/share/asn (or $ASN_DATA) as `asn report` does, so the numbers match the notes.
 */
import { parseArgs } from "node:util";
import { existsSync, readFileSync, rmSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import {
  BOLD,
  BoxRenderable,
  C,
  Footer,
  InputRenderable,
  ListView,
  ScrollBoxRenderable,
  TextRenderable,
  capture,
  chunk,
  createCliRenderer,
  fit,
  isEnter,
  pad,
  styled,
  teardown,
  type CliRenderer,
  type KeyEvent,
  type TextChunk,
} from "tui-kit";
import { bar, columns, gauge, spark, type Column } from "./charts";
import {
  Busy,
  DATA,
  INCOME,
  OWN,
  UNTAGGED,
  align,
  contains,
  end,
  label,
  load,
  localToday,
  mi,
  monthName,
  monthly,
  months,
  parties,
  plan,
  reportArg,
  retag,
  setBudget,
  shift,
  summarize,
  taggedAt,
  vsPlan,
  ym,
  type Data,
  type MonthRow,
  type Party,
  type Period,
  type Span,
  type Summary,
  type TagRow,
  type Tx,
} from "./model";

const FRESH_MIN = 15; // minutes: data younger than this is not synced again on start

const HELP = `asn: the budget on screen, synced in the background

Usage: asn [PERIOD] [--print] [--no-sync]     (asn ui ... is the same)

  PERIOD       2026-11, 2026-Q4 or 2026 (default: this month)
  --print      the period's budget as a plain table, no screen (also when piped)
  --no-sync    skip the background sync (it is skipped anyway when the data is under ${FRESH_MIN} min old)
  -h, --help   this help

Views (1-4 or tab)
  1 budget          spend per tag against budget (or the 12-month average), gauge and trend
  2 trends          money out and in per month
  3 transactions    every transaction of the period, or of all time (a)
  4 counterparties  who the money went to

Keys
  ← → / h l    previous / next period      p      month → quarter → year
  .            this period                 /      filter the list
  enter        drill in: a tag or counterparty's transactions, a month's budget
  esc          back out of a drill or filter, then quit         q  quit
  t            retag the counterparty (writes tags.json and tagged.json)
  b            set the tag's monthly budget (budget.json; empty removes it)
  c            the counterparty's transactions   a  period / all time   s  sort
  n            open the period's budget note     S  sync now (asn sync && asn tag)    R  reload

Data: ${DATA} (ASN_DATA). Notes: $ASN_NOTES, else ~/vault/private/_finance.
`;

const ASN = process.env.ASN_BIN || "asn"; // the script that started this screen, for its sync
const NOTES = process.env.ASN_NOTES || join(homedir(), "vault/private/_finance");
const WIDE = 120;

// ── formatting ───────────────────────────────────────────────────────────────

const eur = (x: number) => (x < 0 ? "-" : "") + Math.round(Math.abs(x)).toLocaleString("en-US");
const cents = (x: number) => (x < 0 ? "-" : "") + Math.abs(x).toLocaleString("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const pct = (r: number) => `${Math.round(r * 100)}%`;
const plain = (s: string) => s.replace(/[\x00-\x1f\x7f]/g, " ");
const nl = chunk("\n");
const line = (...cs: TextChunk[]) => [...cs, nl];
const head = (s: string) => line(chunk(s, { fg: C.muted, attributes: BOLD }));
const kv = (k: string, v: string | TextChunk[]) => line(chunk(k.padEnd(13), { fg: C.muted }), ...(typeof v === "string" ? [chunk(v)] : v));
const vsInk = (r: number | null) => (r == null ? C.muted : r > 1.1 ? C.negative : r > 1 ? C.warning : C.positive);

// ── rows ─────────────────────────────────────────────────────────────────────

type View = "budget" | "trends" | "tx" | "parties";
const VIEWS: View[] = ["budget", "trends", "tx", "parties"];
const VIEW_NAME: Record<View, string> = { budget: "budget", trends: "trends", tx: "transactions", parties: "counterparties" };

type Row =
  | { kind: "tag"; r: TagRow; spark: number[] }
  | { kind: "month"; m: MonthRow; max: number }
  | { kind: "tx"; t: Tx }
  | { kind: "party"; p: Party; spark: number[] };

type Facet = { tag?: string; counterparty?: string; all?: boolean };
type Frame = { view: View; facet: Facet; cursor: number; filter: string };

const NAME = 18;
const NUM = 9;
const SPARK = 12;

function paintTag(x: Extract<Row, { kind: "tag" }>, on: boolean, w: number, scaleMax: number): TextChunk[] {
  const r = x.r;
  const p = plan(r);
  const vs = vsPlan(r);
  const inRow = r.dir === "in";
  const fixed = NAME + 3 * (NUM + 1) + 1 + 6 + 1 + SPARK + 1;
  const gw = Math.max(6, w - fixed);
  const value = r.proj ?? r.total;
  return [
    chunk(pad((inRow ? "+ " : "") + r.tag, NAME), { attributes: on ? BOLD : 0, fg: inRow ? C.positive : undefined }),
    chunk(" " + pad(eur(r.total), NUM, true), { attributes: BOLD }),
    chunk(" " + pad(r.proj != null ? eur(r.proj) : "", NUM, true), { fg: C.muted }),
    chunk(" " + pad(p ? eur(p.value) + (p.kind === "avg" ? "~" : "") : "", NUM, true), { fg: C.muted }),
    chunk(" "),
    ...(inRow ? [chunk(bar(scaleMax > 0 ? r.total / scaleMax : 0, gw), { fg: C.positive })] : gauge(value, p?.value ?? null, gw, scaleMax)),
    chunk(" " + pad(vs != null && !inRow ? pct(vs) : "", 6, true), { fg: vsInk(inRow ? null : vs) }),
    chunk(" " + spark(x.spark), { fg: inRow ? C.positive : C.accent }),
  ];
}

function paintMonth(x: Extract<Row, { kind: "month" }>, on: boolean, w: number): TextChunk[] {
  const net = x.m.in - x.m.out;
  const bw = Math.max(6, w - (8 + 3 * (NUM + 1) + 1));
  return [
    chunk(ym(x.m.m).padEnd(8), { attributes: on ? BOLD : 0 }),
    chunk(" " + pad(eur(x.m.out), NUM, true), { attributes: BOLD }),
    chunk(" " + pad(eur(x.m.in), NUM, true), { fg: C.positive }),
    chunk(" " + pad((net >= 0 ? "+" : "") + eur(net), NUM, true), { fg: net >= 0 ? C.positive : C.negative }),
    chunk(" " + bar(x.max > 0 ? x.m.out / x.max : 0, bw), { fg: C.accent }),
  ];
}

function paintTx(t: Tx, on: boolean, w: number): TextChunk[] {
  const acct = 14;
  const rest = Math.max(8, w - (10 + 1 + 11 + 1 + 15 + 1 + acct + 1));
  return [
    chunk(t.date, { fg: C.muted }),
    chunk(" " + pad(cents(t.amount), 11, true), { fg: t.amount > 0 ? C.positive : undefined, attributes: BOLD }),
    chunk(" " + pad(t.tag, 15), { fg: t.tag === UNTAGGED ? C.warning : C.muted }),
    chunk(" " + pad(plain(t.counterparty) + (t.pending ? " · pending" : ""), rest), { attributes: on ? BOLD : 0 }),
    chunk(" " + pad(t.account, acct), { fg: C.muted }),
  ];
}

function paintParty(x: Extract<Row, { kind: "party" }>, on: boolean, w: number): TextChunk[] {
  const p = x.p;
  const rest = Math.max(8, w - (NUM + 1 + 5 + 1 + 15 + 1 + SPARK + 1));
  return [
    chunk(pad(plain(p.name), rest), { attributes: on ? BOLD : 0 }),
    chunk(" " + pad(eur(p.total), NUM, true), { attributes: BOLD, fg: p.total < 0 ? C.positive : undefined }),
    chunk(" " + pad(String(p.count), 5, true), { fg: C.muted }),
    chunk(" " + pad(p.tag, 15), { fg: p.tag === UNTAGGED ? C.warning : C.muted }),
    chunk(" " + spark(x.spark), { fg: C.accent }),
  ];
}

// ── app ──────────────────────────────────────────────────────────────────────

type Mode = "list" | "filter" | "pick" | "budget";

class App {
  d: Data;
  today = localToday();
  period: Period;
  view: View = "budget";
  facet: Facet = {};
  filter = "";
  stack: Frame[] = [];
  mode: Mode = "list";
  sortBy: "date" | "amount" = "date";
  sum!: Summary;
  scaleMax = 0;

  title: TextRenderable;
  tabs: TextRenderable;
  filterBar: BoxRenderable;
  filterInput: InputRenderable;
  colhead: TextRenderable;
  body: BoxRenderable;
  list: ListView<Row>;
  side: BoxRenderable;
  detailBox: ScrollBoxRenderable;
  detail: TextRenderable;
  pickBox: BoxRenderable;
  pickTitle: TextRenderable;
  pickInput: InputRenderable;
  pickList: ListView<string>;
  footer: Footer;

  constructor(readonly r: CliRenderer, d: Data, period: Period, readonly quit: () => void) {
    this.d = d;
    this.period = period;
    const root = new BoxRenderable(r, { flexDirection: "column", width: "100%", height: "100%" });
    r.root.add(root);

    this.title = new TextRenderable(r, { height: 1, paddingLeft: 1, content: "" });
    this.tabs = new TextRenderable(r, { height: 1, paddingLeft: 1, content: "" });
    root.add(this.title);
    root.add(this.tabs);

    this.filterBar = new BoxRenderable(r, { flexDirection: "row", height: 1, paddingLeft: 1, visible: false });
    this.filterBar.add(new TextRenderable(r, { content: styled(chunk("/ ", { fg: C.accent, attributes: BOLD })) }));
    this.filterInput = new InputRenderable(r, { flexGrow: 1, placeholder: "filter" });
    this.filterInput.on("input", () => {
      this.filter = this.filterInput.value;
      this.refresh();
    });
    this.filterBar.add(this.filterInput);
    root.add(this.filterBar);

    this.body = new BoxRenderable(r, { flexDirection: "row", flexGrow: 1, paddingTop: 1 });
    const main = new BoxRenderable(r, { flexDirection: "column", flexGrow: 1 });
    this.colhead = new TextRenderable(r, { height: 1, paddingLeft: 2, content: "" });
    this.list = new ListView<Row>(r, (row, on, w) => this.paint(row, on, w));
    this.list.onChange = () => this.paintDetail();
    main.add(this.colhead);
    main.add(this.list.box);

    this.side = new BoxRenderable(r, { flexDirection: "column", borderColor: C.muted, paddingLeft: 1 });
    this.detailBox = new ScrollBoxRenderable(r, { flexGrow: 1 });
    this.detail = new TextRenderable(r, { content: "", wrapMode: "word", width: "100%" });
    this.detailBox.add(this.detail);
    this.pickBox = new BoxRenderable(r, { flexDirection: "column", flexGrow: 1, visible: false });
    this.pickTitle = new TextRenderable(r, { height: 1, content: "" });
    this.pickInput = new InputRenderable(r, { placeholder: "type to narrow" });
    this.pickInput.on("input", () => this.narrowPick());
    this.pickList = new ListView<string>(r, (tag, on) => [chunk(tag, { attributes: on ? BOLD : 0 })]);
    this.pickBox.add(this.pickTitle);
    this.pickBox.add(this.pickInput);
    this.pickBox.add(this.pickList.box);
    this.side.add(this.detailBox);
    this.side.add(this.pickBox);
    this.side.onSizeChange = () => this.paintDetail(); // the charts are as wide as the pane

    this.body.add(main);
    this.body.add(this.side);
    root.add(this.body);

    this.footer = new Footer(r, "");
    root.add(this.footer.text);

    this.layout(r.width);
    r.on("resize", (w: number) => {
      this.layout(w);
      this.paintTitle();
    });
    r.keyInput.on("keypress", (k: KeyEvent) => this.key(k));
    this.refresh();
  }

  layout(width: number) {
    const wide = width >= WIDE;
    this.body.flexDirection = wide ? "row" : "column";
    this.side.width = wide ? "45%" : "100%";
    this.side.height = wide ? "100%" : "50%";
    this.side.border = wide ? ["left"] : ["top"];
  }

  // ── data → list ────────────────────────────────────────────────────────────

  rows(): Row[] {
    const d = this.d;
    const p = this.period;
    const q = this.filter.toLowerCase();
    const match = (...s: string[]) => !q || s.some((x) => x.toLowerCase().includes(q));
    const sparkFrom = end(p) - SPARK;
    if (this.view === "budget") {
      const tags = [...this.sum.out, ...this.sum.in].filter((r) => match(r.tag));
      this.scaleMax = Math.max(1, ...this.sum.out.map((r) => r.proj ?? r.total), ...this.sum.in.map((r) => r.total));
      return tags.map((r) => ({ kind: "tag", r, spark: monthly(d, sparkFrom, end(p), { tag: r.tag, dir: r.dir }) }));
    }
    if (this.view === "trends") {
      const ms = months(d, this.today).filter((m) => match(ym(m.m)));
      const max = Math.max(1, ...ms.map((m) => m.out));
      return ms.map((m) => ({ kind: "month", m, max }));
    }
    const pool = this.facet.all ? d.txs : d.txs.filter((t) => contains(p, t.m));
    const faceted = pool.filter((t) =>
      (this.facet.tag == null || t.tag === this.facet.tag) && (this.facet.counterparty == null || t.counterparty === this.facet.counterparty));
    if (this.view === "tx") {
      const txs = faceted.filter((t) => match(t.counterparty, t.tag, t.description, t.merchant, t.account, t.date, cents(t.amount)));
      txs.sort(this.sortBy === "amount" ? (a, b) => a.amount - b.amount : (a, b) => b.date.localeCompare(a.date) || b.id.localeCompare(a.id));
      return txs.map((t) => ({ kind: "tx", t }));
    }
    const ps = parties(faceted).filter((x) => match(x.name, x.tag));
    if (this.sortBy === "amount") ps.sort((a, b) => b.count - a.count);
    return ps.map((x) => ({ kind: "party", p: x, spark: monthly(d, sparkFrom, end(p), { counterparty: x.name }).map(Math.abs) }));
  }

  /** Recompute and redraw; keeps the cursor on the same item when it is still there. */
  refresh(keep?: string) {
    this.sum = summarize(this.d, this.period, this.today);
    const rows = this.rows();
    const id = keep ?? (this.list.current ? this.rowId(this.list.current) : undefined);
    const at = id ? rows.findIndex((x) => this.rowId(x) === id) : -1;
    this.list.empty = this.view === "budget" ? "○ nothing spent in this period" : "○ nothing here";
    this.list.set(rows, Math.max(0, at));
    this.paintTitle();
    this.paintColhead();
    this.footer.setLegend(this.legend());
  }

  rowId(x: Row): string {
    if (x.kind === "tag") return `tag:${x.r.dir}:${x.r.tag}`;
    if (x.kind === "month") return `m:${x.m.m}`;
    if (x.kind === "tx") return `tx:${x.t.id}`;
    return `p:${x.p.name}`;
  }

  paint(x: Row, on: boolean, w: number): TextChunk[] {
    if (x.kind === "tag") return paintTag(x, on, w, this.scaleMax);
    if (x.kind === "month") return paintMonth(x, on, w);
    if (x.kind === "tx") return paintTx(x.t, on, w);
    return paintParty(x, on, w);
  }

  // ── chrome ─────────────────────────────────────────────────────────────────

  paintTitle() {
    const s = this.sum;
    const span = { 1: "month", 3: "quarter", 12: "year" }[this.period.n];
    const left: TextChunk[] = [
      chunk("asn ", { fg: C.accent, attributes: BOLD }),
      chunk("‹ ", { fg: C.muted }),
      chunk(label(this.period), { attributes: BOLD }),
      chunk(" ›", { fg: C.muted }),
      chunk(`  ${span}${s.elapsed ? ` · day ${s.elapsed} of ${s.days}` : ""}`, { fg: C.muted }),
    ];
    const net = s.gin - s.gout;
    const right: TextChunk[] = [
      chunk("in ", { fg: C.muted }), chunk(eur(s.gin), { fg: C.positive, attributes: BOLD }),
      chunk("  out ", { fg: C.muted }), chunk(eur(s.gout), { attributes: BOLD }),
      chunk("  net ", { fg: C.muted }), chunk((net >= 0 ? "+" : "") + eur(net), { fg: net >= 0 ? C.positive : C.negative, attributes: BOLD }),
      ...(s.gin > 0 ? [chunk(`  saved ${pct(net / s.gin)}`, { fg: C.muted })] : []),
      ...(s.elapsed ? [chunk(`  → out ${eur((s.gout * s.days) / s.elapsed)}`, { fg: C.muted })] : []),
    ];
    const used = [...left, ...right].reduce((a, c) => a + c.text.length, 0);
    const gap = Math.max(2, this.r.width - 2 - used);
    this.title.content = styled(...left, chunk(" ".repeat(gap)), ...right);

    const tabs: TextChunk[] = [];
    VIEWS.forEach((v, i) => {
      const on = v === this.view;
      tabs.push(chunk(`${i + 1} `, { fg: C.muted }), chunk(VIEW_NAME[v], { fg: on ? C.accent : C.muted, attributes: on ? BOLD : 0 }), chunk("   "));
    });
    const crumbs: string[] = [];
    if (this.facet.tag) crumbs.push(`tag ${this.facet.tag}`);
    if (this.facet.counterparty) crumbs.push(plain(this.facet.counterparty));
    if (this.facet.all && this.view !== "budget" && this.view !== "trends") crumbs.push("all time");
    if (this.filter) crumbs.push(`/${this.filter}`);
    const notes = [
      s.untagged ? `${s.untagged} untagged` : "",
      s.pending ? `${s.pending} pending` : "",
    ].filter(Boolean);
    tabs.push(chunk(crumbs.length ? "· " + crumbs.join(" · ") : "", { fg: C.accent }));
    if (this.syncing) tabs.push(chunk((crumbs.length ? "   " : "") + "syncing…", { fg: C.muted }));
    if (notes.length) tabs.push(chunk((crumbs.length || this.syncing ? "   " : "") + notes.join(" · "), { fg: C.warning }));
    this.tabs.content = styled(...tabs);
  }

  paintColhead() {
    const h = (s: string, w: number, right = false) => chunk(pad(s, w, right) + " ", { fg: C.muted, attributes: BOLD });
    const cs: Record<View, TextChunk[]> = {
      budget: [h("TAG", NAME - 1), h("SPENT", NUM, true), h("PROJECTED", NUM, true), h("PLAN", NUM, true), h(" vs plan  · ~ = 12-mo avg", 26)],
      trends: [h("MONTH", 7), h("OUT", NUM, true), h("IN", NUM, true), h("NET", NUM, true)],
      tx: [h("DATE", 10), h("AMOUNT", 11, true), h("TAG", 15), h("COUNTERPARTY", 20)],
      parties: [h("COUNTERPARTY", 30), h("", 0)],
    };
    this.colhead.content = styled(...cs[this.view]);
  }

  legend(): string {
    const common = "←→ period · p span · / filter · 1-4 view · q quit";
    return {
      budget: `enter transactions · b budget · ${common}`,
      trends: `enter that month · ${common}`,
      tx: `t retag · c counterparty · a all time · s sort · ${common}`,
      parties: `enter transactions · t retag · a all time · s sort · ${common}`,
    }[this.view];
  }

  // ── detail pane ────────────────────────────────────────────────────────────

  get paneWidth() {
    return Math.max(20, this.side.width - 3);
  }

  /** A monthly column chart over as many months as fit, ending at the period's end. */
  history(values: (from: number, to: number) => number[], height: number, mark: (m: number) => boolean, planPerMonth: number | null): TextChunk[] {
    const w = this.paneWidth;
    const colWidth = w >= 24 * 3 ? 2 : 1;
    const n = Math.min(36, Math.floor(w / (colWidth + 1)));
    const to = Math.max(end(this.period), mi(this.today) + 1 > end(this.period) ? end(this.period) : end(this.period));
    const from = to - n;
    const vals = values(from, to);
    const cols: Column[] = vals.map((v, i) => {
      const m = from + i;
      const name = monthName(m);
      return { value: v, label: m % 12 === 0 && colWidth === 2 ? String(Math.floor(m / 12)).slice(2) : name.slice(0, colWidth), ink: mark(m) ? C.accent : C.muted, mark: m % 12 === 0 };
    });
    const max = Math.max(...vals, planPerMonth ?? 0);
    const lines = columns(cols, height, colWidth, planPerMonth);
    const out: TextChunk[] = [chunk(`max ${eur(max)} / month${planPerMonth ? ` · ╌ plan ${eur(planPerMonth)}` : ""}\n`, { fg: C.muted })];
    for (const l of lines) out.push(...l, nl);
    return out;
  }

  paintDetail() {
    if (this.mode === "pick" || this.mode === "budget") return;
    const x = this.list.current;
    const out: TextChunk[] = [];
    if (!x) {
      this.detail.content = "";
      return;
    }
    const d = this.d;
    const p = this.period;
    if (x.kind === "tag") {
      const r = x.r;
      const pl = plan(r);
      const vs = vsPlan(r);
      out.push(...line(chunk(r.tag, { attributes: BOLD }), chunk(`  ${label(p)}`, { fg: C.muted })));
      out.push(...kv(r.dir === "in" ? "received" : "spent", `${eur(r.total)} in ${r.count} transaction${r.count === 1 ? "" : "s"}`));
      if (r.proj != null) out.push(...kv("projected", `${eur(r.proj)} by the period's end`));
      if (r.budget != null) out.push(...kv("budget", `${eur(r.budget)} (${eur(r.budget / p.n)} a month)`));
      if (r.avg != null) out.push(...kv("12-mo avg", `${eur(r.avg)} over ${this.sum.window} months`));
      if (vs != null && r.dir === "out") out.push(...kv("vs plan", [chunk(pct(vs) + (vs > 1.1 ? " ▲" : ""), { fg: vsInk(vs), attributes: BOLD }), chunk(pl?.kind === "avg" ? "  of the 12-month average" : "  of budget", { fg: C.muted })]));
      out.push(nl);
      out.push(...this.history((a, b) => monthly(d, a, b, { tag: r.tag, dir: r.dir }), 7, (m) => contains(p, m), pl ? pl.value / p.n : null));
      const txs = this.sum.inPeriod.filter((t) => t.tag === r.tag);
      const top = parties(txs).slice(0, 8);
      if (top.length) {
        out.push(nl, ...head("TOP COUNTERPARTIES"));
        const most = Math.max(...top.map((t) => Math.abs(t.total)));
        for (const t of top) out.push(...line(chunk(pad(plain(t.name), 26)), chunk(pad(eur(Math.abs(t.total)), NUM, true), { attributes: BOLD }), chunk(" " + bar(Math.abs(t.total) / most, 12), { fg: C.accent }), chunk(`  ${t.count}×`, { fg: C.muted })));
      }
      if (txs.length) {
        out.push(nl, ...head("LATEST"));
        for (const t of txs.slice(-8).reverse()) out.push(...line(chunk(t.date + " ", { fg: C.muted }), chunk(pad(cents(t.amount), 10, true) + " "), chunk(plain(t.counterparty))));
      }
    } else if (x.kind === "month") {
      const m = x.m.m;
      const net = x.m.in - x.m.out;
      out.push(...line(chunk(`${monthName(m)} ${Math.floor(m / 12)}`, { attributes: BOLD })));
      out.push(...kv("out", eur(x.m.out)), ...kv("in", eur(x.m.in)));
      out.push(...kv("net", [chunk((net >= 0 ? "+" : "") + eur(net), { fg: net >= 0 ? C.positive : C.negative, attributes: BOLD })]));
      out.push(nl, ...this.historyAround(m));
      const byTag = new Map<string, number>();
      for (const t of d.txs) if (t.m === m && t.tag !== OWN && !INCOME.includes(t.tag)) byTag.set(t.tag, (byTag.get(t.tag) ?? 0) - t.amount);
      const tags = [...byTag.entries()].filter(([, v]) => v > 0).sort((a, b) => b[1] - a[1]);
      if (tags.length) {
        out.push(nl, ...head("BY TAG"));
        const most = tags[0]![1];
        for (const [t, v] of tags) out.push(...line(chunk(pad(t, 16)), chunk(pad(eur(v), NUM, true), { attributes: BOLD }), chunk(" " + bar(v / most, Math.max(6, this.paneWidth - 28)), { fg: C.accent })));
      }
    } else if (x.kind === "tx") {
      const t = x.t;
      out.push(...line(chunk(plain(t.counterparty), { attributes: BOLD })));
      out.push(...kv("amount", [chunk(`${cents(t.amount)} ${t.currency}`, { fg: t.amount > 0 ? C.positive : undefined, attributes: BOLD })]));
      out.push(...kv("date", t.date + (t.pending ? "  pending" : "")));
      out.push(...kv("tag", [chunk(t.tag, { fg: t.tag === UNTAGGED ? C.warning : undefined })]));
      out.push(...kv("account", t.account));
      if (t.merchant && t.merchant !== t.counterparty) out.push(...kv("merchant", plain(t.merchant)));
      if (t.description && t.description !== t.merchant) out.push(...kv("description", plain(t.description)));
      out.push(...kv("id", t.id));
      out.push(nl, ...this.partyHistory(t.counterparty, t.m));
    } else {
      out.push(...line(chunk(plain(x.p.name), { attributes: BOLD })));
      out.push(...kv("tag", [chunk(x.p.tag, { fg: x.p.tag === UNTAGGED ? C.warning : undefined })]));
      out.push(...kv(this.facet.all ? "all time" : label(p), `${eur(x.p.total)} in ${x.p.count} transaction${x.p.count === 1 ? "" : "s"}`));
      out.push(...kv("last", x.p.last));
      out.push(nl, ...this.partyHistory(x.p.name, -1));
      const txs = d.txs.filter((t) => t.counterparty === x.p.name).slice(-10).reverse();
      out.push(nl, ...head("LATEST"));
      for (const t of txs) out.push(...line(chunk(t.date + " ", { fg: C.muted }), chunk(pad(cents(t.amount), 10, true)), chunk("  " + t.tag, { fg: C.muted })));
    }
    this.detail.content = styled(...out);
    this.detailBox.scrollTop = 0;
  }

  historyAround(m: number): TextChunk[] {
    return this.history((a, b) => monthly(this.d, a, b, { dir: "out" }), 6, (x) => x === m, null);
  }

  partyHistory(name: string, markMonth: number): TextChunk[] {
    const all = this.d.txs.filter((t) => t.counterparty === name);
    const total = all.reduce((a, t) => a - t.amount, 0);
    return [
      ...kv("all time", `${eur(total)} in ${all.length} · since ${all[0]?.date ?? "—"}`),
      ...this.history((a, b) => monthly(this.d, a, b, { counterparty: name }).map(Math.abs), 4, (m) => m === markMonth || (markMonth < 0 && contains(this.period, m)), null),
    ];
  }

  // ── pickers ────────────────────────────────────────────────────────────────

  pickFor: string | null = null;

  openPick(mode: "pick" | "budget", target: string, title: string, value = "") {
    this.mode = mode;
    this.pickFor = target;
    this.detailBox.visible = false;
    this.pickBox.visible = true;
    this.pickList.box.visible = mode === "pick";
    this.pickTitle.content = styled(chunk(title, { fg: C.accent, attributes: BOLD }));
    this.pickInput.value = value;
    this.pickInput.placeholder = mode === "pick" ? "type to narrow, enter to tag" : "EUR a month, empty removes it";
    this.pickInput.focus();
    if (mode === "pick") this.narrowPick();
    this.footer.setLegend(mode === "pick" ? "↑↓ choose · enter tag · esc cancel" : "enter save · esc cancel");
  }

  narrowPick() {
    if (this.mode !== "pick") return;
    const q = this.pickInput.value.trim().toLowerCase();
    const tags = this.d.tags.filter((t) => t !== OWN && t !== UNTAGGED);
    const starts = tags.filter((t) => t.startsWith(q));
    const rest = tags.filter((t) => !t.startsWith(q) && t.includes(q));
    this.pickList.set([...starts, ...rest]);
  }

  closePick() {
    this.mode = "list";
    this.pickFor = null;
    this.pickInput.blur();
    this.pickBox.visible = false;
    this.detailBox.visible = true;
    this.footer.setLegend(this.legend());
    this.paintDetail();
  }

  commitPick() {
    const target = this.pickFor;
    if (target == null) return this.closePick();
    if (this.mode === "pick") {
      const tag = this.pickList.current;
      if (!tag) return;
      let n: number;
      try {
        n = retag(this.d, target, tag);
      } catch (err) {
        if (!(err instanceof Busy)) throw err;
        return this.footer.flash(err.message, "error");
      }
      this.closePick();
      this.refresh();
      this.footer.flash(`${plain(target)} → ${tag} · ${n} transaction${n === 1 ? "" : "s"} retagged`);
    } else {
      const v = this.pickInput.value.trim().replace(/[€\s,]/g, "");
      if (v && !/^\d+(\.\d+)?$/.test(v)) return this.footer.flash("a number of euros a month, or empty", "error");
      setBudget(this.d, target, v ? +v : null);
      this.closePick();
      this.refresh();
      this.footer.flash(v ? `${target}: budget ${eur(+v)} a month` : `${target}: budget removed`);
    }
  }

  // ── navigation ─────────────────────────────────────────────────────────────

  go(view: View, facet: Facet = {}, push = true) {
    if (push) this.stack.push({ view: this.view, facet: this.facet, cursor: this.list.cursor, filter: this.filter });
    this.view = view;
    this.facet = facet;
    this.setFilter("");
    this.sortBy = "date";
    this.refresh(view === "trends" ? `m:${this.period.start}` : "");
  }

  back(): boolean {
    const f = this.stack.pop();
    if (!f) return false;
    this.view = f.view;
    this.facet = f.facet;
    this.setFilter(f.filter);
    this.refresh("");
    this.list.select(f.cursor);
    return true;
  }

  setFilter(s: string) {
    this.filter = s;
    this.filterInput.value = s;
    this.filterBar.visible = !!s || this.mode === "filter";
  }

  setPeriod(p: Period) {
    this.period = p;
    this.refresh();
  }

  counterpartyOf(x: Row | undefined): string | null {
    if (!x) return null;
    if (x.kind === "tx") return x.t.tag === OWN ? null : x.t.counterparty;
    if (x.kind === "party") return x.p.name;
    return null;
  }

  async openNote() {
    const file = join(NOTES, `${label(this.period).replace(/^(\d{4}) (Q\d)$/, "$1 $2")} Budget.md`);
    const name = this.period.n === 3 ? `${label(this.period)} Budget.md` : `${reportArg(this.period)} Budget.md`;
    const path = existsSync(file) ? file : join(NOTES, name);
    if (!existsSync(path)) return this.footer.flash(`no note for ${label(this.period)}; asn report -o writes this and last month and quarter`, "error");
    try {
      await capture(["open", `obsidian://open?path=${encodeURIComponent(path)}`]);
      this.footer.flash(`opened ${name}`);
    } catch (err) {
      this.footer.flash(`open failed · ${(err as Error).message}`, "error");
    }
  }

  syncing = false;

  /**
   * `asn sync && asn tag` behind the screen; the list reloads when it lands. Its stderr goes to a
   * file, not a pipe, so quitting mid-sync leaves it to finish rather than die on a closed pipe.
   */
  async sync() {
    if (this.syncing) return this.footer.flash("already syncing");
    this.syncing = true;
    this.paintTitle();
    const log = join(tmpdir(), `asn-ui-sync-${process.pid}.log`);
    const before = this.d.txs.length;
    let code = 0;
    let failed = "";
    for (const step of ["sync", "tag"]) {
      const p = Bun.spawn([ASN, step], { stdin: "ignore", stdout: "ignore", stderr: Bun.file(log) });
      code = await p.exited;
      if (code !== 0) {
        failed = step;
        break;
      }
    }
    let why = "";
    try {
      why = readFileSync(log, "utf8").trim().split("\n").pop() ?? "";
      rmSync(log, { force: true });
    } catch {}
    this.syncing = false;
    if (code === 75) return this.paintTitle(), this.footer.flash("another asn is syncing (the timer?); R reloads once it is done", "error");
    if (failed) return this.paintTitle(), this.footer.flash(`asn ${failed} failed · ${why || `exit ${code}`}`, "error");
    if (!this.reload(true)) return;
    const n = this.d.txs.length - before;
    this.footer.flash(n > 0 ? `synced · ${n} new transaction${n === 1 ? "" : "s"}` : "synced · nothing new");
  }

  reload(quiet = false): boolean {
    try {
      this.d = load();
      this.refresh();
      if (!quiet) this.footer.flash(`${this.d.txs.length} transactions`);
      return true;
    } catch (err) {
      this.paintTitle();
      this.footer.flash((err as Error).message, "error");
      return false;
    }
  }

  key(k: KeyEvent) {
    const ch = k.sequence ?? "";
    if (this.mode === "pick" || this.mode === "budget") {
      if (k.name === "escape") this.closePick();
      else if (isEnter(k)) this.commitPick();
      else if (this.mode === "pick" && this.pickList.key(k)) {}
      else return;
      return void k.preventDefault();
    }
    if (this.mode === "filter") {
      if (k.name === "escape") {
        this.mode = "list";
        this.filterInput.blur();
        this.setFilter("");
        this.refresh();
      } else if (isEnter(k)) {
        this.mode = "list";
        this.filterInput.blur();
        this.setFilter(this.filter);
      } else if (this.list.key(k)) {}
      else return;
      return void k.preventDefault();
    }

    const x = this.list.current;
    if (this.list.key(k, true)) {
      // moved
    } else if (k.name === "q" && !k.shift) this.quit();
    else if (k.name === "escape") {
      if (this.filter) {
        this.setFilter("");
        this.refresh();
      } else if (!this.back()) this.quit();
    } else if (ch >= "1" && ch <= "4" && ch.length === 1) this.go(VIEWS[+ch - 1]!, {}, false), (this.stack = []);
    else if (k.name === "tab") {
      const i = VIEWS.indexOf(this.view);
      this.stack = [];
      this.go(VIEWS[(i + (k.shift ? VIEWS.length - 1 : 1)) % VIEWS.length]!, {}, false);
    } else if (k.name === "left" || (k.name === "h" && !k.ctrl)) this.setPeriod(shift(this.period, -1));
    else if (k.name === "right" || (k.name === "l" && !k.ctrl)) this.setPeriod(shift(this.period, 1));
    else if (k.name === "p" && !k.ctrl) {
      const next = ({ 1: 3, 3: 12, 12: 1 } as const)[this.period.n] as Span;
      this.setPeriod(align(this.period.start, next));
    } else if (ch === ".") this.setPeriod(align(mi(this.today), this.period.n));
    else if (ch === "/") {
      this.mode = "filter";
      this.filterBar.visible = true;
      this.filterInput.focus();
    } else if (isEnter(k) && x) {
      if (x.kind === "tag") this.go("tx", { tag: x.r.tag });
      else if (x.kind === "month") {
        this.period = { start: x.m.m, n: 1 };
        this.go("budget");
      } else if (x.kind === "party") this.go("tx", { counterparty: x.p.name, all: this.facet.all });
      else this.go("tx", { counterparty: x.t.counterparty, all: true });
    } else if (k.name === "c" && x?.kind === "tx") this.go("tx", { counterparty: x.t.counterparty, all: true });
    else if (k.name === "t" && x) {
      const cp = this.counterpartyOf(x);
      if (!cp) return void this.footer.flash(x.kind === "tx" && x.t.tag === OWN ? "an own-account transfer: set it in overrides.json" : "retag works on a transaction or counterparty", "error");
      this.openPick("pick", cp, `tag ${fit(plain(cp), 40)} as`);
    } else if (k.name === "b" && x?.kind === "tag" && x.r.dir === "out") {
      const cur = this.d.budget[x.r.tag];
      this.openPick("budget", x.r.tag, `monthly budget for ${x.r.tag}`, cur != null ? String(cur) : "");
    } else if (k.name === "a" && (this.view === "tx" || this.view === "parties")) {
      this.facet = { ...this.facet, all: !this.facet.all };
      this.refresh();
    } else if (k.name === "s" && !k.shift && (this.view === "tx" || this.view === "parties")) {
      this.sortBy = this.sortBy === "date" ? "amount" : "date";
      this.refresh();
      this.footer.flash(this.view === "tx" ? `by ${this.sortBy === "date" ? "date" : "amount, largest out first"}` : `by ${this.sortBy === "date" ? "total" : "count"}`);
    } else if (k.name === "s" && k.shift) void this.sync();
    else if (k.name === "r" && k.shift) this.reload();
    else if (k.name === "n" && !k.ctrl) void this.openNote();
    else return;
    k.preventDefault();
  }
}

// ── plain output ─────────────────────────────────────────────────────────────

function printTable(s: Summary) {
  process.stdout.on("error", () => process.exit(0)); // a closed pipe (| head) is not an error
  const rows = [["TAG", "SPENT", "PROJECTED", "PLAN", "VS PLAN"]];
  for (const r of s.out) {
    const pl = plan(r);
    const vs = vsPlan(r);
    rows.push([r.tag, eur(r.total), r.proj != null ? eur(r.proj) : "", pl ? eur(pl.value) + (pl.kind === "avg" ? "~" : "") : "", vs != null ? pct(vs) : ""]);
  }
  for (const r of s.in) rows.push([`+ ${r.tag}`, eur(r.total), "", r.avg != null ? eur(r.avg) + "~" : "", ""]);
  const w = rows[0]!.map((_, i) => Math.max(...rows.map((r) => r[i]!.length)));
  process.stdout.write(`${label(s.period)}  in ${eur(s.gin)}  out ${eur(s.gout)}  net ${eur(s.gin - s.gout)}\n\n`);
  for (const r of rows) process.stdout.write(r.map((c, i) => (i === 0 ? c.padEnd(w[i]!) : c.padStart(w[i]!))).join("  ") + "\n");
}

// ── main ─────────────────────────────────────────────────────────────────────

function die(msg: string, code = 1): never {
  process.stderr.write(`ERR ${msg}\n`);
  process.exit(code);
}

function parsePeriod(s: string | undefined, today: string): Period {
  if (!s) return align(mi(today), 1);
  let m: RegExpMatchArray | null;
  if ((m = s.match(/^(\d{4})-(\d{2})$/))) return { start: +m[1]! * 12 + +m[2]! - 1, n: 1 };
  if ((m = s.match(/^(\d{4})-?Q([1-4])$/i))) return { start: +m[1]! * 12 + (+m[2]! - 1) * 3, n: 3 };
  if ((m = s.match(/^(\d{4})$/))) return { start: +m[1]! * 12, n: 12 };
  die(`period must look like 2026-11, 2026-Q4 or 2026, not ${s}`, 2);
}

async function main() {
  let a;
  try {
    a = parseArgs({ allowPositionals: true, options: { print: { type: "boolean" }, "no-sync": { type: "boolean" }, help: { type: "boolean", short: "h" } } });
  } catch (err) {
    die(`${(err as Error).message}\n\n${HELP}`, 2);
  }
  if (a.values.help) return void process.stdout.write(HELP);
  const today = localToday();
  const period = parsePeriod(a.positionals[0], today);
  let d: Data;
  try {
    d = load();
  } catch (err) {
    die((err as Error).message);
  }
  if (a.values.print || !process.stdin.isTTY || !process.stdout.isTTY) return printTable(summarize(d, period, today));

  const r = await createCliRenderer({ exitOnCtrlC: false, useMouse: true, screenMode: "alternate-screen" });
  let quit!: () => void;
  const done = new Promise<void>((res) => (quit = res));
  r.keyInput.on("keypress", (k: KeyEvent) => {
    if (k.ctrl && k.name === "c") quit();
  });
  const app = new App(r, d, period, quit);
  if (!a.values["no-sync"] && Date.now() - taggedAt() > FRESH_MIN * 60_000) void app.sync();
  await done;
  await teardown(r);
  process.exit(0);
}

main().catch((err) => die(err instanceof Error ? err.message : String(err)));
