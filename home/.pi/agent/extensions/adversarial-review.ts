/**
 * Adversarial Review Extension
 *
 * Automatically runs an adversarial code review on the staged diff before every
 * `git commit`. Uses a single model per commit (random pick from the pool),
 * escalating to multi-model only when the diff is complex.
 *
 * Triggers:
 *   - `git commit` (tool_call hook) — reviews `git diff --cached`
 *   - `/review` command — manual review of staged or unstaged changes
 *
 * Bypass: include `[no-review]` in the commit message to skip.
 *
 * Complexity tiers:
 *   - simple  (< 100 diff lines, or pure comments/docs/formatting) → 1 random model
 *   - moderate (100–500 diff lines, or touches tests)               → 1 random model
 *   - complex  (> 500 diff lines, or new files, or security-sensitive paths) → all models
 *
 * Models (OpenRouter, via the `llm` CLI, picked at random for single-model runs):
 *   - minimax/minimax-m3
 *   - deepseek/deepseek-v4-pro
 *   - xiaomi/mimo-v2.5-pro
 *   - moonshotai/kimi-k2.7-code
 *
 * Runs alongside gate-check.ts. Both are `tool_call` hooks on `git commit`;
 * they chain — if either blocks, the commit is blocked.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { isToolCallEventType } from "@earendil-works/pi-coding-agent";
import { createHash } from "node:crypto";
import { writeFileSync, unlinkSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";

const MODELS = [
	"openrouter/minimax/minimax-m3",
	"openrouter/deepseek/deepseek-v4-pro",
	"openrouter/xiaomi/mimo-v2.5-pro",
	"openrouter/moonshotai/kimi-k2.7-code",
] as const;

const REVIEW_TIMEOUT_MS = 120_000; // per model
const DIFF_MAX_CHARS = 15_000;
const REVIEW_OUTPUT_MAX = 2_500;
const MAX_REVIEW_CYCLES = 2; // per user prompt (prevents infinite block→fix→reblock)

// Diff-size thresholds (in changed lines: additions + deletions).
const COMPLEX_LINE_THRESHOLD = 500;
const MODERATE_LINE_THRESHOLD = 100;

// Paths that trigger multi-model review regardless of size.
const SECURITY_PATTERNS = [
	/\.env/i,
	/auth/i,
	/token/i,
	/secret/i,
	/credential/i,
	/crypto/i,
	/hash/i,
	/password/i,
	/permission/i,
	/sql/i,
	/inject/i,
];

const REVIEW_PROMPT = `You are an adversarial code reviewer. Review this staged git diff for a commit.
Find: bugs, security issues, edge cases, race conditions, missing error handling, test gaps, design smells, contract violations.
For each finding: file:line, severity (critical/major/minor/nit), what's wrong, suggested fix.
If the diff looks clean, say "No critical or major issues found." and list only minor/nit if any.
Be specific and harsh. Do not praise. Start directly with findings.

Staged diff:
\`\`\`diff
__DIFF__
\`\`\``;

/** Truncate to the last N chars (tail keeps the most relevant context). */
function truncate(s: string, max: number): string {
	const trimmed = s.trimEnd();
	if (trimmed.length <= max) return trimmed;
	return `...(truncated, last ${max} chars)...\n${trimmed.slice(-max)}`;
}

/** Count changed lines (additions + deletions) from a unified diff. */
function countDiffLines(diff: string): number {
	let count = 0;
	for (const line of diff.split("\n")) {
		if (line.startsWith("+") && !line.startsWith("+++")) count++;
		if (line.startsWith("-") && !line.startsWith("---")) count++;
	}
	return count;
}

/** Extract changed file paths from a unified diff. */
function changedFiles(diff: string): string[] {
	const files: string[] = [];
	for (const line of diff.split("\n")) {
		const m = line.match(/^\+\+\+ b\/(.+)$/);
		if (m) files.push(m[1]);
	}
	return files;
}

/** Pick which models to use based on diff complexity. */
function pickModels(diff: string): string[] {
	const lines = countDiffLines(diff);
	const files = changedFiles(diff);
	const hasNewFiles = files.some((f) => !f.includes("/")); // top-level = likely new
	const isSecuritySensitive = files.some((f) => SECURITY_PATTERNS.some((p) => p.test(f)));

	if (lines > COMPLEX_LINE_THRESHOLD || isSecuritySensitive || hasNewFiles) {
		return [...MODELS];
	}
	// Simple or moderate: pick one at random.
	return [MODELS[Math.floor(Math.random() * MODELS.length)]];
}

