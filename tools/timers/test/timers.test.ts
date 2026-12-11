import { afterAll, describe, expect, test } from "bun:test";
import { existsSync, lstatSync, mkdtempSync, readFileSync, readlinkSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

// Everything that writes is pointed at a throwaway HOME before the modules read it.
const HOME = mkdtempSync(join(tmpdir(), "timers-test-"));
process.env.HOME = HOME;
const jobs = await import("../src/jobs");
const py = await import("../src/py");
const { dumpPlist, parseXml } = await import("../src/plist");
// a guard, not a test: nothing below may reach the real ~/Library/LaunchAgents or label cache
if (!jobs.AGENTS.startsWith(HOME) || !jobs.CACHE.startsWith(HOME)) throw new Error("timers paths escaped the test HOME");
afterAll(() => rmSync(HOME, { recursive: true, force: true }));

describe("schedule", () => {
  test("calendar", () => {
    expect(jobs.fmtCal({ Hour: 8, Minute: 5 })).toBe("daily 08:05");
    expect(jobs.fmtCal({ Weekday: 1, Hour: 9 })).toBe("Mon 09:00");
    expect(jobs.fmtCal({ Minute: 30 })).toBe("hourly at :30");
    expect(jobs.fmtCal({ Month: 3, Day: 14, Hour: 6 })).toBe("Mar 14 06:00 (yearly)");
    expect(jobs.fmtCal({})).toBe("every minute");
  });

  test("interval and cron", () => {
    expect(jobs.humanSchedule({ src: "launchd", plist: { StartInterval: 1200 } })).toBe("every 20 min");
    expect(jobs.humanSchedule({ src: "launchd", plist: { StartInterval: 7200 } })).toBe("every 2 h");
    expect(jobs.humanSchedule({ src: "launchd", plist: { StartInterval: 45 } })).toBe("every 45 s");
    expect(jobs.humanSchedule({ src: "cron", spec: "0 8 * * 1-5" })).toBe("cron 0 8 * * 1-5");
    expect(jobs.humanSchedule({ src: "launchd", plist: { WatchPaths: ["/a/inbox/", "/tmp/drop"] } })).toBe("on change of inbox, drop");
  });

  test("ago", () => {
    expect(jobs.ago(30)).toBe("just now");
    expect(jobs.ago(5 * 60 + 9)).toBe("5min ago");
    expect(jobs.ago(3 * 86400)).toBe("3d ago");
  });
});

describe("what a job runs", () => {
  test("claude prompt index", () => {
    expect(jobs.claudePromptIndex(["/x/claude", "-p", "hi", "--y"])).toBe(2);
    expect(jobs.claudePromptIndex(["/x/claude", "-p", "--y", "z", "--", "- hi"])).toBe(5);
    expect(jobs.claudePromptIndex(["/bin/zsh", "-c", "echo"])).toBeNull();
    expect(jobs.claudePromptIndex(["mise", "exec", "--", "/x/claude", "-p", "hi"])).toBe(5);
  });

  test("kind and command", () => {
    const l = (args: string[]) => ({ id: "x", src: "launchd" as const, label: "x", path: "", plist: { ProgramArguments: args }, paused: false, loaded: true, running: false, status: null });
    expect(jobs.kindAndCommand(l(["/bin/bash", "-c", "echo hi"]))).toEqual(["shell script", "echo hi"]);
    expect(jobs.kindAndCommand(l(["/usr/bin/env", "FOO=it's", "a b"]))).toEqual(["command", `/usr/bin/env 'FOO=it'"'"'s' 'a b'`]);
  });

  test("crontab lines", () => {
    const cron = jobs.parseCron(["SHELL=/bin/zsh", "# note", "*/5 * * * *   cd ~/x >> ~/c.log 2>&1", "#paused# 0 8 * * 1-5 say  hi", "@reboot run.sh", "too short", ""]);
    expect(cron.map((j) => [j.id, j.spec, j.cmd, j.paused])).toEqual([
      ["cron:2", "*/5 * * * *", "cd ~/x >> ~/c.log 2>&1", false],
      ["cron:3", "0 8 * * 1-5", "say  hi", true],
      ["cron:4", "@reboot", "run.sh", false],
    ]);
    expect(jobs.logPaths(cron[0]!)).toEqual([`${HOME}/c.log`]);
  });
});

describe("python parity helpers", () => {
  test("shlex", () => {
    expect(py.join(["a", "", "it's", "x y", "--flag=1"])).toBe(`a '' 'it'"'"'s' 'x y' --flag=1`);
    expect(py.split(`a 'b c' "d \\"e\\" \\x" f\\ g`)).toEqual(["a", "b c", 'd "e" \\x', "f g"]);
    expect(() => py.split("a 'b")).toThrow("No closing quotation");
  });

  test("str.split and splitlines", () => {
    expect(py.pysplit("  a  b   c d e   f  g ", 5)).toEqual(["a", "b", "c", "d", "e", "f  g"]);
    expect(py.splitlines("a\r\nb\vc\n\nd\n")).toEqual(["a", "b", "c", "", "d"]);
    expect(py.splitlines("")).toEqual([]);
  });

  test("json.dumps", () => {
    expect(py.dumps({ StartCalendarInterval: [{ Hour: 7, Minute: 30 }], n: new py.Real(1), s: "é\n" })).toBe(
      '{"StartCalendarInterval": [{"Hour": 7, "Minute": 30}], "n": 1.0, "s": "\\u00e9\\n"}',
    );
    expect(py.dumps({ a: "b", c: [] }, 1)).toBe('{\n "a": "b",\n "c": []\n}');
  });
});

describe("plists", () => {
  test("round-trip as plistlib writes them: sorted keys, tabs, escaped text", () => {
    const xml = `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>Label</key><string>x &amp; &lt;y&gt;</string><key>B</key><array><integer>1</integer><real>1.5</real><true/></array><key>E</key><dict/></dict></plist>`;
    expect(dumpPlist(parseXml(xml))).toBe(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
\t<key>B</key>
\t<array>
\t\t<integer>1</integer>
\t\t<real>1.5</real>
\t\t<true/>
\t</array>
\t<key>E</key>
\t<dict/>
\t<key>Label</key>
\t<string>x &amp; &lt;y&gt;</string>
</dict>
</plist>
`);
  });
});

describe("timing from llm", () => {
  test("hoisted keys are nested under launchd", () => {
    const t = jobs.normaliseTiming({ human: "every 20 min", StartInterval: 1200, cron: "*/20 * * * *" });
    expect(t.launchd).toEqual({ StartInterval: 1200 });
    expect(jobs.timingReadback(t)).toBe(`→ every 20 min   ({"StartInterval": 1200} · cron */20 * * * *)  Apply?`);
  });

  test("a reply without the fields is refused", () => {
    expect(() => jobs.normaliseTiming({ human: "x" })).toThrow();
  });
});

describe("new job", () => {
  test("written to TIMERS_AGENTS_DIR and linked into LaunchAgents", async () => {
    process.env.TIMERS_AGENTS_DIR = join(HOME, "dotfiles/LaunchAgents");
    process.env.TIMERS_LABEL_PREFIX = "com.test.";
    const timing = { human: "weekdays at 08:00", launchd: { StartCalendarInterval: { Hour: 8, Minute: 0 } }, cron: "0 8 * * 1-5" };
    const label = await jobs.createJob({ kind: "shell command", name: "Weekly Digest!", cwd: "~/work", timing, body: "echo hi" }, { load: false });
    expect(label).toBe("com.test.weekly-digest");
    const src = join(HOME, "dotfiles/LaunchAgents/com.test.weekly-digest.plist");
    const link = join(HOME, "Library/LaunchAgents/com.test.weekly-digest.plist");
    expect(lstatSync(link).isSymbolicLink()).toBe(true);
    expect(readlinkSync(link)).toBe(src);
    const d = parseXml(readFileSync(src, "utf8")) as Record<string, unknown>;
    expect(d.ProgramArguments).toEqual(["/bin/zsh", "-c", "echo hi"]);
    expect(d.WorkingDirectory).toBe(join(HOME, "work"));
    expect(d.StartCalendarInterval).toEqual({ Hour: 8, Minute: 0 });
    expect(d.StandardOutPath).toBe(join(HOME, "Library/Logs/weekly-digest.log"));
    expect(existsSync(src)).toBe(true);
  });

  test("a claude prompt is passed after --", () => {
    const { plist } = jobs.newPlist({ kind: "claude prompt", name: "x", cwd: "", timing: { human: "", launchd: {}, cron: "" }, body: "- do it" });
    const args = plist.ProgramArguments as string[];
    expect(args.slice(-2)).toEqual(["--", "- do it"]);
    expect(jobs.claudePromptIndex(args)).toBe(args.length - 1);
  });
});
