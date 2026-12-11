import { describe, expect, test } from "bun:test";
import {
  AudioLimit,
  HttpError,
  Throttled,
  freeAt,
  keepUnsynced,
  limitLines,
  match,
  paperTitle,
  patient,
  pickPdf,
  plain,
  rpcError,
  shlexSplit,
  type Library,
  type Row,
  type ZItem,
} from "../src/lib";
import { dumps, repr } from "../src/py";
import { zoteroRef } from "../src/zotero";

describe("keepUnsynced", () => {
  test("keeps rows of accounts that did not sync", () => {
    const old = [
      { id: "a", backend: "web", accounts: ["x@o"] },
      { id: "b", backend: "web", accounts: ["y@o"] },
      { id: "c", backend: "enterprise", accounts: ["y@o"] }, // y's enterprise did not sync
    ] as Row[];
    const index: Record<string, Row> = {};
    keepUnsynced(index, new Set(["web\ty@o"]), old); // y synced and no longer lists b: b was deleted
    expect(Object.keys(index)).toEqual(["a", "c"]);
  });
});

describe("limits", () => {
  const NOW = new Date("2026-12-03T12:00:00Z");
  test("free a day after the hit", () => {
    expect(freeAt({ limited: "2026-12-03T10:00:00+00:00" })).toEqual(new Date("2026-12-04T10:00:00Z"));
    expect(freeAt({})).toBeNull();
  });
  test("lines count the last day and the limit", () => {
    const [a, b] = limitLines({
      "a@x": { started: ["2026-12-02T11:00:00+00:00", "2026-12-03T09:00:00+00:00"], limited: "2026-12-03T10:00:00+00:00" },
      "b@x": { started: [], limited: "2026-12-01T10:00:00+00:00" },
    }, NOW);
    expect(a).toContain(" 1 audio");
    expect(a).toContain("est. free");
    expect(b!.endsWith("available")).toBe(true);
  });
});

describe("patient", () => {
  /** send() raising each code in turn as an HttpError, then returning "ok". */
  const answers = (...codes: number[]) => async () => {
    const c = codes.shift();
    if (c !== undefined) throw new HttpError(c, "https://notebooklm.google.com/x", new Headers(), "");
    return "ok";
  };
  test("retries a 429", async () => expect(await patient(answers(429, 429), [0, 0])).toBe("ok"));
  test("a 429 past the retries is throttled", () => expect(patient(answers(429, 429, 429), [0, 0])).rejects.toBeInstanceOf(Throttled));
  test("other errors are not retried", () => expect(patient(answers(500), [0, 0])).rejects.toBeInstanceOf(HttpError));
});

describe("pickPdf", () => {
  const MB = 1_000_000;
  const att = (key: string, size?: number, ctype = "application/pdf", mode = "imported_file"): ZItem => ({
    key,
    data: { contentType: ctype, linkMode: mode },
    links: size !== undefined ? { enclosure: { length: size } } : {},
  });
  test("pdf over snapshot", () => expect(pickPdf([att("SNAP", 9 * MB, "text/html", "imported_url"), att("PDF", 1 * MB)])!.key).toBe("PDF"));
  test("larger pdf", () => expect(pickPdf([att("PAGE1", 1 * MB), att("FULL", 4 * MB)])!.key).toBe("FULL"));
  test("huge scan loses to smaller full", () => expect(pickPdf([att("SCAN", 120 * MB), att("FULL", 4 * MB)])!.key).toBe("FULL"));
  test("unknown sizes: first", () => expect(pickPdf([att("A"), att("B")])!.key).toBe("A"));
  test("linked file and none", () => {
    expect(pickPdf([att("LINK", 1 * MB, "application/pdf", "linked_file")])).toBeNull();
    expect(pickPdf([])).toBeNull();
  });
});

describe("plain", () => {
  test("bold, em, heading", () => {
    expect(plain("## Summary\n**SmORFinder** finds *small* ORFs in __metagenomes__.")).toBe("Summary\nSmORFinder finds small ORFs in metagenomes.");
  });
  test("keeps bullets, math and snake_case", () => {
    const md = "* one item\n2 * 3 = 6, file_name_here, a*b";
    expect(plain(md)).toBe(md);
  });
});

