#!/usr/bin/env python3
"""Walk the swarm's cut candidates one keypress at a time, then hand the
accepted ones to a work queue as briefs (decisions.json "submit", default
`cappy backlog add`, one brief on stdin per call).

    ./review.py runs/<stamp>            answer (resumes from answers.json)
    ./review.py runs/<stamp> --submit   skip to the summary and submit screen

Run-specific questions come from runs/<stamp>/decisions.json (see the
skill's SKILL.md and references/decisions.example.json); without it only the per-cut questions are
asked. Answers save after every key. Briefs land in runs/<stamp>/briefs/; submitted
ids are recorded so a second submit never queues a task twice. Stdlib only.
"""
import json, os, re, shutil, subprocess, sys, termios, textwrap, tty
from pathlib import Path

RUN = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else sys.exit(__doc__)
ANS_F, BRIEFS, EXTRA = RUN / "answers.json", RUN / "briefs", RUN / "extra"
# extra/<id>.md replaces a brief whole (or adds a task no candidate names);
# extra/<id>.note adds lines to its "Operator decisions".
A = json.loads(ANS_F.read_text()) if ANS_F.exists() else {}
if (RUN / "extra" / "answers.json").exists():  # decisions made outside the quiz; win over any saved session
    A.update(json.loads((RUN / "extra" / "answers.json").read_text()))

# ---------- data ----------
CANDS = {}
for line in (RUN / "candidates.jsonl").read_text().splitlines():
    if line.strip():
        c = json.loads(line); CANDS[c["id"]] = c
VERD = {}
for f in (RUN / "verify").glob("*.md"):
    t = f.read_text()
    m = re.findall(r"```json\n(.*?)\n```", t, re.S)
    try:
        VERD[f.stem] = json.loads(m[-1])
    except Exception:  # one verifier emitted broken JSON: salvage the fields
        g = lambda k: (re.search(r'"%s"\s*:\s*"([^"]*)' % k, t) or [None, ""])[1]
        VERD[f.stem] = {"verdict": g("verdict"), "note": g("note"), "breaks": [], "safe_loc_removed": 0}

# ---------- decisions asked before the per-cut questions (decisions.json) ----------
DEC = json.loads((RUN / "decisions.json").read_text()) if (RUN / "decisions.json").exists() else {}
REPO_NAME = DEC.get("repo", RUN.parent.parent.name)
SUBMIT = DEC.get("submit", ["cappy", "backlog", "add"])
DONE = DEC.get("done", "Done: merged on the default branch, with the repo's check gate green on the branch rebased onto it.")
USES = [tuple(u) for u in DEC.get("uses", [])]  # (key, label, candidate it protects)
YN = [("y", "yes"), ("n", "no"), ("?", "don't know")]
QUESTIONS = [  # (key, question, options, ask-if)
    (q["key"], q["q"], [tuple(o) for o in q.get("options", YN)],
     (lambda u=q["unless_used"]: u not in A.get("q:use", [])) if q.get("unless_used") else None)
    for q in DEC.get("questions", [])]
GATES = {cid: (r[0], r[1]) for cid, r in DEC.get("gates", {}).items()}  # cid -> (question key, {answer: ask|keep})

def gate(cid):
    """('ask'|'keep'|'hold', reason) for a candidate, from the decisions so far."""
    uses = A.get("q:use", [])
    for k, label, c in USES:
        if c == cid and k in uses:
            return "keep", "you use: " + label
    rules = GATES
    if cid in rules:
        q, m = rules[cid]
        st = m.get(A.get("q:" + q), "hold")
        return st, "decision '%s' = %s" % (q, A.get("q:" + q))
    return "ask", ""

ORDER = sorted(CANDS, key=lambda i: (VERD.get(i, {}).get("verdict") != "confirmed", -int(CANDS[i].get("est_loc_removed") or 0)))

# ---------- terminal ----------
W = lambda: min(shutil.get_terminal_size().columns, 110)
B, D, G, R, Y, C, X = "\033[1m", "\033[2m", "\033[32m", "\033[31m", "\033[33m", "\033[36m", "\033[0m"
if os.environ.get("NO_COLOR"):
    B = D = G = R = Y = C = X = ""

