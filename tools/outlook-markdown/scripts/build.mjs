// Build dist/: bundle the task pane, copy static files, and stamp ADDIN_BASE_URL into the manifest.
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { build } from "esbuild";

const base = (
  process.env.ADDIN_BASE_URL || "https://outlook-markdown.maurice-frank.workers.dev"
).replace(/\/$/, "");
const out = "dist";

rmSync(out, { recursive: true, force: true });
mkdirSync(`${out}/icons`, { recursive: true });

await build({
  entryPoints: ["src/taskpane.js"],
  bundle: true,
  minify: true,
  format: "esm",
  target: "es2020",
  outfile: `${out}/taskpane.js`,
});

for (const file of ["manifest.xml", "index.html", "taskpane.html", "style.css"]) {
  writeFileSync(`${out}/${file}`, readFileSync(`src/${file}`, "utf8").replaceAll("__BASE__", base));
}
for (const size of [16, 32, 64, 80, 128]) {
  cpSync(`icons/icon-${size}.png`, `${out}/icons/icon-${size}.png`);
}
console.log(`dist/ built for ${base}`);
