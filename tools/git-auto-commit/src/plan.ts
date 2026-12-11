/**
 * How staged (S), unstaged (U) and new (N) changes map onto commits. A group is a string of
 * bucket letters ("SU"); a plan is the list of groups, one commit each, in order. `present` is
 * the letters that have changes, always in S, U, N order.
 */

export type Strategy = "all" | "two" | "three";
export type Plan = string[];

/** A plan as the GIT_AUTO_COMMIT_PLAN value: pipe-separated groups. */
export const planSig = (plan: Plan) => plan.join("|");
/** GIT_AUTO_COMMIT_PLAN back into groups, as `IFS='|' read -ra` reads it. */
export const parsePlanSig = (sig: string): Plan => {
  const parts = sig.split("\n")[0]!.split("|");
  if (parts.length && parts[parts.length - 1] === "") parts.pop(); // read drops one trailing empty field
  return parts;
};

/** "staged+unstaged+new" for "SUN". */
export function describeGroup(g: string): string {
  const out: string[] = [];
  if (g.includes("S")) out.push("staged");
  if (g.includes("U")) out.push("unstaged");
  if (g.includes("N")) out.push("new");
  return out.join("+");
}

/** The groups for a strategy, dropping empty ones so 2-bucket cases collapse cleanly. */
export function buildPlan(strategy: Strategy, present: string): Plan {
  if (strategy === "all") return [present];
  const has = (b: string) => present.includes(b);
  if (strategy === "two") {
    const g1 = (has("S") ? "S" : "") + (has("U") ? "U" : "");
    return [...(g1 ? [g1] : []), ...(has("N") ? ["N"] : [])];
  }
  return ["S", "U", "N"].filter(has);
}

/** "one commit — staged+new" or "2 commits — staged · new". */
export function planLabel(plan: Plan): string {
  if (plan.length === 1) return `one commit — ${describeGroup(plan[0]!)}`;
  return `${plan.length} commits — ${plan.map(describeGroup).join(" · ")}`;
}

/** The distinct strategies for `present`, in all, two, three order (choose_plan's menu). */
export function planChoices(present: string): { label: string; plan: Plan }[] {
  const seen = new Set<string>();
  const out: { label: string; plan: Plan }[] = [];
  for (const s of ["all", "two", "three"] as const) {
    const plan = buildPlan(s, present);
    const sig = planSig(plan);
    if (seen.has(sig)) continue;
    seen.add(sig);
    out.push({ label: planLabel(plan), plan });
  }
  return out;
}

/** Drop groups none of whose buckets are present (defensive against a stale env plan). */
export const filterPlan = (plan: Plan, present: string): Plan =>
  plan.filter((g) => ["S", "U", "N"].some((b) => g.includes(b) && present.includes(b)));
