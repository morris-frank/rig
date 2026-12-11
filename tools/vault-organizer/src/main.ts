#!/usr/bin/env bun
/**
 * vault-organizer: organize Bitwarden or Vaultwarden items from a catalog you review before sharing.
 *
 * A linear tool on purpose: the comparison tables are printed into the scrollback and every
 * question (ask.*, and the local checklist) is drawn under them, so what you decide on stays on
 * screen and the run leaves a transcript of each answer. See README.md and AGENTS.md.
 */
import { existsSync } from "node:fs";
import { EXIT, cli, die, run, say } from "tui-kit";
import { OrganizerError, catalog, connect, guide, runPlan } from "./organizer";

const HELP = `vault-organizer: organize Bitwarden or Vaultwarden items from a catalog you review before sharing

Usage: vault-organizer guide
       vault-organizer --state DIR catalog [--include-labels] [--include-hosts]
       vault-organizer --state DIR review PLAN
       vault-organizer --state DIR apply PLAN

  guide                walk through catalog export and local plan approval (needs a terminal)
  catalog              create a catalog and a private ID map in DIR, which must not exist yet
  review PLAN          print the changes PLAN proposes; writes nothing
  apply PLAN           print them, then approve and write them step by step (needs a terminal)

  --state DIR          private per-catalog directory outside agent access (mode 0700)
  --include-labels     catalog: include item and folder names
  --include-hosts      catalog: include HTTP(S) hostnames
  -h, --help           this help

  vault-organizer guide
  vault-organizer --state ~/.local/share/vault-organizer/catalog-0a1b2c review vault-plan.json

catalog, review and apply read BITWARDENCLI_APPDATA_DIR (an absolute path to an isolated bw
profile) and BW_SESSION (from \`bw unlock --raw\`). guide sets both up and locks the profile
again when it ends. Names, moves and folders are approved in bulk; every username, URL and
Trash change is approved one at a time, and only y approves.

Keys
  ↑ ↓ (j k)    move                           1-9     pick that option
  enter        pick, or continue              space   toggle keep / trash (duplicate copies)
  y            approve a change (any other key skips it)
  esc          cancel the question (duplicate copies: keep all)
  ^c           quit, from anywhere (the guide locks the profile on the way out)
`;

const COMMANDS = ["catalog", "guide", "review", "apply"];

function usage(msg: string): never {
  say.err(msg);
  process.stderr.write("\n" + HELP);
  process.exit(EXIT.usage);
}

async function main() {
  const { values: o, positionals: args } = cli(
    HELP,
    {
      state: { type: "string" },
      "include-labels": { type: "boolean" },
      "include-hosts": { type: "boolean" },
    },
    { positionals: true },
  );
  const [command, ...rest] = args;
  if (!command) usage("a command is required: catalog, guide, review or apply");
  if (!COMMANDS.includes(command)) usage(`unknown command ${command}`);
  const wantsPlan = command === "review" || command === "apply";
  if (wantsPlan && rest.length !== 1) usage(`${command} takes one PLAN file`);
  if (!wantsPlan && rest.length) usage(`unexpected argument ${rest[0]}`);
  if (command !== "catalog" && (o["include-labels"] || o["include-hosts"])) usage("--include-labels and --include-hosts only apply to catalog");
  if (command !== "guide" && o.state === undefined) usage("--state is required for catalog, review, and apply");
  if (!Bun.which("bw")) die("the Bitwarden CLI (bw) is not installed", EXIT.missing, "brew install bitwarden-cli");

  try {
    if ((command === "guide" || command === "apply") && !process.stdin.isTTY)
      throw new OrganizerError("This command requires an interactive private terminal.");
    if (command === "guide") return await guide();
    const state = o.state!;
    if (command === "catalog") {
      if (existsSync(state)) throw new OrganizerError("Choose a fresh state directory for each catalog.");
      return await catalog(state, await connect(), !!o["include-labels"], !!o["include-hosts"]);
    }
    return await runPlan(state, rest[0]!, command === "apply");
  } catch (err) {
    if (err instanceof OrganizerError) die(err.message);
    die("Operation stopped. Check the files, CLI session, and vault state locally.");
  }
}

run(main);
