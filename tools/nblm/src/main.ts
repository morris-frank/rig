#!/usr/bin/env bun
/**
 * nblm: NotebookLM notebooks from every signed-in account in one place; create one from files.
 */
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import {
  BOLD,
  C,
  EXIT,
  PickerApp,
  ask,
  capture,
  chunk,
  cli,
  copy,
  die,
  fit,
  interactive,
  run,
  say,
  type Action,
  type TextChunk,
} from "tui-kit";
import { CONFIG, Fatal, LIMITS, LOG, OUT, config, expand, setup } from "./config";
import { RuntimeErr, limitLines, parseZoteroRef, shlexSplit } from "./lib";
import {
  background,
  backfill,
  create,
  episodeStem,
  isFiled,
  lastSync,
  notebooks,
  playable,
  preview,
  publish,
  published,
  revoice,
  syncAll,
  toggleMark,
  tuiRows,
  type Notebook,
} from "./nblm";
import { strftime } from "./py";

const HELP = `nblm: NotebookLM notebooks from every signed-in account in one place; sources in, audio overview out

Usage: nblm [PATH ...] [-t TITLE] [-f FOCUS] [-l LANG] [-a ACCOUNT] [-s | -b | -p | --setup | --limits]

  nblm                         the TUI, newest first (piped: a plain table); syncs first when nothing is synced yet
  nblm PATH [PATH ...]         create a notebook from the files (a folder = all its files, a Zotero
                               collection or item link = its PDFs), print its URL and open it
  nblm -s                      sync every account's notebooks, then work the Zotero tag queue: each item
                               (a paper, or one PDF attachment) tagged \`nblm\` gets a notebook and becomes
                               \`nblm:pending\`; a later run files its audio back and tags it \`nblm:done\`;
                               an account at its daily audio limit passes the item to the next one
  nblm -b                      backfill: file the audio of every notebook whose sources are all papers
                               already in one Zotero library, and tag those papers \`nblm:done\`
  nblm -p                      publish the marked notebooks as episode files; the site builds the feed
  nblm --setup                 write the config step by step (also offered when it is missing or broken)
  nblm --limits                each account's audio overviews in the last 24 h and, at its daily limit,
                               when it is expected back (an estimate: 24 h after the hit)

  -t, --title TITLE            title of the new notebook (default: from the source)
  -f, --focus FOCUS            audio overview episode focus
  -l, --lang LANG              audio language (default: en)
  -a, --account EMAIL          who creates it: a signed-in Chrome account or an [[enterprise]] email
                               (default: the first Chrome account); with -s, the only queue account
  -h, --help                   this help

Keys
  enter        play its audio (several: pick one)     ^o / o     open it on the web
  ^z / z       open its paper in Zotero               ^y / y     copy its URL
  ^s / s       mark for the podcast, publish          ^v / v     revoice its audio (cappy)
  ^e / e       edit the published episode's notes     ^n / n     new notebook from a link, file or folder
  ^r / r       sync (as nblm -s)                      type       filter;  esc  keys mode
  ?            all keys (keys mode)                   q / ^c     quit

Background work (sync, publish, revoice, create) keeps running if you quit; its output goes to
nblm.log. ^v speaks <audio>.revoiced.md, so a line cut there stays cut in every later revoicing.

Config: ~/.local/share/nblm/config.toml ($NBLM_HOME overrides the folder):
  [[chrome]]      a Chrome profile; every Google account in its account switcher is synced from
                  notebook.google.com with its cookies; new notebooks are created here (first account,
                  or -a EMAIL) and shared by link
  [[enterprise]]  a gcloud account + project on the NotebookLM Enterprise API (v1alpha, Pre-GA);
                  creates the notebook when -a names its email
  [zotero]        the team Zotero group (key, or $ZOTERO_API_KEY): PATH may be a zotero.org / zotero://
                  collection or item link, and audio overviews are filed back as Audio Recordings;
                  personal = true also works the key owner's own library
  [publish]       page URL, bucket mirror, rclone remote, CDN and site checkout of the podcast
Data: notebooks/<notebook-id>/ + index.json next to the config; nblm.log holds background runs.
`;

// ── the screen ───────────────────────────────────────────────────────────────

const day = (n: Notebook) => strftime("%Y-%m-%d", new Date(n.created * 1000));

function row(n: Notebook, on: boolean, w: number): TextChunk[] {
  const z = n.zotero?.length || isFiled(n);
  const pub = marked.has(n.id);
  return [
    chunk(day(n), { fg: C.muted }),
    chunk(`   ${String(n.sources).padStart(3)}  ♪ ${String(n.audio.length).padStart(2)}  `, { fg: C.muted }),
    chunk(z ? `${isFiled(n) ? "●" : "○"} zot` : "     ", { fg: C.accent }),
    chunk("  "),
    chunk(pub ? " rss" : "     ", { fg: C.warning }),
    chunk("  "),
    chunk(fit(n.title || "(untitled)", w - 40), { attributes: on ? BOLD : 0 }),
  ];
}