/** Build the review prompt with the diff inserted. */
function buildPrompt(diff: string): string {
	return REVIEW_PROMPT.replace("__DIFF__", truncate(diff, DIFF_MAX_CHARS));
}

/** Run one model review via the `llm` CLI. */
async function reviewWithModel(
	pi: ExtensionAPI,
	model: string,
	prompt: string,
	signal: AbortSignal | undefined,
): Promise<{ model: string; review: string; error: string | null }> {
	const tmpFile = join(
		tmpdir(),
		`pi-review-${Date.now()}-${Math.random().toString(36).slice(2)}.txt`,
	);
	try {
		writeFileSync(tmpFile, prompt);
		const result = await pi.exec(
			"bash",
			["-c", `llm prompt -m "${model}" --no-stream -n < "${tmpFile}"`],
			{ timeout: REVIEW_TIMEOUT_MS, signal },
		);
		if (result.code !== 0) {
			return {
				model,
				review: "",
				error: (result.stderr || `exit ${result.code}`).slice(0, 150),
			};
		}
		return { model, review: (result.stdout || "(empty)").trim(), error: null };
	} catch (err) {
		return { model, review: "", error: String(err).slice(0, 150) };
	} finally {
		try {
			unlinkSync(tmpFile);
		} catch {
			/* ignore */
		}
	}
}

/**
 * Heuristic: does this review mention critical issues?
 * Matches "critical" but not negations like "no critical issues".
 */
function hasCritical(review: string): boolean {
	if (/no critical/i.test(review)) return false;
	return /critical/i.test(review);
}

/** Short label: strip the openrouter/ prefix. */
function shortName(model: string): string {
	return model.replace("openrouter/", "");
}

/** Run the review pipeline on a diff with the selected models. */
async function runReview(
	pi: ExtensionAPI,
	diff: string,
	signal: AbortSignal | undefined,
): Promise<{
	reviews: { model: string; review: string }[];
	failures: { model: string; error: string }[];
	hasCritical: boolean;
	modelsUsed: string[];
}> {
	const models = pickModels(diff);
	const prompt = buildPrompt(diff);
	const results = await Promise.all(
		models.map((m) => reviewWithModel(pi, m, prompt, signal)),
	);

	const reviews = results
		.filter((r) => r.error === null && r.review)
		.map((r) => ({ model: r.model, review: r.review }));
	const failures = results
		.filter((r) => r.error !== null)
		.map((r) => ({ model: r.model, error: r.error! }));

	return {
		reviews,
		failures,
		hasCritical: reviews.some((r) => hasCritical(r.review)),
		modelsUsed: models,
	};
}

