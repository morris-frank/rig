/**
 * Where nblm keeps things, the config it reads, and the --setup walk that writes it.
 */
import { chmodSync, existsSync, mkdirSync, readFileSync, renameSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { ask, interactive, say } from "tui-kit";
import { dumps } from "./py";

const expand = (p: string) => (p === "~" ? homedir() : p.startsWith("~/") ? join(homedir(), p.slice(2)) : p);
export { expand };

export const HOME = expand(process.env.NBLM_HOME || "~/.local/share/nblm");
export const CONFIG = join(HOME, "config.toml");
export const OUT = join(HOME, "notebooks");
export const LOG = join(HOME, "nblm.log");
export const LIMITS = join(HOME, "limits.json");
export const PUBLISH = join(OUT, "publish.json");
export const CHROME_DIR = join(homedir(), "Library/Application Support/Google/Chrome");

/** An expected failure: main prints it once and exits 1 (the old sys.exit("…")). */
export class Fatal extends Error {}

export type Chrome = { profile: string; skip: string[] };
export type Enterprise = {
  project: string;
  location: string;
  email?: string; // undefined = active gcloud account
  endpoint?: string; // us|eu|global, default: location
  chrome_profile?: string; // signed in as `email`, for audio; default: the first [[chrome]]
  share: string[]; // readers of every notebook filed in Zotero
};
export type Config = {
  chrome?: Partial<Chrome>[];
  enterprise?: (Partial<Enterprise> & { project?: string })[];
  zotero?: { group?: number | string; key?: string; personal?: boolean };
  publish?: Record<string, string>;
};

export const entLabel = (a: Enterprise) => a.email || "active gcloud account";
export const entBase = (a: Enterprise) => `v1alpha/projects/${a.project}/locations/${a.location}/notebooks`;

const isDir = (p: string) => {
  try {
    return statSync(p).isDirectory();
  } catch {
    return false;
  }
};

/** Why the config cannot be used, or '' when it can. */
export function problem(cfg: Config): string {
  if (!cfg.chrome?.length && !cfg.enterprise?.length) return "no [[chrome]] profile and no [[enterprise]] account";
  const bad = (cfg.chrome ?? []).map((c) => c.profile ?? "Default").filter((p) => !isDir(join(CHROME_DIR, p)));
  if (bad.length) return `no such Chrome profile: ${bad.join(", ")}`;
  if ((cfg.enterprise ?? []).some((e) => !e.project)) return "an [[enterprise]] account has no project";
  return "";
}

let cached: Config | undefined;

/** config.toml, parsed; a missing or broken one starts the setup when a person is at the terminal. */
export async function config(): Promise<Config> {
  if (cached) return cached;
  let cfg: Config = {};
  let why: string;
  if (!existsSync(CONFIG)) why = `no config at ${CONFIG}`;
  else {
    try {
      cfg = Bun.TOML.parse(readFileSync(CONFIG, "utf8")) as Config;
      why = problem(cfg);
    } catch (e) {
      cfg = {};
      why = `${CONFIG} does not parse: ${(e as Error).message}`;
    }
  }
  if (!why) return (cached = cfg);
  if (!process.stdin.isTTY) throw new Fatal(`${why}; run \`nblm --setup\``);
  say.line(`nblm: ${why}.`);
  return (cached = await setup());
}

/** (chrome profiles, enterprise accounts, Zotero group id or null). */
export async function load(): Promise<{ chrome: Chrome[]; ent: Enterprise[]; group: string | null }> {
  const cfg = await config();
  const chrome = (cfg.chrome ?? []).map((c) => ({ profile: c.profile ?? "Default", skip: c.skip ?? [] }));
  const ent = (cfg.enterprise ?? []).map((e) => ({ ...e, project: String(e.project), location: e.location ?? "global", share: [...(e.share ?? [])] }) as Enterprise);
  const g = cfg.zotero?.group;
  return { chrome, ent, group: g ? String(g) : null };
}

// ── --setup ──────────────────────────────────────────────────────────────────

async function q(question: string, initial = ""): Promise<string> {
  const v = await ask.input(question, initial);
  if (v === null) throw new Fatal("setup stopped; nothing written");
  return v.trim() || initial;
}

/** Walk through every config entry, saying where each value comes from, and write config.toml. */
export async function setup(): Promise<Config> {
  if (!interactive()) throw new Fatal("--setup needs a terminal");
  const line = say.line;
  line(`\nSetting up ${CONFIG}. Enter keeps the default; esc stops without writing.\n`);
  let state: Record<string, { name?: string; user_name?: string }> = {};
  try {
    state = JSON.parse(readFileSync(join(CHROME_DIR, "Local State"), "utf8")).profile.info_cache ?? {};
  } catch {}
  const j = JSON.stringify; // a TOML basic string is a JSON string
  const lines = ["# nblm config; `nblm --setup` rewrites it.", ""];
  if (Object.keys(state).length) {
    line("1. Chrome profiles. Every Google account signed in to notebook.google.com in one is synced.");
    const profs = Object.keys(state).sort();
    profs.forEach((p, i) => line(`   ${i + 1}. ${p.padEnd(12)} ${state[p]!.name ?? ""}  ${state[p]!.user_name ?? ""}`));
    for (const n of (await q("Profiles to sync (numbers, comma-separated)", "1")).match(/\d+/g) ?? []) {
      if (+n > 0 && +n <= profs.length) lines.push("[[chrome]]", `profile = ${j(profs[+n - 1])}`, "skip = []", "");
    }
  } else line(`1. Chrome: no profiles under ${CHROME_DIR}; install Chrome and sign in to notebook.google.com.`);
  line("\n2. NotebookLM Enterprise (optional). Needs gcloud signed in as that account (`gcloud auth login`);");
  line("   the project number is on the Cloud console dashboard of the project that runs NotebookLM.");
  const email = await q("Enterprise email (empty = skip)");
  if (email) {
    const project = await q("Project number");
    const loc = await q("Location (global | us | eu)", "global");
    const share = (await q("Readers of notebooks filed in Zotero (emails, comma-separated)")).split(",").map((s) => s.trim()).filter(Boolean);
    lines.push("[[enterprise]]", `email = ${j(email)}`, `project = ${j(project)}`, `location = ${j(loc)}`, `share = ${dumps(share)}`, "");
  }
  line("\n3. Zotero group (optional). The id is the number in zotero.org/groups/<id>/...; the key comes from");
  line("   zotero.org/settings/keys, with write access to that group (empty: $ZOTERO_API_KEY is used).");
  const group = await q("Group id (empty = skip)");
  if (/^\d+$/.test(group)) {
    const key = await q("API key");
    lines.push("[zotero]", `group = ${group}`, ...(key ? [`key = ${j(key)}`] : []), "");
  }
  line("\n4. Podcast (optional, ^s in the TUI): a local mirror of a media bucket, its rclone remote, its public");
  line("   URL, and the URL of the page that renders its podcast/episodes.json.");
  const url = await q("Podcast page URL (empty = skip)");
  if (url) {
    const pub: Record<string, string> = { url, media: await q("Local bucket mirror") };
    pub.remote = await q("rclone remote of the bucket (e.g. B2:media)");
    pub.cdn = await q("Public URL of the bucket");
    pub.site = await q("Local checkout of the site whose `mise run podcast:build` makes the feed");
    pub.title = await q("Podcast title", "Audio overviews");
    pub.author = await q("Author");
    lines.push("[publish]", ...Object.entries(pub).map(([k, v]) => `${k} = ${j(v)}`), "");
  }
  const cfg = Bun.TOML.parse(lines.join("\n")) as Config;
  const why = problem(cfg);
  if (why) throw new Fatal(`not written: ${why}`);
  mkdirSync(HOME, { recursive: true });
  if (existsSync(CONFIG)) renameSync(CONFIG, CONFIG.replace(/\.toml$/, ".toml.bak"));
  writeFileSync(CONFIG, lines.join("\n"));
  chmodSync(CONFIG, 0o600); // may hold the Zotero key
  line(`\nwrote ${CONFIG}\n`);
  return cfg;
}