let marked = new Set<string>();

const open = (target: string) => capture(["open", target]);

/** A detached nblm run as a footer task: the spinner while it runs, its outcome when it ends. */
function bg(app: PickerApp<Notebook>, label: string, done: string, args: string[], after?: () => unknown) {
  const work = background(...args).then((code) => {
    if (code) throw new Error(`exit ${code}, see nblm.log`);
  });
  void app.task(label, work, done).then(() => after?.());
}

async function play(n: Notebook, app: PickerApp<Notebook>) {
  const opts = playable(n.id);
  if (!opts.length) return app.flash("no audio overview yet", "error");
  let at: number | null = 0;
  if (opts.length > 1) at = await app.choose("play", opts.map(([, t]) => t));
  if (at === null) return;
  await open(opts[at]![0]);
  app.flash(`playing ${opts[at]![1]}`);
}

/** What a `--new` answer names: the paths and links, or why they are not usable. */
function newPaths(line: string): { paths: string[] } | { error: string } {
  let paths: string[];
  try {
    paths = shlexSplit(line.trim()).map((p) => (parseZoteroRef(p) ? p : expand(p)));
  } catch (e) {
    return { error: (e as Error).message };
  }
  const bad = paths.filter((p) => !parseZoteroRef(p) && !existsSync(p));
  return bad.length ? { error: `not a Zotero link or an existing path: ${bad.join(", ")}` } : { paths };
}

/** The `--new` arguments for a title answer: nothing when it is empty. */
const titleArgs = (title: string | null) => (title?.trim() ? ["-t", title.trim()] : []);

/** ^n: ask for sources and a title in the screen, then create in the background and reload. */
async function newNotebook(app: PickerApp<Notebook>) {
  let line = "";
  let paths: string[] = [];
  for (;;) {
    const got = await app.prompt("Zotero link, file or folder (several: space-separated)", line);
    if (!got?.trim()) return;
    line = got;
    const r = newPaths(got);
    if ("paths" in r) {
      paths = r.paths;
      break;
    }
    app.flash(r.error, "error");
  }
  const title = await app.prompt("title (empty = from the source)");
  if (title === null) return;
  bg(app, "creating", "created", [...paths, ...titleArgs(title)], () => app.reload());
}

const actions: Action<Notebook>[] = [
  { keys: ["enter", "p"], label: "play", run: play },
  { keys: ["ctrl+o", "o"], label: "web", run: async (n, app) => (await open(n.url), app.flash("opened on the web")) },
  {
    keys: ["ctrl+z", "z"],
    label: "paper",
    run: async (n, app) => {
      const url = n.zotero?.[0]?.url;
      if (!url) return app.flash("no paper: not built from Zotero", "error");
      await open(url);
      app.flash("opened its paper");
    },
  },
  {
    keys: ["ctrl+s", "s"],
    label: "podcast",
    run: async (n, app) => {
      const on = toggleMark(n.id);
      marked = new Set(published());
      app.list.paint();
      void app.refreshPreview();
      bg(app, "publishing", on ? "marked and published" : "unmarked and published", ["-p"]);
    },
  },
  {
    keys: ["ctrl+e", "e"],
    label: "notes",
    run: async (n, app) => {
      const ep = await episodeStem(n.id);
      if (!ep) return app.flash("not published yet: ^s first", "error");
      await app.outside(["mise", "run", "podcast:note", ep.stem], "podcast:note", ep.site);
    },
  },
  {
    keys: ["ctrl+v", "v"],
    label: "revoice",
    run: (n, app) => {
      if (!n.audio.length) return app.flash("no audio overview to revoice", "error");
      bg(app, "revoicing", "revoiced", ["--revoice", n.id], () => app.refreshPreview());
    },
  },
  { keys: ["ctrl+n", "n"], label: "new", needsItem: false, run: (_n, app) => newNotebook(app) },
  {
    keys: ["ctrl+r", "r"],
    label: "sync",
    needsItem: false,
    run: (_n, app) => bg(app, "syncing", "synced", ["-s"], () => app.reload()),
  },
  { keys: ["ctrl+y", "y"], label: "copy URL", legend: false, run: async (n, app) => (await copy(n.url), app.flash("copied its URL")) },
];