export default function (pi: ExtensionAPI) {
	// Hash of the last diff that was reviewed and passed (skip re-reviewing identical diffs).
	let reviewedHash: string | null = null;
	// Count review-block cycles per user prompt to prevent infinite loops.
	let reviewCycles = 0;

	pi.on("session_start", async () => {
		reviewedHash = null;
		reviewCycles = 0;
	});

	pi.on("before_agent_start", async () => {
		reviewCycles = 0;
	});

	pi.on("tool_call", async (event, ctx) => {
		if (!isToolCallEventType("bash", event)) return;
		const cmd = event.input.command;

		// Only intercept git commit.
		if (!/\bgit\s+commit\b/.test(cmd)) return;

		// Bypass: [no-review] in the commit message.
		if (/\[no-review\]/.test(cmd)) return;

		// Get staged diff (the functional slice about to be committed).
		const diffResult = await pi.exec("git", ["diff", "--cached"], { cwd: ctx.cwd });
		if (diffResult.code !== 0 || !diffResult.stdout?.trim()) return;

		const diff = diffResult.stdout;

		// Skip if this exact diff was already reviewed and passed.
		const hash = createHash("sha256").update(diff).digest("hex").slice(0, 16);
		if (hash === reviewedHash) return;

		// Max review cycles per user prompt.
		if (reviewCycles >= MAX_REVIEW_CYCLES) {
			if (ctx.hasUI) {
				ctx.ui.notify(
					`review: max cycles (${MAX_REVIEW_CYCLES}) reached — add [no-review] to bypass`,
					"warning",
				);
			}
			return;
		}

		reviewCycles++;

		const lines = countDiffLines(diff);
		const files = changedFiles(diff);
		const models = pickModels(diff);
		const tier = models.length > 1 ? "complex" : lines > MODERATE_LINE_THRESHOLD ? "moderate" : "simple";

		if (ctx.hasUI) {
			ctx.ui.setStatus(
				"review",
				`Adversarial review [${tier}, ${models.length} model${models.length > 1 ? "s" : ""}] ...`,
			);
		}

		const { reviews, failures, hasCritical: critical } = await runReview(pi, diff, ctx.signal);

		if (ctx.hasUI) ctx.ui.setStatus("review", "");

		// All models failed — don't block (infrastructure issue, not a code issue).
		if (reviews.length === 0) {
			if (ctx.hasUI) {
				ctx.ui.notify(
					`review skipped (all models failed: ${failures.map((f) => shortName(f.model)).join(", ")})`,
					"warning",
				);
			}
			return;
		}

		// No critical issues — let the commit through.
		if (!critical) {
			reviewedHash = hash;
			if (ctx.hasUI) {
				ctx.ui.notify(
					`✓ Review passed [${tier}] (${reviews.length}/${models.length} ${shortName(reviews[0].model)}${reviews.length > 1 ? "+" : ""}, no critical)`,
					"success",
				);
			}
			return;
		}

		// Critical issues found — block the commit with all reviews.
		const nCritical = reviews.filter((r) => hasCritical(r.review)).length;
		const reportLines: string[] = [
			`Adversarial review [${tier}] found CRITICAL issues (${nCritical}/${reviews.length} model${reviews.length > 1 ? "s" : ""}).`,
			`Fix all critical/major findings below, then retry the commit (or add [no-review] to skip):`,
			"",
		];
		for (const r of reviews) {
			const label = shortName(r.model);
			const flag = hasCritical(r.review) ? " ⚠️ CRITICAL" : "";
			reportLines.push(`=== ${label}${flag} ===`);
			reportLines.push(truncate(r.review, REVIEW_OUTPUT_MAX));
			reportLines.push("");
		}
		if (failures.length > 0) {
			reportLines.push(
				`Failed models: ${failures.map((f) => `${shortName(f.model)} (${f.error})`).join(", ")}`,
			);
		}

		return { block: true, reason: reportLines.join("\n") };
	});

	// Manual trigger: /review
	pi.registerCommand("review", {
		description: "Run an adversarial code review on staged or uncommitted changes",
		handler: async (_args, ctx) => {
			// Try staged first, fall back to unstaged.
			let diffResult = await pi.exec("git", ["diff", "--cached"], { cwd: ctx.cwd });
			if (!diffResult.stdout?.trim()) {
				diffResult = await pi.exec("git", ["diff"], { cwd: ctx.cwd });
			}
			if (!diffResult.stdout?.trim()) {
				ctx.ui.notify("No changes to review", "info");
				return;
			}

			const models = pickModels(diffResult.stdout);
			const tier =
				models.length > 1
					? "complex"
					: countDiffLines(diffResult.stdout) > MODERATE_LINE_THRESHOLD
						? "moderate"
						: "simple";

			if (ctx.hasUI) {
				ctx.ui.setStatus(
					"review",
					`Adversarial review [${tier}, ${models.length} model${models.length > 1 ? "s" : ""}] ...`,
				);
			}

			const { reviews, failures, hasCritical: critical } = await runReview(
				pi,
				diffResult.stdout,
				ctx.signal,
			);

			if (ctx.hasUI) ctx.ui.setStatus("review", "");

			if (reviews.length === 0) {
				ctx.ui.notify(
					`All models failed: ${failures.map((f) => f.error).join("; ")}`,
					"error",
				);
				return;
			}

			for (const r of reviews) {
				const label = shortName(r.model);
				const flag = hasCritical(r.review) ? " ⚠️" : " ✓";
				ctx.ui.notify(`${label}${flag}\n${truncate(r.review, REVIEW_OUTPUT_MAX)}`, "info");
			}
			if (failures.length > 0) {
				ctx.ui.notify(
					`Failed: ${failures.map((f) => `${shortName(f.model)}: ${f.error}`).join("; ")}`,
					"warning",
				);
			}
			if (critical) {
				ctx.ui.notify("⚠️ Critical issues found — see reviews above", "error");
			} else {
				ctx.ui.notify("✓ No critical issues found", "success");
			}
		},
	});
}
