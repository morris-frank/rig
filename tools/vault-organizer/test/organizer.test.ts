import { afterEach, describe, expect, test } from "bun:test";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { OrganizerError, apply, catalog, io, loadPlan, reviewLogin, type Prepared, type Private } from "../src/organizer";

const real = { ...io };
afterEach(() => Object.assign(io, real));

/** answers handed out in order, like unittest.mock's side_effect */
const script = <T>(answers: T[]) => {
  const queue = [...answers];
  return async () => {
    if (!queue.length) throw new Error("unexpected question");
    return queue.shift()!;
  };
};

/** a fake bw that records every call and answers each with the next scripted reply (or `always`) */
function fakeBw(replies: unknown[], always?: unknown) {
  const calls: string[][] = [];
  io.bw = async (args: string[]) => {
    calls.push(args);
    return replies.length ? replies.shift() : always;
  };
  return calls;
}

function captureOut() {
  const lines: string[] = [];
  io.print = (line = "") => void lines.push(line);
  io.note = (line) => void lines.push(line);
  return () => lines.join("\n");
}

const tmp = () => mkdtempSync(join(tmpdir(), "vault-organizer-test-"));

describe("vault-organizer", () => {
  test("catalog allowlists fields and keeps the id mapping private", async () => {
    const item = {
      id: "real-item-id",
      type: 1,
      revisionDate: "version",
      name: "Example Login",
      folderId: "folder-id",
      notes: "private-note",
      login: {
        username: "private-user",
        password: "private-value",
        uris: [{ uri: "https://url-user:private-token@example.invalid/reset?token=private-query" }],
      },
    };
    const folders = [{ id: "folder-id", name: "Example Folder" }];
    const shared = { ...item, organizationId: "org-id" };
    const root = tmp();
    try {
      for (const [labels, hosts] of [[false, false], [true, true]] as const) {
        const state = join(root, String(labels));
        fakeBw([folders, [item, shared]]);
        captureOut();
        await catalog(state, ["server", "user"], labels, hosts);
        const pub = readFileSync(join(state, "catalog.json"), "utf8");
        const rows = JSON.parse(pub).items;
        expect(rows).toHaveLength(1);
        const row = rows[0];
        const expected: Record<string, unknown> = { id: row.id, type: 1, has_username: true, url_count: 1 };
        if (labels) Object.assign(expected, { name: "Example Login", folder: "Example Folder", hosts: ["example.invalid"] });
        expect(row).toEqual(expected);
        expect(pub).not.toContain("real-item-id");
        expect(JSON.parse(readFileSync(join(state, "private.json"), "utf8")).entries[row.id]).toEqual(["real-item-id", "version"]);
      }
    } finally {
      rmSync(root, { recursive: true });
    }
  });

  test("plan rejects agent-supplied login values", () => {
    const priv: Private = { account: null, catalog_id: "test", entries: { known: ["real", "version"] } };
    const root = tmp();
    try {
      const path = join(root, "plan.json");
      for (const field of ["username", "uris", "login", "password"]) {
        writeFileSync(path, JSON.stringify({ catalog_id: "test", changes: [{ id: "known", [field]: "value" }] }));
        expect(() => loadPlan(path, priv)).toThrow(/unsupported field/);
      }
      writeFileSync(path, '{"catalog_id": "test", "catalog_id": "test", "changes": []}');
      expect(() => loadPlan(path, priv)).toThrow(OrganizerError);
    } finally {
      rmSync(root, { recursive: true });
    }
  });

  test("url and username changes need individual approval", async () => {
    const login = { username: "current", uris: [{ uri: "https://example.invalid", match: 2 }] };
    const change = { review_username: true, review_urls: true };
    for (const [approval, expected] of [
      [false, {}],
      [true, { username: "new", uris: [{ uri: "https://example.net", match: 3 }] }],
    ] as const) {
      // change username; then the first saved URL → replace; then done
      io.choose = script([1, 2, 1, 0]);
      io.confirm = script([approval, approval]);
      io.input = script(["new", "https://example.net"]);
      captureOut();
      expect(await reviewLogin(login, change)).toEqual(expected);
    }
  });

  test("duplicate trash needs per-item approval and never prints secrets", async () => {
    const items = (
      [
        ["Current", { password: "password-canary", totp: "totp-canary" }],
        ["Old", { password: "password-canary" }],
        ["Uncertain", {}],
      ] as const
    ).map(([name, login]) => ({ id: name, name, type: 1, revisionDate: "1", login }));
    const prepared: Prepared[] = items.map((item) => [{ duplicate_group: "account" }, item, item.name, null, null]);
    for (const [toTrash, answers, deleted] of [
      [[], [], []],
      [[1, 2], [true, false], [["delete", "item", "Old"]]],
      [[0, 1, 2], [true, true, true], ["Current", "Old", "Uncertain"].map((n) => ["delete", "item", n])],
    ] as [number[], boolean[], string[][]][]) {
      const calls = fakeBw([], items);
      const output = captureOut();
      io.keep = script([toTrash]);
      io.confirm = script(answers);
      await apply(prepared, new Map(), false);
      expect(calls.filter((c) => c[0] === "delete")).toEqual(deleted);
      for (const label of ["Matches 1", "Missing", "Differences to check: TOTP"]) expect(output()).toContain(label);
      for (const secret of ["password-canary", "totp-canary"]) expect(output()).not.toContain(secret);
    }
  });
});
