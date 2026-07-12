/**
 * Gate Check Extension
 *
 * Automatically detects and enforces a project's quality gate (mise, pre-commit,
 * Makefile, package.json) before the agent commits or claims done.
 *
 * Two enforcement points:
 *
 * 1. **Before `git commit`** (tool_call hook): runs the gate first. If it fails,
 *    blocks the commit and returns the output so the agent fixes the issues
 *    before retrying.
 *
 * 2. **At end of agent run** (agent_end hook): if files were modified since the
 *    last gate run, runs the gate. If it fails, injects a message telling the
 *    agent to fix the issues (auto-fix loop, max 3 cycles per user prompt).
 *
 * Gate detection priority:
 *   1. mise.toml containing [tasks.check]  →  mise run check
 *   2. .pre-commit-config.yaml             →  pre-commit run --all-files
 *   3. Makefile with check: (or test:)     →  make check (or make test)
 *   4. package.json with check/test script →  npm run check (or npm test)
 *
 * The extension is a no-op when no gate is detected.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { isToolCallEventType } from "@earendil-works/pi-coding-agent";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";

const MAX_FIX_CYCLES = 3;
const GATE_TIMEOUT_MS = 180_000; // 3 minutes (tests can be slow)
const OUTPUT_MAX_CHARS = 4000;

// Regex for bash commands that likely modify files (so we know to run the gate).
const FILE_MODIFYING =
	/\b(git\s+(commit|add|stash|checkout|merge|rebase|cherry-pick)|sed|awk|echo\s+>|cat\s+>|tee|pip\s+install|uv\s+(add|sync|pip)|npm\s+(install|i|run\s+\w)|cargo\s+(build|install)|make\b|\bcp\b|\bmv\b|\brm\b|\bmkdir\b)/;

/** Detect the quality gate command for a project. Returns null when none found. */
function detectGate(cwd: string): string | null {
	// 1. mise.toml with [tasks.check]
	const miseToml = join(cwd, "mise.toml");
	if (existsSync(miseToml)) {
		try {
			if (readFileSync(miseToml, "utf8").includes("[tasks.check]")) {
				return "mise run check";
			}
		} catch {
			/* ignore read errors */
		}
	}

	// 2. .pre-commit-config.yaml
	if (existsSync(join(cwd, ".pre-commit-config.yaml"))) {
		return "pre-commit run --all-files";
	}

	// 3. Makefile with check: or test:
	const makefile = join(cwd, "Makefile");
	if (existsSync(makefile)) {
		try {
			const content = readFileSync(makefile, "utf8");
			if (/^check:/m.test(content)) return "make check";
			if (/^test:/m.test(content)) return "make test";
		} catch {
			/* ignore */
		}
	}

	// 4. package.json with check/test script
	const pkgJson = join(cwd, "package.json");
	if (existsSync(pkgJson)) {
		try {
			const pkg = JSON.parse(readFileSync(pkgJson, "utf8")) as { scripts?: Record<string, string> };
			const scripts = pkg.scripts ?? {};
			if (scripts.check) return "npm run check";
			if (scripts.test) return "npm test";
		} catch {
			/* ignore */
		}
	}

	return null;
}

/** Truncate gate output to fit in a tool result / user message. */
function truncate(output: string): string {
	const trimmed = output.trimEnd();
	if (trimmed.length <= OUTPUT_MAX_CHARS) return trimmed;
	return `...(truncated, showing last ${OUTPUT_MAX_CHARS} chars)...\n${trimmed.slice(-OUTPUT_MAX_CHARS)}`;
}

export default function (pi: ExtensionAPI) {
	// Track whether files were modified since the last gate run.
	let dirty = false;
	// Count gate-fail cycles per user prompt to prevent infinite loops.
	let fixCycles = 0;
	// Cache the gate command per session (re-detected on session start).
	let gate: string | null = null;
	// Guard: a fix message is queued, don't run the gate again until it's processed.
	let fixQueued = false;

	pi.on("session_start", async (_event, ctx) => {
		gate = detectGate(ctx.cwd);
		dirty = false;
		fixCycles = 0;
		fixQueued = false;
	});

	// Reset the fix-cycle counter when the user sends a new prompt.
	pi.on("before_agent_start", async () => {
		fixCycles = 0;
		fixQueued = false;
	});

	pi.on("tool_call", async (event, ctx) => {
		// --- Track file modifications ---
		if (event.toolName === "write" || event.toolName === "edit") {
			dirty = true;
		}

		if (isToolCallEventType("bash", event)) {
			const cmd = event.input.command;

			// Mark dirty for file-modifying bash commands.
			if (FILE_MODIFYING.test(cmd)) {
				dirty = true;
			}

			// --- Intercept git commit: run the gate first ---
			if (/\bgit\s+commit\b/.test(cmd) && gate) {
				if (ctx.hasUI) ctx.ui.setStatus("gate-check", `Running gate before commit: ${gate}`);

				const result = await pi.exec("bash", ["-c", gate], {
					cwd: ctx.cwd,
					timeout: GATE_TIMEOUT_MS,
				});

				if (ctx.hasUI) ctx.ui.setStatus("gate-check", "");

				if (result.code !== 0) {
					const output = truncate(`${result.stdout ?? ""}\n${result.stderr ?? ""}`);
					return {
						block: true,
						reason:
							`Gate "${gate}" failed (exit ${result.code}). ` +
							`Fix ALL issues below, verify with \`${gate}\`, then retry the commit:\n\n${output}`,
					};
				}
			}
		}
	});

	pi.on("agent_end", async (_event, ctx) => {
		// Only run the gate if files were modified and a gate is defined.
		if (!dirty || !gate) return;
		// Don't run if a fix is already queued (waiting for the agent to process it).
		if (fixQueued) return;

		// Prevent infinite fix loops.
		if (fixCycles >= MAX_FIX_CYCLES) {
			if (ctx.hasUI) {
				ctx.ui.notify(
					`gate-check: max fix cycles (${MAX_FIX_CYCLES}) reached — run \`${gate}\` manually`,
					"warning",
				);
			}
			return;
		}

		fixCycles++;
		dirty = false; // consume the dirty flag; new modifications will re-set it

		if (ctx.hasUI) ctx.ui.setStatus("gate-check", `Running gate: ${gate} ...`);

		const result = await pi.exec("bash", ["-c", gate], {
			cwd: ctx.cwd,
			timeout: GATE_TIMEOUT_MS,
		});

		if (ctx.hasUI) ctx.ui.setStatus("gate-check", "");

		if (result.code === 0) {
			if (ctx.hasUI) ctx.ui.notify(`✓ Gate passed: ${gate}`, "success");
			fixCycles = 0; // reset on success
			return;
		}

		// Gate failed — inject a fix request so the agent continues automatically.
		const output = truncate(`${result.stdout ?? ""}\n${result.stderr ?? ""}`);
		if (ctx.hasUI) {
			ctx.ui.notify(`✗ Gate failed (${fixCycles}/${MAX_FIX_CYCLES}): ${gate}`, "error");
		}

		fixQueued = true;
		pi.sendMessage(
			{
				customType: "gate-check",
				content:
					`The gate \`${gate}\` failed (exit ${result.code}). ` +
					`This is fix attempt ${fixCycles} of ${MAX_FIX_CYCLES}. ` +
					`Fix ALL issues below, then re-run \`${gate}\` to verify before claiming done:\n\n` +
					`\`\`\`\n${output}\n\`\`\``,
				display: true,
			},
			{ triggerTurn: true, deliverAs: "followUp" },
		);
	});
}
