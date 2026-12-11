/**
 * Off-hours commit timestamp smoothing. A commit made between 00:30 and 07:00 local time is
 * stamped onto a plausible daytime anchor instead of the wall clock. The result is strictly after
 * the parent and outside the night window [22:00, 07:00); a burst that overflows the evening
 * rolls to the next morning, which is a future timestamp, so that commit stays local.
 *
 * Pure: the clock, the parent's epoch and the random source are all arguments. Local time is the
 * process's (TZ), exactly as `date` saw it in the bash version, including its DST quirks:
 * "yesterday" is the local date of today's midnight minus 86400 s, not a calendar step.
 */

/** `rand(n)` is a draw in [0, n): the bash version's `RANDOM % n`. */
export type Rand = (n: number) => number;

/** bash's RANDOM is 0..32767; `RANDOM % n` over it, for the real run. */
export const bashRandom: Rand = (n) => Math.floor(Math.random() * 32768) % n;

const pad2 = (n: number) => String(n).padStart(2, "0");
const local = (epoch: number) => new Date(epoch * 1000);
/** The epoch of local `y-m-d hh:mm:00` (month 1-based), as `date -j -f "%Y-%m-%d %H:%M:%S"` reads it. */
const at = (y: number, m: number, d: number, hh: number, mm = 0) => Math.floor(new Date(y, m - 1, d, hh, mm, 0).getTime() / 1000);
/** Local calendar date of an epoch, as [y, m, d]. */
const ymd = (epoch: number): [number, number, number] => {
  const t = local(epoch);
  return [t.getFullYear(), t.getMonth() + 1, t.getDate()];
};

/** Push an epoch out of [22:00, 07:00) to the next daytime start (07:00 + up to 90 min). */
export function snapOutOfNight(e: number, rand: Rand): number {
  const h = local(e).getHours();
  if (h >= 22) {
    // The next calendar day, not midnight + 86400 s: after a 25-hour fall-back night that lands on
    // the same date, and the bash version snapped back to that morning -- before the parent.
    const [y, m, d] = ymd(e);
    return at(y, m, d + 1, 7) + rand(5401);
  }
  if (h < 7) return at(...ymd(e), 7) + rand(5401);
  return e;
}

/**
 * The smoothed commit epoch, or null when the clock is outside 00:30–07:00 or there is no parent.
 * `now` and `head` are epoch seconds.
 */
export function smoothedCommitEpoch(now: number, head: number | null, rand: Rand): number | null {
  const n = local(now);
  const nowMinutes = n.getHours() * 60 + n.getMinutes();
  if (!(nowMinutes >= 30 && nowMinutes < 420)) return null;
  if (head === null) return null;

  const today = ymd(now);
  const todayEpoch = at(...today, 0);
  const yesterday = ymd(todayEpoch - 86400);
  const prevDay1500 = at(...yesterday, 15);

  let anchor: number;
  if (head >= todayEpoch) {
    // the last commit itself landed after midnight (or in the future): a morning anchor
    const start = at(...today, 7);
    const end = at(...today, 8, 30);
    anchor = start + rand(end - start + 1);
  } else if (head < prevDay1500) {
    const end = at(...yesterday, 17);
    anchor = prevDay1500 + rand(end - prevDay1500 + 1);
  } else {
    anchor = head;
  }

  // 15–70 minutes after the anchor, kept strictly after the parent and off-night
  let smoothed = anchor + 900 + rand(3301);
  if (!(smoothed > head)) smoothed = head + 900 + rand(3301);
  return snapOutOfNight(smoothed, rand);
}

/** `%Y-%m-%dT%H:%M:%S` in local time: what GIT_AUTHOR_DATE / GIT_COMMITTER_DATE get. */
export function localIso(epoch: number): string {
  const t = local(epoch);
  return `${t.getFullYear()}-${pad2(t.getMonth() + 1)}-${pad2(t.getDate())}T${pad2(t.getHours())}:${pad2(t.getMinutes())}:${pad2(t.getSeconds())}`;
}
