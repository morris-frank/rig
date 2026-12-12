/**
 * The numbers behind the asn screen: what `asn report` computes in jq, over the same files, so the
 * screen and the budget notes agree. Pure functions on loaded data, plus the two writes the
 * screen makes (a counterparty's tag, a tag's budget), both the way `asn` itself stores them.
 */
import { existsSync, mkdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

export const DATA = process.env.ASN_DATA || join(process.env.XDG_DATA_HOME || join(homedir(), ".local/share"), "asn");

/** Counted as money in, not spend; a refund lowers nothing, it is income, as in `asn report`. */
export const INCOME = ["income-client", "income-other", "refund"];
export const OWN = "transfer-own";
export const UNTAGGED = "untagged";

// The tag list `asn tag` offers the model; read from the script when it is on PATH, so the two cannot drift.
const FALLBACK_TAGS =
  "income-client income-other refund transfer-own transfer-people groceries eating-out shopping housing utilities " +
  "telecom insurance health transport travel subscriptions entertainment education donations taxes fees cash other";

export function knownTags(): string[] {
  const asn = Bun.which("asn");
  let text = "";
  try {
    text = asn ? readFileSync(asn, "utf8") : "";
  } catch {}
  const parts = [...text.matchAll(/^TAGS\+?="([^"]*)"/gm)].map((m) => m[1]!);
  return (parts.length ? parts.join(" ") : FALLBACK_TAGS).split(/\s+/).filter(Boolean);
}

// ── months ───────────────────────────────────────────────────────────────────

/** Months since year 0: "2026-12-03" -> 2026 * 12 + 11. */
export const mi = (date: string) => +date.slice(0, 4) * 12 + +date.slice(5, 7) - 1;
export const ym = (m: number) => `${Math.floor(m / 12)}-${String((m % 12) + 1).padStart(2, "0")}`;
export const monthDays = (m: number) => new Date(Math.floor(m / 12), (m % 12) + 1, 0).getDate();
const MONTH = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
export const monthName = (m: number) => MONTH[m % 12]!;

export type Span = 1 | 3 | 12;
export type Period = { start: number; n: Span };

export const align = (m: number, n: Span): Period => ({ start: m - (m % n), n });
export const shift = (p: Period, d: number): Period => ({ start: p.start + d * p.n, n: p.n });
export const end = (p: Period) => p.start + p.n;
export const contains = (p: Period, m: number) => m >= p.start && m < end(p);

export function label(p: Period): string {
  const y = Math.floor(p.start / 12);
  if (p.n === 12) return `${y}`;
  if (p.n === 3) return `${y} Q${(p.start % 12) / 3 + 1}`;
  return ym(p.start);
}

/** The `asn report` period argument and its note name. */
export const reportArg = (p: Period) => (p.n === 3 ? `${Math.floor(p.start / 12)}-Q${(p.start % 12) / 3 + 1}` : ym(p.start));

export function localToday(now = new Date()): string {
  const z = (x: number) => String(x).padStart(2, "0");
  return `${now.getFullYear()}-${z(now.getMonth() + 1)}-${z(now.getDate())}`;
}

// ── data ─────────────────────────────────────────────────────────────────────

export type Raw = Record<string, unknown> & { id: string; date: string; amount: number; tag?: string | null };

export type Tx = {
  raw: Raw; // the stored row, so a retag writes back exactly what was read
  id: string;
  date: string;
  m: number;
  amount: number; // negative is money out
  tag: string;
  counterparty: string;
  account: string;
  merchant: string;
  description: string;
  pending: boolean;
  currency: string;
};

export type Balance = { account: string; amount: number; at: string };

export type Data = {
  txs: Tx[];
  budget: Record<string, number>;
  balances: Balance[]; // latest per account
  tags: string[];
};

const readJson = <T>(file: string, fallback: T): T => {
  try {
    return JSON.parse(readFileSync(join(DATA, file), "utf8")) as T;
  } catch {
    return fallback;
  }
};

export function toTx(r: Raw): Tx {
  return {
    raw: r,
    id: String(r.id),
    date: r.date,
    m: mi(r.date),
    amount: Number(r.amount) || 0,
    tag: r.tag || UNTAGGED,
    counterparty: String(r.counterparty ?? "unknown"),
    account: String(r.account ?? ""),
    merchant: String(r.merchant ?? ""),
    description: String(r.description ?? ""),
    pending: !!r.isPending,
    currency: String(r.currency ?? "EUR"),
  };
}

export function load(): Data {
  if (!existsSync(join(DATA, "tagged.json"))) throw new Error(`no ${join(DATA, "tagged.json")}; run asn sync && asn tag`);
  const raw = readJson<Raw[]>("tagged.json", []);
  const accounts = readJson<{ id: number; name: string }[]>("accounts.json", []);
  const names = new Map(accounts.map((a) => [String(a.id), a.name]));
  const latest = new Map<string, Balance>();
  try {
    for (const line of readFileSync(join(DATA, "balances.jsonl"), "utf8").split("\n")) {
      if (!line.trim()) continue;
      const b = JSON.parse(line);
      const prev = latest.get(String(b.account));
      if (!prev || b.at > prev.at) latest.set(String(b.account), { account: names.get(String(b.account)) ?? String(b.account), amount: b.amount, at: b.at });
    }
  } catch {}
  const txs = raw.map(toTx).sort((a, b) => a.date.localeCompare(b.date) || a.id.localeCompare(b.id));
  const tags = [...new Set([...knownTags(), ...txs.map((t) => t.tag)])];
  return { txs, budget: readJson("budget.json", {}), balances: [...latest.values()], tags };
}

// ── the report, as numbers ───────────────────────────────────────────────────

export type TagRow = {
  tag: string;
  dir: "out" | "in";
  total: number; // spent for out, received for in; positive is the usual direction
  months: number[]; // per month of the period
  budget: number | null; // for the whole period
  avg: number | null; // 12-month average, scaled to the period
  proj: number | null; // linear projection to the period's end, while it runs
  count: number;
};

export type Summary = {
  period: Period;
  days: number;
  elapsed: number | null; // day of the period, while it runs
  out: TagRow[];
  in: TagRow[];
  gin: number;
  gout: number;
  window: number; // months in the 12-month baseline
  inPeriod: Tx[];
  pending: number;
  untagged: number;
  own: number;
};

const spent = (xs: Tx[]) => xs.reduce((a, t) => a - t.amount, 0);

export function summarize(d: Data, p: Period, today: string): Summary {
  const all = d.txs.filter((t) => t.tag !== OWN);
  const first = all.length ? Math.min(...all.map((t) => t.m)) : p.start;
  const tx = all.filter((t) => contains(p, t.m));
  const win = [...Array(12).keys()].map((i) => p.start - 12 + i).filter((m) => m >= first);
  const base = all.filter((t) => t.m >= p.start - 12 && t.m < p.start && t.m >= first);
  const days = [...Array(p.n).keys()].reduce((a, i) => a + monthDays(p.start + i), 0);
  const startDate = `${ym(p.start)}-01`;
  const endDate = `${ym(end(p))}-01`;
  const elapsed = today >= endDate || today < startDate ? null : Math.round((Date.parse(today) - Date.parse(startDate)) / 86400000) + 1;
  const tags = [...new Set([...tx, ...base].map((t) => t.tag).concat(Object.keys(d.budget)))].sort();

  const row = (tag: string, dir: "out" | "in"): TagRow => {
    const sign = dir === "out" ? 1 : -1;
    const r = tx.filter((t) => t.tag === tag);
    const total = sign * spent(r);
    const b = base.filter((t) => t.tag === tag);
    return {
      tag,
      dir,
      total,
      months: [...Array(p.n).keys()].map((i) => sign * spent(r.filter((t) => t.m === p.start + i))),
      budget: dir === "out" && d.budget[tag] != null ? d.budget[tag]! * p.n : null,
      avg: win.length ? ((sign * spent(b)) / win.length) * p.n : null,
      proj: dir === "out" && elapsed ? (total * days) / elapsed : null,
      count: r.length,
    };
  };
  const out = tags
    .filter((t) => !INCOME.includes(t))
    .map((t) => row(t, "out"))
    .filter((r) => r.total !== 0 || r.budget != null || Math.abs(r.avg ?? 0) >= 1)
    .sort((a, b) => b.total - a.total);
  const inRows = INCOME.map((t) => row(t, "in")).filter((r) => r.total !== 0 || (r.avg ?? 0) !== 0);
  return {
    period: p,
    days,
    elapsed,
    out,
    in: inRows,
    gin: inRows.reduce((a, r) => a + r.total, 0),
    gout: out.reduce((a, r) => a + r.total, 0),
    window: win.length,
    inPeriod: tx,
    pending: tx.filter((t) => t.pending).length,
    untagged: tx.filter((t) => t.tag === UNTAGGED).length,
    own: d.txs.filter((t) => t.tag === OWN && contains(p, t.m)).length,
  };
}

/** What a row is measured against: its budget, else its 12-month average; null when neither is positive. */
export function plan(r: TagRow): { value: number; kind: "budget" | "avg" } | null {
  if (r.budget != null && r.budget > 0) return { value: r.budget, kind: "budget" };
  if (r.budget == null && r.avg != null && r.avg > 0) return { value: r.avg, kind: "avg" };
  return null;
}

/** Projected (or final) spend over plan, as `asn report`'s "vs plan". */
export function vsPlan(r: TagRow): number | null {
  const p = plan(r);
  return p ? (r.proj ?? r.total) / p.value : null;
}

/** Money out (or in, for `dir: "in"`) per month from `from` to `to` exclusive, optionally for one tag. */
export function monthly(d: Data, from: number, to: number, opts: { tag?: string; counterparty?: string; dir?: "out" | "in" } = {}): number[] {
  const series = new Array(Math.max(0, to - from)).fill(0);
  const dir = opts.dir ?? "out";
  for (const t of d.txs) {
    if (t.m < from || t.m >= to || t.tag === OWN) continue;
    if (opts.tag != null && t.tag !== opts.tag) continue;
    if (opts.counterparty != null && t.counterparty !== opts.counterparty) continue;
    if (opts.tag == null && opts.counterparty == null && INCOME.includes(t.tag) !== (dir === "in")) continue;
    series[t.m - from] += dir === "out" ? -t.amount : t.amount;
  }
  return series;
}

export type MonthRow = { m: number; out: number; in: number };

export function months(d: Data, today: string): MonthRow[] {
  const ms = d.txs.filter((t) => t.tag !== OWN).map((t) => t.m);
  if (!ms.length) return [];
  const first = Math.min(...ms);
  const last = Math.max(mi(today), Math.max(...ms));
  const out = monthly(d, first, last + 1, { dir: "out" });
  const inn = monthly(d, first, last + 1, { dir: "in" });
  return out.map((o, i) => ({ m: first + i, out: o, in: inn[i]! })).reverse();
}

export type Party = { name: string; total: number; count: number; tag: string; last: string };

/** Counterparties by money out (in counts as negative), largest first. */
export function parties(txs: Tx[]): Party[] {
  const by = new Map<string, Party>();
  for (const t of txs) {
    if (t.tag === OWN) continue;
    const p = by.get(t.counterparty) ?? { name: t.counterparty, total: 0, count: 0, tag: t.tag, last: "" };
    p.total -= t.amount;
    p.count += 1;
    if (t.date >= p.last) {
      p.last = t.date;
      p.tag = t.tag;
    }
    by.set(t.counterparty, p);
  }
  return [...by.values()].sort((a, b) => Math.abs(b.total) - Math.abs(a.total));
}

// ── writes ───────────────────────────────────────────────────────────────────

/** asn's counterparty key: lowercase, anything but a-z collapsed to one space, trimmed. */
export const key = (name: string) => name.toLowerCase().replace(/[^a-z]+/g, " ").trim() || "unknown";

function writeJson(file: string, value: unknown) {
  const path = join(DATA, file);
  writeFileSync(`${path}.tmp`, JSON.stringify(value, null, 2) + "\n", { mode: 0o600 });
  renameSync(`${path}.tmp`, path);
}

const alive = (pid: number) => {
  try {
    process.kill(pid, 0);
    return true;
  } catch (err) {
    return (err as { code?: string }).code === "EPERM";
  }
};

export class Busy extends Error {}

/**
 * Run `fn` holding asn's writer lock: the directory `.lock` with the holder's pid, the same one
 * `asn sync` and `asn tag` take, so a retag never interleaves with a sync's rewrite. A lock whose
 * process is gone is taken over; a live one throws Busy.
 */
export function withLock<T>(fn: () => T): T {
  const dir = join(DATA, ".lock");
  try {
    mkdirSync(dir);
  } catch {
    let pid = "";
    try {
      pid = readFileSync(join(dir, "pid"), "utf8").trim();
    } catch {}
    if (!pid || alive(+pid)) throw new Busy(`asn is syncing or tagging${pid ? ` (pid ${pid})` : ""}; try again when it is done`);
    rmSync(dir, { recursive: true, force: true });
    mkdirSync(dir);
  }
  writeFileSync(join(dir, "pid"), String(process.pid));
  try {
    return fn();
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

/** When `asn tag` last wrote tagged.json, as epoch ms; 0 when it never has. */
export const taggedAt = () => {
  try {
    return statSync(join(DATA, "tagged.json")).mtimeMs;
  } catch {
    return 0;
  }
};

/**
 * Tag every transaction of a counterparty, now and on every later `asn tag`: tags.json maps the
 * counterparty key, tagged.json is updated in place. Own-account transfers are not counterparties.
 * Under the lock, and against tagged.json as it is on disk, not as this screen last loaded it:
 * a sync that finished since must not lose its new rows. Returns how many transactions changed.
 */
export function retag(d: Data, counterparty: string, tag: string): number {
  const k = key(counterparty);
  const n = withLock(() => {
    const tags = readJson<Record<string, string>>("tags.json", {});
    tags[k] = tag;
    const rows = readJson<Raw[]>("tagged.json", []);
    let changed = 0;
    for (const r of rows) {
      if (r.tag === OWN || key(String(r.counterparty ?? "unknown")) !== k) continue;
      if (r.tag !== tag) changed++;
      r.tag = tag;
    }
    writeJson("tags.json", Object.fromEntries(Object.entries(tags).sort(([a], [b]) => a.localeCompare(b))));
    writeJson("tagged.json", rows);
    return changed;
  });
  for (const t of d.txs) {
    if (t.tag === OWN || key(t.counterparty) !== k) continue;
    t.tag = tag;
    t.raw.tag = tag;
  }
  if (!d.tags.includes(tag)) d.tags.push(tag);
  return n;
}

/** A tag's monthly budget in EUR; null removes it, so the tag goes back to its 12-month average. */
export function setBudget(d: Data, tag: string, monthly: number | null) {
  const budget = readJson<Record<string, number>>("budget.json", {});
  if (monthly == null) delete budget[tag];
  else budget[tag] = monthly;
  writeJson("budget.json", budget);
  d.budget = budget;
}