describe("rpcError", () => {
  const UI = "type.googleapis.com/google.internal.labs.tailwind.orchestration.v1.UserDisplayableError";
  test("daily audio limit", () => {
    const e = rpcError("R7cb6c", [8, null, [[UI, [[null, [[2]]]]]]]);
    expect(e).toBeInstanceOf(AudioLimit);
    expect(e.message).toBe("R7cb6c: daily Audio Overview limit");
  });
  test("other displayable code", () => {
    const e = rpcError("R7cb6c", [8, null, [[UI, [[null, [[7]]]]]]]);
    expect(e).not.toBeInstanceOf(AudioLimit);
    expect(e.message).toBe("R7cb6c: UserDisplayableError 7");
  });
  test("reason", () => {
    const e = rpcError("s0tc2d", [3, null, [["type.googleapis.com/google.rpc.ErrorInfo", ["PERMISSION_DENIED"]]]]);
    expect(e.message).toBe("s0tc2d: PERMISSION_DENIED");
  });
});

describe("zoteroRef", () => {
  const who = async () => ({ userID: 7 });
  test("group link", async () => {
    expect(await zoteroRef("https://www.zotero.org/groups/42/team/collections/ABCD1234", who)).toEqual(["/groups/42", "collections", "ABCD1234"]);
  });
  test("personal links", async () => {
    expect(await zoteroRef("https://www.zotero.org/someone/items/ABCD1234/library", who)).toEqual(["/users/7", "items", "ABCD1234"]);
    expect(await zoteroRef("zotero://select/library/collections/WXYZ9876", who)).toEqual(["/users/7", "collections", "WXYZ9876"]);
  });
  test("not zotero", async () => expect(await zoteroRef("papers/groups/42/items/ABCD1234", who)).toBeNull());
});

describe("match", () => {
  const lib: Library = [{ ABCD1234: {}, WXYZ9876: {} }, { lifeanddeath: "ABCD1234", elife46923v1pdf: "WXYZ9876" }];
  test("key, title, filename", () => {
    expect(match("ABCD1234 · Sokol 2022 · Life.pdf", lib)).toBe("ABCD1234");
    expect(match("Sokol et al. - 2022 - Life and death", lib)).toBe("ABCD1234");
    expect(match("elife-46923-v1.pdf.pdf", lib)).toBe("WXYZ9876");
  });
  test("unknown", () => {
    expect(match("2026-01-15 Bayer meeting.md", lib)).toBeNull();
    expect(match("ZZZZ9999 · gone.pdf", lib)).toBeNull();
  });
});

describe("paperTitle", () => {
  const lib: Library = [{ ABCD1234: { title: "Life and death" }, WXYZ9876: {} }, {}];
  test("one paper", () => expect(paperTitle(["ABCD1234 · Sokol 2022 · Life.pdf"], lib)).toBe("Life and death"));
  test("several, untitled or unknown", () => {
    expect(paperTitle(["ABCD1234 · a.pdf", "WXYZ9876 · b.pdf"], lib)).toBeNull();
    expect(paperTitle(["WXYZ9876 · b.pdf"], lib)).toBeNull();
    expect(paperTitle(["notes.md"], lib)).toBeNull();
  });
});

// the Python formats on disk and on the wire that the port must reproduce byte for byte
describe("python compatibility", () => {
  test("json.dumps separators and ensure_ascii", () => {
    expect(dumps([[["wXbhsf", dumps([null, 1, null, [2]]), null, "generic"]]])).toBe('[[["wXbhsf", "[null, 1, null, [2]]", null, "generic"]]]');
    expect(dumps({ a: ["é", []], b: {} }, { indent: 1 })).toBe('{\n "a": [\n  "\\u00e9",\n  []\n ],\n "b": {}\n}');
    expect(dumps({ a: "é" }, { indent: 2, ascii: false })).toBe('{\n  "a": "é"\n}');
  });
  test("repr", () => expect(repr([8, null, ["it's", true, { k: "v" }]])).toBe(`[8, None, ["it's", True, {'k': 'v'}]]`));
  test("shlex", () => {
    expect(shlexSplit(`~/a "b c" 'd e' f\\ g`)).toEqual(["~/a", "b c", "d e", "f g"]);
    expect(() => shlexSplit(`"open`)).toThrow("No closing quotation");
  });
});