async function tui() {
  await PickerApp.run<Notebook>({
    name: "nblm",
    load: async () => {
      marked = new Set(published());
      return notebooks();
    },
    id: (n) => n.id,
    row,
    filterText: (n) => ({
      text: `${day(n)} ${n.zotero?.length || isFiled(n) ? "zot" : ""} ${marked.has(n.id) ? "rss" : ""} ${n.title ?? ""} ${n.accounts.join(" ")}`,
      primary: n.title ?? "",
    }),
    status: () => [chunk(`synced ${lastSync() || "never"}`, { fg: C.muted })],
    preview: async (n) => preview(n.id),
    previewSize: "50%",
    actions,
    empty: "○ nothing here · ^r syncs",
    help: `Sync, publish, revoice and create run in the background and keep going if you quit;\ntheir output goes to ${LOG}.`,
  });
}

/** Piped: one plain line per notebook, newest first. */
function table() {
  const out = notebooks().map((n) => [day(n), String(n.sources).padStart(3), String(n.audio.length).padStart(2), n.title || "(untitled)", n.url].join("\t"));
  if (out.length) process.stdout.write(out.join("\n") + "\n");
}

// ── the TUI's old entry points, kept as flags ────────────────────────────────

async function playCli(nb: string) {
  const opts = playable(nb);
  let at: number | null = 0;
  if (opts.length > 1) {
    if (!interactive()) die("several audio files; pick one in a terminal", EXIT.usage);
    at = await ask.choose("play", opts.map(([, t]) => t));
  }
  if (opts.length && at !== null) await open(opts[at]![0]);
}

async function noteCli(nb: string) {
  const ep = await episodeStem(nb);
  if (!ep) return say.warn("not published yet: ^s first");
  Bun.spawnSync(["mise", "run", "podcast:note", ep.stem], { cwd: ep.site, stdio: ["inherit", "inherit", "inherit"] });
}

async function newCli() {
  if (!interactive()) die("not a tty; pass the paths: nblm PATH [PATH ...]", EXIT.usage);
  say.line("\nNew notebook: paste a Zotero link, a file or a folder (several: space-separated; empty cancels).");
  for (;;) {
    const line = await ask.input("paths");
    if (!line?.trim()) return;
    const r = newPaths(line);
    if ("error" in r) {
      say.line(`  ${r.error}`);
      continue;
    }
    const title = (await ask.input("Title (empty = from the source)")) ?? "";
    void background(...r.paths, ...titleArgs(title));
    say.line(`creating in the background; progress in ${LOG}`);
    return;
  }
}

// ── main ─────────────────────────────────────────────────────────────────────

run(async () => {
  const { values: v, positionals: paths } = cli(
    HELP,
    {
      title: { type: "string", short: "t" },
      focus: { type: "string", short: "f" },
      lang: { type: "string", short: "l", default: "en" },
      account: { type: "string", short: "a" },
      sync: { type: "boolean", short: "s" },
      backfill: { type: "boolean", short: "b" },
      publish: { type: "boolean", short: "p" },
      setup: { type: "boolean" },
      limits: { type: "boolean" },
      // the old fzf TUI's own calls, kept for scripts and the parity tests
      rows: { type: "boolean" },
      new: { type: "boolean" },
      preview: { type: "string" },
      mark: { type: "string" },
      revoice: { type: "string" },
      play: { type: "string" },
      note: { type: "string" },
    },
    { positionals: true },
  );
  const lang = v.lang ?? "en";
  try {
    if (v.rows) return void process.stdout.write(tuiRows() + "\n");
    if (v.preview) return void process.stdout.write(preview(v.preview));
    if (v.mark) {
      toggleMark(v.mark);
      return void background("-p");
    }
    if (v.revoice) return await revoice(v.revoice);
    if (v.play) return await playCli(v.play);
    if (v.note) return await noteCli(v.note);
    if (v.new) return await newCli();
    if (v.setup) return void (await setup());
    if (v.limits) {
      const lines = limitLines(existsSync(LIMITS) ? JSON.parse(readFileSync(LIMITS, "utf8")) : {});
      return void process.stdout.write((lines.join("\n") || "no audio ledgered yet") + "\n");
    }
    if (v.publish) return await publish();
    if (v.backfill) return await backfill();
    if (paths.length) {
      let url: string;
      try {
        [, , url] = await create(v.account, paths, v.title, v.focus, lang);
      } catch (e) {
        if (e instanceof Fatal || !(e instanceof Error)) throw e;
        throw new Fatal(`create failed: ${e.message}`);
      }
      process.stdout.write(url + "\n");
      await open(url).catch(() => {});
      return;
    }
    if (v.sync || !existsSync(join(OUT, "index.json"))) await syncAll(v.account, v.focus, lang, !!v.sync);
    if (!v.sync) {
      await config(); // a broken config is set up before the TUI, not inside a background ^r
      if (!interactive() || !process.stdout.isTTY) return table();
      await tui();
    }
  } catch (e) {
    if (e instanceof Fatal || e instanceof RuntimeErr) die(e.message);
    throw e;
  }
});
