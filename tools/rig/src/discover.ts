/**
 * Discovery: nothing in rig is listed by hand. Every run reads
 *
 *   tool   Formula/*.rb: caption is the formula's desc
 *   bin    bin/<name> executables: caption is the header comment or docstring
 *   zsh    functions and aliases in home/.zshrc and config/shell/*.zsh with a comment directly
 *          above them (or that wrap a commented _helper)
 *
 * A `# rig: once` comment line (in a bin/ header, a formula, or the comment block above a zsh
 * function or its _helper) marks an entry that hands the terminal over for good.
 */
import { accessSync, constants, readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { basename, join } from "node:path";

export type Kind = "tool" | "bin" | "zsh";
export const KINDS: Kind[] = ["tool", "bin", "zsh"];

export type Entry = {
  kind: Kind;
  name: string;
  caption: string;
  source: string; // repo-relative path
  line: number;
  installed: boolean;
  once: boolean;
};

export const entryId = (e: Entry) => `${e.kind}:${e.name}`;

const ONCE = /^\s*#\s*rig:\s*once\s*$/m;
const PREFIX = /^[\w.,-]+\s*(?:—|--|-|:)\s+/;

const read = (p: string) => {
  try {
    return readFileSync(p, "utf8");
  } catch {
    return "";
  }
};

export function cleanCaption(text: string, name: string): string {
  text = text.trim().replace(/^"+|"+$/g, "").trim();
  // with name "" this strips a leading `word:` too, as the Python rig did
  if (text.toLowerCase().startsWith(name.toLowerCase())) text = text.replace(PREFIX, "");
  return text.replace(/\.+$/, "").trim();
}

export function scriptCaption(text: string, name: string): string {
  const lines = text.split("\n").slice(0, 40);
  let inMeta = false;
  for (const raw of lines.slice(1)) {
    const line = raw.trim();
    if (line === "# /// script") {
      inMeta = true;
      continue;
    }
    if (inMeta) {
      inMeta = line !== "# ///";
      continue;
    }
    if (!line || ONCE.test(line)) continue;
    if (line.startsWith('"""') || line.startsWith("'''")) return cleanCaption(line.slice(3).split('"""')[0]!, name);
    if (line.startsWith("/**")) return cleanCaption(line.slice(3).replace(/\*\/.*$/, ""), name);
    if (line.startsWith("#") && !line.startsWith("#!")) return cleanCaption(line.replace(/^#+/, ""), name);
    if (line.startsWith("from __future__") || line.startsWith("import ") || line.startsWith("set -")) continue;
    break;
  }
  return "";
}

const onPath = (name: string) => Bun.which(name) !== null;

export function bins(root: string): Entry[] {
  const dir = join(root, "bin");
  return readdirSync(dir)
    .sort()
    .filter((n) => !n.startsWith(".") && n !== "rig")
    .flatMap((n): Entry[] => {
      const p = join(dir, n);
      try {
        if (!statSync(p).isFile()) return [];
        accessSync(p, constants.X_OK);
      } catch {
        return [];
      }
      const text = read(p);
      return [{ kind: "bin", name: n, caption: scriptCaption(text, n), source: `bin/${n}`, line: 1, installed: onPath(n), once: ONCE.test(text) }];
    });
}

export function tools(root: string): Entry[] {
  const dir = join(root, "Formula");
  if (!existsSync(dir)) return [];
  return readdirSync(dir)
    .filter((n) => n.endsWith(".rb"))
    .sort()
    .map((f): Entry => {
      const text = read(join(dir, f));
      const desc = text.match(/^\s*desc\s+"([^"]*)"/m)?.[1] ?? "";
      let name = basename(f, ".rb");
      let source = `Formula/${f}`;
      // a script installed as-is: bin.install "tools/x/x.sh" => "x"
      const install = text.match(/bin\.install\s+"([^"]+)"(?:\s*=>\s*"([^"]+)")?/);
      if (install) {
        name = install[2] ?? basename(install[1]!);
        if (existsSync(join(root, install[1]!))) source = install[1]!;
      }
      // a Bun tool: (bin/"x").write … tools/x/src/main.ts
      const bunBin = text.match(/\(bin\s*\/\s*"([^"]+)"\)\.write/);
      if (bunBin) name = bunBin[1]!;
      const main = `tools/${name}/src/main.ts`;
      if (!install && existsSync(join(root, main))) source = main;
      return { kind: "tool", name, caption: cleanCaption(desc, name), source, line: 1, installed: onPath(name), once: ONCE.test(text) };
    });
}

const FUNC = /^([A-Za-z_][\w,.-]*)\s*\(\)\s*[{(]/;
const ALIAS = /^alias\s+([^=\s]+)=(['"])(.*?)\2/;
const RULE = /^#\s*[-─=]{3,}/;

export function shellFile(root: string, rel: string): Entry[] {
  const out: Entry[] = [];
  const helpers = new Map<string, [string, number, boolean]>();
  let block: string[] = [];
  let blockStart = 0;
  let once = false;
  read(join(root, rel))
    .split("\n")
    .forEach((raw, i) => {
      const n = i + 1;
      if (raw.startsWith("#") && !raw.startsWith("#!")) {
        if (RULE.test(raw)) {
          block = [];
          once = false; // a section header is not a caption
        } else if (ONCE.test(raw)) once = true;
        else {
          if (!block.length) blockStart = n;
          block.push(raw.replace(/^#+/, "").trim());
        }
        return;
      }
      let caption = block.length ? cleanCaption(block[0]!, "") : "";
      let start = block.length ? blockStart : n;
      let marked = once;
      block = [];
      once = false;
      const func = raw.match(FUNC);
      const alias = raw.match(ALIAS);
      if (func) {
        const name = func[1]!;
        if (name.startsWith("_")) {
          if (caption) helpers.set(name, [caption, start, marked]);
        } else if (caption) out.push({ kind: "zsh", name, caption, source: rel, line: start, installed: true, once: marked });
      } else if (alias) {
        const name = alias[1]!;
        if (!caption) {
          const target = alias[3]!.replace(/^(noglob|command)\s+/, "").split(/\s+/)[0];
          const h = target ? helpers.get(target) : undefined;
          if (h) {
            [caption, start] = [h[0], h[1]];
            marked = marked || h[2];
          }
        }
        if (caption && !name.startsWith("_")) out.push({ kind: "zsh", name, caption, source: rel, line: start, installed: true, once: marked });
      }
    });
  return out;
}

export function shell(root: string): Entry[] {
  const dir = join(root, "config/shell");
  const files = ["home/.zshrc", ...(existsSync(dir) ? readdirSync(dir).filter((f) => f.endsWith(".zsh")).sort().map((f) => `config/shell/${f}`) : [])];
  return files.filter((f) => existsSync(join(root, f))).flatMap((f) => shellFile(root, f));
}

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0); // codepoint order, like Python's sorted

/** Every entry, a tool also shipped in bin/ listed once (as the tool), sorted tool → bin → zsh, then by name. */
export function entries(root: string): Entry[] {
  const seen = new Set<string>();
  return [...tools(root), ...bins(root), ...shell(root)]
    .filter((e) => e.name !== "rig" && !seen.has(e.name) && (seen.add(e.name), true))
    .sort((a, b) => KINDS.indexOf(a.kind) - KINDS.indexOf(b.kind) || cmp(a.name.toLowerCase(), b.name.toLowerCase()));
}

/** Last line of the zsh definition that starts at or after `start`. */
export function shellEnd(text: string, start: number): number {
  const lines = text.split("\n");
  let n = start;
  while (n <= lines.length && lines[n - 1]!.startsWith("#")) n++;
  const head = lines[n - 1] ?? "";
  if (ALIAS.test(head) || /[})]\s*;?\s*$/.test(head)) return n;
  for (let m = n + 1; m <= Math.min(lines.length, n + 120); m++) if (lines[m - 1] === "}" || lines[m - 1] === ")") return m;
  return n;
}