def key():
    fd = sys.stdin.fileno(); old = termios.tcgetattr(fd)
    try:
        tty.setraw(fd); ch = sys.stdin.read(1)
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)
    if ch in ("\x03", "\x04"):
        raise KeyboardInterrupt
    return ch

def save():
    ANS_F.write_text(json.dumps(A, indent=1))

def wrap(s, ind=""):
    return "\n".join(textwrap.wrap(str(s), W(), initial_indent=ind, subsequent_indent=ind)) or ind

def screen(title, progress):
    print("\033[2J\033[H", end="")
    print("%s%s%s  %s%s%s\n" % (B, title, X, D, progress, X))

def ask_choice(title, progress, q, opts, extra=""):
    while True:
        screen(title, progress); print(wrap(q)); print(extra)
        for k, l in opts:
            print("  %s[%s]%s %s" % (C, k, X, l))
        print("\n%s[b] back  [q] save & quit%s" % (D, X))
        k = key()
        if k in dict(opts) or k in "bq":
            return k

def ask_multi(title, progress, q, items, chosen):
    chosen = set(chosen); letters = "abcdefghijklmnoprstuvwxyz"  # no q
    while True:
        screen(title, progress); print(wrap(q) + "\n")
        for i, (k, l, _) in enumerate(items):
            print("  %s[%s]%s %s %s" % (C, letters[i], X, G + "■" + X if k in chosen else "□", l))
        print("\n%stoggle with the letter · [enter] done · [q] save & quit%s" % (D, X))
        ch = key()
        if ch in "\r\n":
            return sorted(chosen)
        if ch == "q":
            return None
        i = letters.find(ch)
        if 0 <= i < len(items):
            chosen ^= {items[i][0]}

# ---------- flow ----------
def steps():
    yield ("use",)
    for q in QUESTIONS:
        yield ("q", q)
    for cid in ORDER:
        yield ("cut", cid)

def run_questions():
    st = list(steps()); i = 0
    while i < len(st):
        s, prog = st[i], "%d/%d" % (i + 1, len(st))
        if s[0] == "use":
            r = ask_multi("Which of these do you use? (they will be kept)", prog, "Unticked items become cut candidates.", USES, A.get("q:use", []))
            if r is None:
                return save()
            A["q:use"] = r
        elif s[0] == "q":
            k, q, opts, cond = s[1]
            if cond and not cond():
                A.pop("q:" + k, None); i += 1; continue
            r = ask_choice("Decision", prog, q, opts)
            if r == "q":
                return save()
            if r == "b":
                i = max(0, i - 1); continue
            A["q:" + k] = r
        else:
            cid = s[1]; c, v = CANDS[cid], VERD.get(cid, {})
            status, why = gate(cid)
            if status != "ask":
                A["cut:" + cid] = status; i += 1; continue
            col = G if v.get("verdict") == "confirmed" else Y
            extra = "\n%s%s%s · %s · ~%s lines · confidence %s · %s reviewers agree\n" % (
                col, v.get("verdict", "unverified"), X, c["action"], v.get("safe_loc_removed") or c.get("est_loc_removed"), c["confidence"], c.get("agreement", 1))
            extra += "\n" + wrap("verifier: " + v.get("note", ""), "  ")
            if c.get("needs"):
                extra += "\n" + wrap("needs: " + c["needs"], "  ")
            extra += "\n" + wrap("paths: " + ", ".join(c.get("paths", [])[:6]), "  ") + "\n"
            r = ask_choice(cid, prog, c["claim"], [("y", "cut it → task"), ("n", "keep"), ("s", "decide later")], extra)
            if r == "q":
                return save()
            if r == "b":
                i = max(0, i - 1)
                while i > 0 and st[i][0] == "cut" and gate(st[i][1])[0] != "ask":
                    i -= 1
                continue
            A["cut:" + cid] = {"y": "cut", "n": "keep", "s": "later"}[r]
        save(); i += 1
    return True

# ---------- briefs ----------
LABEL = lambda k: dict(opt for q in QUESTIONS if q[0] == k for opt in q[2]).get(A.get("q:" + k), "")

