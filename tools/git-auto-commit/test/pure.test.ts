import { describe, expect, test } from "bun:test";
import { buildPlan, filterPlan, parsePlanSig, planChoices, planSig, type Strategy } from "../src/plan";
import { branchNameFromMessage, buildDiffContext, cleanMessage, failedHooks, pickHeader, pluralize, preCommitFixedFiles, preCommitRealFailure, scrubUtf8, shellQuote } from "../src/text";

const fixture = async (name: string) => (await Bun.file(new URL(`fixtures/${name}`, import.meta.url)).text()).trimEnd().split("\n").map((l) => l.split("\t"));
const b64 = (s: string) => Buffer.from(s, "base64").toString("utf8");

// pure-bash.tsv: the bash version's choose_plan menu, build_plan, the GIT_AUTO_COMMIT_PLAN parse
// plus stale-plan filter, branch_name_from_message and pluralize (see the harness in the report).
const pure = await fixture("pure-bash.tsv");
const rowsOf = (kind: string) => pure.filter((r) => r[0] === kind);

describe("plan builder matches the bash version", () => {
  test("choose_plan offers only the distinct strategies, labelled the same", () => {
    for (const present of ["S", "U", "N", "SU", "SN", "UN", "SUN"]) {
      const want = rowsOf("choice").filter((r) => r[1] === present).map((r) => ({ sig: r[2], label: r[3] }));
      expect(planChoices(present).map((c) => ({ sig: planSig(c.plan), label: c.label }))).toEqual(want);
    }
  });

  test("build_plan for every strategy and present set", () => {
    const rows = rowsOf("build");
    expect(rows.length).toBe(21);
    for (const [, present, strategy, sig] of rows) expect(planSig(buildPlan(strategy as Strategy, present!))).toBe(sig!);
  });

  test("GIT_AUTO_COMMIT_PLAN parsing and the stale-plan filter", () => {
    const rows = rowsOf("filter");
    expect(rows.length).toBe(91);
    for (const [, env, present, sig] of rows) expect(planSig(filterPlan(env ? parsePlanSig(env) : [], present!))).toBe(sig ?? "");
  });
});

describe("text helpers match the bash version", () => {
  test("branch names slugged from the message", () => {
    const rows = rowsOf("slug");
    expect(rows.length).toBeGreaterThan(20);
    for (const [, msg, want] of rows) expect(branchNameFromMessage(msg!.replace(/\\n/g, "\n"))).toBe(want ?? "");
  });

  test("pluralize", () => {
    for (const [, n, want] of rowsOf("plural")) expect(pluralize(+n!, "file")).toBe(want!);
  });

  test("message clean-up keeps the last Conventional Commit header", async () => {
    for (const [raw, want] of await fixture("message-bash.tsv")) {
      const msg = cleanMessage(b64(raw!));
      expect(msg ? pickHeader(msg) : msg).toBe(b64(want ?? ""));
    }
  });

  test("shellQuote is bash 3.2's printf %q", async () => {
    for (const [raw, want] of await fixture("quote-bash.tsv")) expect(shellQuote(b64(raw ?? ""))).toBe(want!);
  });
});

describe("diff context", () => {
  const lim = { fileLines: 3, fileBytes: 40, totalBytes: 1000 };
  const d = (s: string) => Buffer.from(s);
  const ctx = (diffs: [string, Buffer][], l = lim) => buildDiffContext(diffs.map((x) => x[0]), (f) => diffs.find((x) => x[0] === f)![1], l);

  test("small diffs pass through, trailing newlines chomped, joined by a blank line", () => {
    expect(ctx([["a", d("x\ny\n\n")], ["b", d("z\n")]]).toString()).toBe("x\ny\n\nz\n\n");
  });

  test("a long file is cut at the line limit with a note", () => {
    expect(ctx([["a", d("1\n2\n3\n4\n")]]).toString()).toBe("1\n2\n3\n... [diff truncated for a: exceeded line limit (3 lines)]\n\n");
  });

  test("a wide file is cut at the byte limit, and both reasons are named", () => {
    const wide = "x".repeat(50) + "\n";
    expect(ctx([["a", d(wide)]]).toString()).toBe("x".repeat(40) + "\n... [diff truncated for a: exceeded size limit (40 bytes)]\n\n");
    expect(ctx([["a", d(wide.repeat(5))]]).toString()).toContain("exceeded line limit (3 lines) and size limit (40 bytes)");
  });

  test("the total budget stops reading files and caps the result", () => {
    const seen: string[] = [];
    const diffOf = (f: string) => (seen.push(f), d("y".repeat(35) + "\n"));
    const out = buildDiffContext(["a", "b", "c", "d"], diffOf, { fileLines: 300, fileBytes: 50000, totalBytes: 60 }).toString();
    expect(seen).toEqual(["a", "b"]);
    expect(out).toBe("y".repeat(35) + "\n\n" + "y".repeat(23) + "\n... [remaining diff content omitted/truncated due to total diff size limit of 60 bytes]\n");
  });
});

describe("scrubUtf8 drops what python's decode('utf-8', 'ignore') drops", () => {
  const cases: [number[], number[]][] = [
    [[0x61, 0xff, 0x62], [0x61, 0x62]],
    [[0xe2, 0x82, 0x41], [0x41]], // truncated 3-byte sequence
    [[0xe2, 0x82, 0xac], [0xe2, 0x82, 0xac]], // €
    [[0xc0, 0xaf], []], // overlong
    [[0xed, 0xa0, 0x80], []], // surrogate
    [[0xf0, 0x9f, 0x98, 0x80, 0xf4, 0x90, 0x80, 0x80], [0xf0, 0x9f, 0x98, 0x80]], // emoji, then > U+10FFFF
    [[0xef, 0xbf, 0xbd], [0xef, 0xbf, 0xbd]], // a real U+FFFD stays
    [[0x80, 0x61], [0x61]],
  ];
  for (const [input, want] of cases)
    test(Buffer.from(input).toString("hex"), () => expect([...scrubUtf8(Buffer.from(input))]).toEqual(want));
});

describe("pre-commit log reading", () => {
  test("failed hook ids, distinct and in order", () => {
    expect(failedHooks("- hook id: ruff\nx\n- hook id: shellcheck\n- hook id:  ruff\n")).toEqual(["ruff", "shellcheck"]);
  });
  test("real failures vs fixes", () => {
    expect(preCommitRealFailure("- exit code: 1")).toBe(true);
    expect(preCommitRealFailure("Found 3 diagnostics")).toBe(true);
    expect(preCommitRealFailure("  error[E501]: x")).toBe(true);
    expect(preCommitRealFailure("Stashed changes conflicted with hook auto-fixes... Rolling back fixes...")).toBe(true);
    expect(preCommitRealFailure("- files were modified by this hook")).toBe(false);
    expect(preCommitFixedFiles("- files were modified by this hook")).toBe(true);
  });
});
