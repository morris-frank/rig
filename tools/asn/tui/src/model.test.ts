import { expect, test } from "bun:test";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

// Synthetic data only: asn's rule is no real names or numbers in code, docs or tests.
const dir = mkdtempSync(join(tmpdir(), "asn-ui-"));
process.env.ASN_DATA = dir;
const tx = (id: string, date: string, amount: number, tag: string | null, counterparty: string) =>
  ({ id, date, amount, tag, counterparty, account: "Checking", currency: "EUR" });
writeFileSync(join(dir, "tagged.json"), JSON.stringify([
  tx("1", "2026-01-05", -100, "groceries", "Shop A"),
  tx("2", "2026-02-05", -200, "groceries", "Shop A"),
  tx("3", "2026-03-05", -300, "groceries", "Shop A"),
  tx("4", "2026-03-10", 1000, "income-client", "Client"),
  tx("5", "2026-03-11", -500, "transfer-own", "Me"),
  tx("6", "2026-03-12", -40, null, "Cafe-B!"),
]));
writeFileSync(join(dir, "budget.json"), JSON.stringify({ groceries: 250 }));

const m = await import("./model");

test("summary matches asn report semantics", () => {
  const d = m.load();
  const s = m.summarize(d, { start: m.mi("2026-03-01"), n: 1 }, "2026-03-16");
  expect(s.gin).toBe(1000);
  expect(s.gout).toBe(340); // own transfer excluded, untagged counted
  const g = s.out.find((r) => r.tag === "groceries")!;
  expect(g.avg).toBe(150); // 300 over a 2-month window
  expect(g.budget).toBe(250);
  expect(g.proj).toBeCloseTo((300 * 31) / 16);
  expect(m.vsPlan(g)).toBeCloseTo((300 * 31) / 16 / 250);
  expect(s.untagged).toBe(1);
});

test("a zero budget is no plan", () => {
  expect(m.vsPlan({ tag: "x", dir: "out", total: 5, months: [], budget: 0, avg: 3, proj: null, count: 1 })).toBeNull();
});

test("retag writes the counterparty key and every matching row, never own transfers", () => {
  const d = m.load();
  expect(m.retag(d, "Cafe-B!", "eating-out")).toBe(1);
  expect(JSON.parse(readFileSync(join(dir, "tags.json"), "utf8"))).toEqual({ "cafe b": "eating-out" });
  const rows = JSON.parse(readFileSync(join(dir, "tagged.json"), "utf8"));
  expect(rows.find((r: any) => r.id === "6").tag).toBe("eating-out");
  expect(rows.find((r: any) => r.id === "5").tag).toBe("transfer-own");
});

test("setBudget sets and removes", () => {
  const d = m.load();
  m.setBudget(d, "travel", 80);
  expect(d.budget).toEqual({ groceries: 250, travel: 80 });
  m.setBudget(d, "travel", null);
  expect(JSON.parse(readFileSync(join(dir, "budget.json"), "utf8"))).toEqual({ groceries: 250 });
});

test("retag waits for no one: a live lock is busy, a dead one is taken over", () => {
  const { mkdirSync, rmSync } = require("node:fs");
  const d = m.load();
  mkdirSync(join(dir, ".lock"));
  writeFileSync(join(dir, ".lock", "pid"), String(process.pid));
  expect(() => m.retag(d, "Shop A", "shopping")).toThrow(m.Busy);
  writeFileSync(join(dir, ".lock", "pid"), "999999");
  expect(m.retag(d, "Shop A", "shopping")).toBe(3);
  rmSync(join(dir, ".lock"), { recursive: true, force: true });
});

test("retag writes over tagged.json as it is on disk, keeping rows a sync added since load", () => {
  const d = m.load();
  const rows = JSON.parse(readFileSync(join(dir, "tagged.json"), "utf8"));
  rows.push(tx("7", "2026-03-20", -9, "groceries", "Shop A"));
  writeFileSync(join(dir, "tagged.json"), JSON.stringify(rows));
  expect(m.retag(d, "Shop A", "groceries")).toBe(3); // the three retagged shopping just above; the new row already is
  const after = JSON.parse(readFileSync(join(dir, "tagged.json"), "utf8"));
  expect(after.map((r: any) => r.id)).toContain("7");
});