def brief(cid):
    if (EXTRA / (cid + ".md")).exists():
        return (EXTRA / (cid + ".md")).read_text()
    c, v = CANDS[cid], VERD.get(cid, {})
    L = ["Repository: " + REPO_NAME, "",
         "Cut `%s` (%s): %s" % (cid, c["action"], c["claim"]), "",
         "Context: a multi-model review of %s looked for code to delete or merge so effort goes to the parts still used. "
         "The operator reviewed the findings and decided to make this cut. Verifier verdict: %s. %s" % (REPO_NAME, v.get("verdict", "unverified"), v.get("note", "")), "",
         "Paths: " + ", ".join(c.get("paths", []))]
    if c.get("evidence"):
        L += ["", "Evidence from the review (re-check on current main):"] + ["- " + e for e in c["evidence"]]
    if v.get("breaks"):
        L += ["", "Keep working / edit alongside (from the verifier):"] + ["- " + b for b in v["breaks"]]
    if c.get("risk"):
        L += ["", "Risk if wrong: " + c["risk"]]
    dec = []
    for note in DEC.get("notes", {}).get(cid, []):  # "{key}" -> label of that question's answer
        dec.append(re.sub(r"\{(\w+)\}", lambda m: LABEL(m.group(1)) or "undecided, raise it", note))
    for k, label, c2 in USES:
        if c2 == cid:
            dec.append("Operator does not use: " + label)
    if cid in GATES:
        dec.append(gate(cid)[1])
    if (EXTRA / (cid + ".note")).exists():
        dec += [l for l in (EXTRA / (cid + ".note")).read_text().splitlines() if l.strip()]
    if dec:
        L += ["", "Operator decisions:"] + ["- " + d for d in dec]
    L += ["", "Before cutting, grep for callers again. If the evidence no longer holds on current main, raise it as a question instead of cutting.",
          DONE]
    return "\n".join(L) + "\n"

def summary():
    cuts = [i for i in ORDER if A.get("cut:" + i) == "cut"]
    cuts += sorted(f.stem for f in EXTRA.glob("*.md") if f.stem not in CANDS) if EXTRA.exists() else []
    done = set(A.get("submitted", []))
    later = [i for i in ORDER if A.get("cut:" + i) in ("later", "hold")]
    loc = sum(int(VERD.get(i, {}).get("safe_loc_removed") or CANDS[i].get("est_loc_removed") or 0) for i in cuts if i in CANDS)
    screen("Summary", "%d cuts · ~%d lines · %d undecided" % (len(cuts), loc, len(later)))
    for i in cuts:
        print("  %s %s" % (G + "✓ queued" + X if i in done else "→", i))
    if later:
        print("\n%sundecided / held: %s%s" % (D, ", ".join(later), X))
    BRIEFS.mkdir(exist_ok=True)
    for i in cuts:
        (BRIEFS / (i + ".md")).write_text(brief(i))
    todo = [i for i in cuts if i not in done]
    print("\nbriefs written to %s" % BRIEFS)
    print("\n%s[s]%s submit %d via %s  %s[r]%s review again  %s[q]%s quit" % (C, X, len(todo), " ".join(SUBMIT), C, X, C, X))
    return todo

def submit(todo):
    if not shutil.which(SUBMIT[0]):
        print(R + SUBMIT[0] + " not on PATH; nothing submitted" + X); return
    for i in todo:
        p = subprocess.run(SUBMIT, input=brief(i), text=True, capture_output=True)
        if p.returncode == 0:
            A.setdefault("submitted", []).append(i); save(); print(G + "queued " + X + i)
        else:
            print(R + "failed " + X + i + ": " + (p.stderr or p.stdout).strip()[:300])
    print("\nsubmitted with: " + " ".join(SUBMIT))

def main():
    try:
        if "--submit" not in sys.argv and not run_questions():
            print("saved to %s; rerun to continue" % ANS_F); return
        while True:
            todo = summary(); k = key()
            if k == "r":
                if not run_questions():
                    return
            elif k == "s" and todo:
                print(); submit(todo); return
            elif k in "q\r":
                return
    except KeyboardInterrupt:
        save(); print("\nsaved to %s" % ANS_F)

main()
