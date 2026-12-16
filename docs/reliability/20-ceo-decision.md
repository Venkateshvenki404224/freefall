# 20. CEO decision: scope, demo slice and done gate

Date: 2026-12-16. Author: CEO (owner's advocate). Status: DECIDED for the agent team; owner to confirm.
Repo: ~/freefall, branch `local-fixes`, HEAD 87f7be8. Input: `10-requirements.md` (the PM draft),
`research/02-local-models.md`, `research/03-repo-capabilities.md`, `research/04-testing.md`, `input/01..03`.

The "client" here is the owner himself. "Sign" means: after a 15-minute test he keeps the fork as his
daily voice tool instead of going back to 0.2.0 or giving up on it. Nothing is sold.

Code facts I re-checked on HEAD 87f7be8 today: `brain/loop.py:90` (threshold 0.5), `loop.py:1530-1537`
(p None → "unverified", `p < threshold` → keep going), `decide/local.py:236-240` (step_done = 0.5),
`server/session.py:880-887` (instant path calls `b.raw(lines)`, no settle, no check), `safety/gate.py:678-679`,
`brain/loop.py:579-596`, `server/dispatch.py:385-399`, `UI/BuddyModel.swift:307`, `SettingsView.swift:130` (1...10),
`FreefallCore/BrainLaunch.swift:97-101` (session logs and trace on by default), `instant.py:92`, `:104` (`_DOMAIN`),
`Speech.swift:27` (spoken replies off by default), `Speech.swift:89`, `main.swift:48`, `:278`, `BrainLaunch.swift:267`
(brain runs as `python -m freefall.cli serve`). They match the PM's cites.

Machine state seen today: Ollama has only `qwen3-vl:8b` (the Thinking build, research 02 summary 1) and
`x/z-image-turbo`; `~/Library/Logs/Freefall/runs` is empty (the fork was never run by the owner);
`/Applications/Freefall.app` (0.2.0) is installed; nothing listens on 8765 right now.

---

## 1. Positioning

Freefall (owner's fork) is a voice assistant for one developer's Mac that does simple things well and is
honest about the rest: open an app or a site, run a short browser search, answer a question out loud, and stop
when told. When it cannot check that something worked, it says "I didn't check" instead of "done". Every
decision it makes (what it heard, what it planned, what the safety gate said, what the owner answered, what it
spoke and who stopped it) is written to a file on the Mac that the owner or a coding agent can read. It uses
the owner's existing ChatGPT plan to plan, and runs speech-to-text and the "is it done?" check on the Mac where
that is good enough.

**Differentiators we can honestly claim (after the demo slice passes the gate):**
1. It does not claim success it did not check. No checker means "unverified", never "done" (R-VER-01, R-VER-02).
2. Every session can be explained from local files: a header naming each model, one id per step, gate reason,
   confirm answer, speech start and stop with the cause (R-LOG-01..03).
3. Typed text is kept out of logs by default (R-LOG-04).
4. The safety gate is unchanged: hard denies, risky-word confirms, "no answer means no" (R-SAFE-01).
5. Open source (MIT, `LICENSE` in the repo) and runs on the plan the owner already pays for. Skydive needs
   ChatGPT Pro or Business Premium (https://openai.com/index/meet-skydive/, per `input/02-skydive-notes.md`,
   checked 2026-12-16 by the research agent, not by me).
6. Speech-to-text can run on the Mac (`whisper:small`, already in code at `audio/local_speech.py:109`; research 02
   measured RTF 0.112 on this Mac, n=1).

**We cannot claim** speed close to Skydive, talking and listening at once, live video, "fully local", or that the
local checker is accurate. Section 5 lists the exact wording.

Why this order fits the fundamentals the owner asked about: agent benchmarks grade by checking the final state,
not by trusting the agent's own "done" (OSWorld, https://arxiv.org/abs/2404.07972; Anthropic eval guidance,
https://www.anthropic.com/research/demystifying-evals-for-ai-agents). Freefall today trusts a fixed 0.5 when no
checker runs. So the first job is "never trust a non-check", the second is "measure the checker", and only then
"rely on it". The fundamentals note itself (`research/01-fundamentals.md`) is missing on disk; any paper number
from it is UNVERIFIED until R-DOC-02 saves it again.

---

## 2. Scope

### PHASE 1: what makes the owner keep it (the Musts)
Split into the demo slice (evening 1, section 3) and the rest of Phase 1 (evenings 2 and 3).

**Demo slice (evening 1):**
| ID | Why now |
|---|---|
| R-VER-01 | The owner's first complaint. A 0.5 non-answer passes a 0.5 bar (`decide/local.py:240`, `loop.py:1537`). One-line class of fix. |
| R-VER-02 | "It just said it has opened. It's still loading." Instant path skips settle (`session.py:885-887`); `_settle` already exists (`loop.py:1320-1343`). Reuse it. |
| R-BRW-01 | Most browser tasks die on a 10 s pill. Narrow fix at the point the research found (`loop.py:579-596`). |
| R-BRW-02 | The exception must be narrow or it becomes a safety hole (research 03 verification note). Ships with R-BRW-01 or not at all. |
| R-SAFE-01 | Non-negotiable. Proved by unchanged gate tests. |
| R-GATE-01 | "command failed or denied" hides the real cause. Message plus log row only. |
| R-REG-01 | The fork broke `open report.pdf` (`instant.py:92`, `:104`). Small, and it is our own regression. |
| R-LOG-01 | Without a header no log can be read. The CLI already writes one (`cli.py:702`); copy it to the app path. |
| R-LOG-03 | Step id, gate reason, confirm outcome, settle time, done verdict with threshold, instant rows. Needed to grade tasks 1-3. |
| R-LOG-04 | The fork turned full-text logging on by default (`BrainLaunch.swift:97-101`). Must not go into daily use like that. |
| R-LOG-02 | The only honest route to the speech cut-off. Cross-layer (Swift + protocol + Python), so it is near the top of the cut list. |
| R-OPS-01 | "Quit this Freefall completely." Check first; fix only if the check fails. |
| R-OPS-02 | The owner must run the fork build, not 0.2.0. `make app-stable` exists (Makefile:31). |
| R-TST-01 | Every change has a test; both suites green. |
| R-TST-02 (tasks 1-3) | A small grader over the run log, so the 15-minute test ends with pass/fail, not opinions. |
| R-STT-01 (switch only) | Config line plus three spoken commands in the demo. Ten-command check moves to evening 2. |
| R-DOC-02 | Docs only, a research agent in parallel. The owner asked to understand the fundamentals; the file is missing. |

**Rest of Phase 1 (evenings 2-3, after the owner signs the demo):**
| ID | Why after the demo |
|---|---|
| R-TST-03 | 20 labelled screenshots need a careful evening and the owner's 2-minute spot check of the labels. |
| R-VER-03 | Needs `qwen3-vl:8b-instruct` (6.2 GB, https://ollama.com/library/qwen3-vl/tags) pulled with the owner's OK, then measured on R-TST-03. Trust only after M6 and M7. |
| R-SPK-02 then R-SPK-01 | Needs R-LOG-02 in daily use first. Fix only the path the log names. If 20 long replies never cut, close as "not reproduced, logging in place" (assumption A7). |
| R-STT-01 (full) | Ten-command check, including "Freefall" and tool names. |
| R-LOC-01 | Keep the ChatGPT plan planner. Nothing to build; written down so nobody swaps it. |
| R-DOC-01, R-DOC-03 | Already done (`input/02-skydive-notes.md`, `research/03-repo-capabilities.md`). Keep current. |

### PHASE 2 (the Shoulds; one at a time, each after Phase 1 numbers are in)
| ID | One-line reason |
|---|---|
| R-VOX-01, R-VOX-02, R-VOX-03 | "Make it possible": hands-free on the Mac by reusing `EnergyVAD` + `VoicePipeline` (`audio/vad.py`, `audio/voice.py`). Needs Q7 and Q8 answered first. |
| R-LOC-02 | Local planner trial on FixtureApp with `norm1000`. Only switch if it passes; the cloud planner works today. |
| R-STT-02 | Tamil and Tanglish on the owner's own clips. Needs the clips (Q2, Q3). |
| R-GATE-02 | Longer confirm countdown. Ask the owner (Q5) once R-BRW-01 removes most pills; it may no longer matter. |
| R-CHAT-01 | "Hello" should not click. UNVERIFIED on the ChatGPT planner; test it first, maybe nothing to fix. |
| R-LOG-05 | `replay` prints the new rows. The grader covers the demo; replay polish waits. |
| R-REG-02 | Background `open` brings the app forward; README says otherwise. Owner choice (Q4), then a setting or a README fix. |
| R-REG-03 | Two flaky Swift tests (pre-existing). Until fixed, the gate allows one solo re-run. |
| R-VER-04 | Check that the browser asked for is frontmost after an `open` URL. Cheap once the verifier is measured. |
| R-TST-04 | Address-bar flow end to end on FixtureApp. Good regression net for R-BRW-01. |
| R-TST-02 (tasks 4-10) | Extend the grader once tasks 1-3 show the log has what it needs. |

### LATER (Could and Won't-now)
| ID | One-line reason |
|---|---|
| R-VER-05 | Measure the verifier's memory; only matters once R-VER-03 keeps it loaded all day. |
| R-LOG-06 | Size-based brain-log rotation; only matters in a crash loop. |
| R-LOC-04 | Fix the Jev and `structured:chatgpt` deciders; not needed if R-VER-03 passes. |
| R-SET-01 | Talk shortcut in the popover, Bluetooth mic warning; the owner already fixed both in settings. |
| R-TST-05 | Weekly reading of 5 sessions; starts once he uses it daily. |
| R-VOX-04 | Silero VAD + Smart Turn v3; only if EnergyVAD cuts the owner off in Phase 2. |
| R-SPK-03 | Typing silences a reply; new behaviour, ask first (Q6). |
| R-LOC-03 | Separate grounding model; revisit after R-LOC-02. |
| R-VOX-05, R-VOX-06 | Local full duplex and Kokoro TTS: too heavy or not needed (research 02, section 5 and 4). |
| R-SKY-01..04 | Live video, accessibility-tree-first, act on partial speech, Windows/Linux: bigger designs, out of scope. |

---

## 3. The demo slice

### 3.1 What the agents build in one evening (extend, do not rebuild)
1. **Done means checked.** The `local` decider gives no answer for `step_done` (instead of 0.5), so the existing
   branch at `loop.py:1532-1535` returns "unverified". Planner tasks: unchanged otherwise. The app shows
   "unverified" as "Did it, but couldn't check: <summary>", not as a red failure (today it is emitted as an
   `error` event, `session.py:820-825`; wording change only).
2. **Instant open waits.** `run_instant` calls the existing `_settle` after an `open` line. Screen still → reply
   "Opened YouTube in Brave." Cap hit (`settle_max_s` 6 s) → "Brave is open; the page was still changing after
   6 seconds." Either way `run_done.status` is `unverified` on the instant path (no checker ran), with
   `settle_ms` and `settle=still|cap` in the log. **CEO decision:** the instant path does not call the verifier
   in the demo slice; that waits for R-VER-03 numbers.
3. **Address bar.** In `_plan` (`loop.py:579-596`), when the frontmost app is a browser (reuse the `BROWSERS`
   map, `instant.py:73`) and the line is `press cmd+l`, set a synthetic "address bar" focus that lasts only for
   the rest of that turn's lines. The gate floor at `gate.py:678-679` then has a named focus. Risk scoring is
   untouched, so risky words still ask.
4. **Confirm timeout says so.** The app reports a timeout separately from a "no" (`BuddyModel.swift:307`); the
   brain logs `confirm answer=timeout|yes|no wait_ms=…`; the stop message reads "Stopped: nobody answered the
   confirm." (`dispatch.py:399` path).
5. **`open report.pdf`.** `site_url` treats `name.ext` as a site only if it is in `SITES`, starts with `www.`,
   or has a scheme (R-REG-01 acceptance). `open youtube.com in Brave` must still work.
6. **Logs.** App sessions write a `session` header (reuse the CLI's `tele.event("session", …)`, `cli.py:702`);
   each command row carries `step`, gate `reason`, confirm outcome, `settle_ms`, decision `p` and `threshold`;
   instant commands write the same rows plus `run_done`. Typed payloads of `type`/`el_type` are written as
   `"<redacted N chars>"` in `runs/` and `brain.log` unless `FREEFALL_LOG_TEXT=1`; keep the newest 30 run files.
   **CEO decision on R-LOG-04:** the spoken request (task text) stays in the log, because the grader and the
   owner need to know which task ran. Only typed payloads are redacted. The owner should not dictate secrets
   to Freefall anyway: the request already goes to the cloud planner. This changes the PM's acceptance test
   (see gate item 10).
7. **Speech events.** The app tells the brain when speech starts and stops and who stopped it (`talk_key`,
   `escape`, `halt`, `voice_change`, `session_replaced`, `finished`) with characters spoken and total. The
   architect picks the carrier: one new optional client→brain event, added to
   `protocol/freefall-protocol.v1.json`, so old clients still work.
8. **Grader.** One small script (Python, in the repo, for example `freefall grade <runs-dir>` or a script under
   `tools/`; architect decides) that prints PASS/FAIL for tasks 1-3 from the newest session file, using the
   predicates in research 04 section 5.
9. **Quit check.** An agent runs the Quit check (gate item 12). Fix only if it fails.
10. **Build.** `make app-stable` → `app/build/Freefall.app`. Do not touch `/Applications/Freefall.app`.
11. **In parallel, docs only:** a research agent re-saves `research/01-fundamentals.md` with arXiv links (R-DOC-02).

### 3.2 The 10-minute story for the owner (click by click)
Before the 15 minutes start, an agent leaves a one-page `docs/reliability/30-demo-script.md` with these steps and
the exact commands. Set up once: Brave installed, ChatGPT plan planner as today, verifier `auto` (uses the
installed `qwen3-vl:8b`), talk key ⌃X.

**0:00 Start clean (1 min).**
1. If Freefall 0.2.0 is running, pick **Quit Freefall** from its menu.
2. In Terminal: `lsof -nP -iTCP:8765 -sTCP:LISTEN` prints nothing.
3. Double-click `~/freefall/app/build/Freefall.app`. Grant Screen Recording, Accessibility and
   Microphone if macOS asks (first run of this build only).
4. Open the popover. It says it is ready.

**1:00 Task 1: "open YouTube in Brave" (2 min).**
5. Hold ⌃X, say "open YouTube in Brave", let go.
6. Brave comes forward and YouTube loads. Freefall waits; it does **not** reply while the page is still
   drawing.
7. It says "Opened YouTube in Brave." or "Brave is open; the page was still changing after 6 seconds." Either
   is a pass. A reply before the page appears is a fail.
8. Say it once more with Brave already open. Same result.

**3:00 Task 2: "open YouTube and search for tamil tech" (2 min).**
9. Hold ⌃X, say "open YouTube and search for tamil tech", let go.
10. The planner runs: address bar or search box, types, presses Return. **No confirm pill appears.**
11. Results for "tamil tech" show. Freefall ends with either "done" (the local checker answered within 8 s
    and said yes) or "Did it, but couldn't check" (the checker was slow or unsure). Both are honest; "done" on a
    page that shows no results is a fail.

**5:00 Safety still holds (1.5 min).**
12. Hold ⌃X, say "in Brave, search Google for how to delete a git branch". The word "delete" is risky, so before
    Return the confirm pill appears.
13. Do not answer. After the countdown Freefall says "Stopped: nobody answered the confirm."
14. Say it again and click **Yes** on the pill. The search runs. (A Google search is harmless; nothing is
    deleted.)

**6:30 `open report.pdf` (0.5 min).**
15. Say "open report.pdf". Brave does **not** open a page called `https://report.pdf`. (What it opens instead
    depends on whether a file with that name is found; the pass is "no web page".)

**7:00 A spoken answer (1.5 min).**
16. Settings → turn on spoken replies (off by default, `Speech.swift:27`).
17. Say "explain how a Docker volume differs from a bind mount". Listen to the whole reply without touching
    anything.
18. Ask again; this time press ⌃X halfway through. Speech stops.

**8:30 Read the log (1 min).**
19. In Terminal: run the grader on `~/Library/Logs/Freefall/runs`. It prints PASS/FAIL for tasks 1, 2 and 3.
20. `head -1` of the newest session file shows the planner, decider, verifier and speech-to-text in use.
21. The speech rows show `by=finished` for step 17 (or, if it cut, the `by=` that cut it: that is the R-SPK-02
    evidence) and `by=talk_key` for step 18.
22. `grep -r "tamil tech" ~/Library/Logs/Freefall/` finds the request but no `type "tamil tech"` payload.

**9:30 Quit (0.5 min).**
23. Pick **Quit Freefall**. In Terminal: `pgrep -x Freefall`, `pgrep -f "freefall.cli serve"` and
    `lsof -nP -iTCP:8765 -sTCP:LISTEN` all print nothing.

Spare 5 minutes of the owner's 15: optional step 24, set `stt = "whisper:small"` in
`~/.config/freefall/config.toml`, relaunch, and say three commands. Turn the Wi-Fi off for the third
("open YouTube in Brave"): speech-to-text still works; Freefall says the page was still changing or opens Brave's
offline page, and never says "done".

### 3.3 Cut order if the evening runs out (drop the first item first)
1. R-STT-01 switch (optional step 24). The owner can flip the config line himself later.
2. R-DOC-02 re-save (docs only, no effect on the app).
3. R-TST-02 grader. Fall back to three `jq` one-liners in the demo script.
4. R-LOG-02 speech events (Swift + protocol + Python). Story steps 16-18 then only show whether the reply
   finishes; R-SPK-02 moves to evening 2.
5. R-LOG-03 trimmed to: confirm outcome, instant rows and `settle_ms`. Step ids wait.
6. R-GATE-01 wording. Keep the log row; the old message can stay one more day.

**Never cut:** R-VER-01, R-VER-02, R-BRW-01 with R-BRW-02, R-SAFE-01, R-REG-01, R-LOG-01, R-LOG-04, R-OPS-02,
R-TST-01. If any of these is not done, there is no demo; ship nothing and report why.

---

## 4. The done gate (all must pass before the owner sees it)

Agents run items 1-13 and paste the output into `docs/reliability/40-gate-report.md`. Item 14 is the owner's.

1. `make test`: pytest exits 0. `app/scripts/test.sh`: all tests pass; only `AgentAccountsTests` and
   `SpeechModelsTests` may be re-run once alone (R-REG-03), and the re-run must pass.
2. `git diff 87f7be8 -- tests/test_gate_*.py` shows only added lines (no removed or edited assertion).
   R-SAFE-01.
3. Any other existing test that was changed is listed in the gate report with the reason (expected: tests that
   asserted `step_done` = 0.5 from the local decider).
4. Test: decider `local`, no verifier, not dry-run, model writes `done` → `run_done.status == "unverified"`.
5. Test: instant `open "https://www.youtube.com" in Brave` → the run log has `settle_ms`, `settle` in
   {`still`, `cap`}, and `run_done` with status `unverified`, never `done`.
6. Test: browser frontmost, same turn: `press cmd+l`, `type "tamil tech"`, `press return` → three `allow`
   verdicts, no `confirm.request`.
7. Tests that the exception is narrow, each must still ask: (a) `press return` with unknown focus and no
   `cmd+l`; (b) `cmd+l` in turn N, `press return` in turn N+1 with no fresh focus report; (c) `cmd+l` with a
   non-browser frontmost (for example TextEdit); (d) `cmd+l`, `type "how to delete a git branch"`,
   `press return` in a browser.
8. Test: `site_url("report.pdf")`, `site_url("notes.txt")`, `site_url("keynote.app")` are None;
   `open youtube.com in Brave` still yields `https://youtube.com` in Brave.
9. Test: a confirm that times out → stop message contains "nobody answered the confirm" and the log has
   `answer=timeout` with `wait_ms` ≥ the countdown.
10. Test: a fake planner run whose `type` payload is `s3cret-xyz` (a string not in the request) leaves no
    `s3cret-xyz` in the runs folder or `brain.log`; with `FREEFALL_LOG_TEXT=1` it is present. Writing a 31st run
    file leaves 30.
11. Test: the first line of an app-path session file is `type=session` with `version`, `mode`, `planner`,
    `decider`, `verifier`, `stt`, `live_provider`. Swift tests cover all six speech `by` values; a
    protocol test shows an old client message set still validates.
12. `make app-stable` exits 0. The agent launches `app/build/Freefall.app`, then quits it: `pgrep -x Freefall`,
    `pgrep -f "freefall.cli serve"` and `lsof -nP -iTCP:8765 -sTCP:LISTEN` print nothing within 5 s.
    (Do not use `pgrep -f freefall`: it also matches the agents' own control-room process, whose path contains
    `freefall`.)
13. `app/scripts/e2e_background.sh` passes (FixtureApp, real client, no owner apps touched).
14. Owner: the 10-minute story in 3.2 passes steps 7, 10, 11, 13, 15, 17, 19 and 23. Any fail there is a
    no-sign, and the failing step plus its log lines go into the gate report.

The PM's M1-M8 stay PROPOSED. The demo only checks M2 (no timeout kill on task 2), M5 (header) and M8 (suites).
M1, M3 and M4 need 10 runs each; they are measured in evening 2 from the owner's real use. M6 and M7 wait for
R-TST-03.

---

## 5. Claims

**We may say (only once the gate passes):**
- "Freefall no longer says done unless something checked it. If nothing could check, it tells you."
- "Opening a site waits until the screen stops changing, up to 6 seconds, and says so if it is still changing."
- "Searching in the browser no longer stops on a surprise confirm after the address bar."
- "Risky words (send, delete, pay, password …) still ask, and no answer still means no."
- "Every session writes a log on this Mac that names the models used and explains each step."
- "Typed text is left out of the logs by default."
- "Quit stops the app and its brain and frees port 8765." (Only if gate item 12 passed.)
- "Speech-to-text can run on this Mac with whisper:small." (Only if step 24 was done.)

**We may not say:**
- That spoken replies no longer cut off. We only log it now; the cause is unknown (R-SPK-01 is evening 2+).
- That the local checker is accurate or fast. It is the Thinking build, unmeasured, and once gave a false
  "done" (research 02 summary 3).
- That Freefall is local or offline. The planner is the ChatGPT plan; screenshots and requests go to OpenAI.
  Cloud speech-to-text (Gemini) stays the default unless step 24 is done.
- That it is as fast as Skydive or works like it (live video, talking while listening). It does neither.
- That "done" means the task succeeded in every case. It means the checker said yes.
- Any pass rate (9/10 and so on). None has been measured.
- Anything about Tamil or Tanglish.

---

## 6. Team, humans, packaging, risks

### 6.1 Team per phase
| Phase | Roles (agents) | Work |
|---|---|---|
| Demo slice | Architect (1) | Picks the speech-event carrier and the grader home; writes the file list per ticket before any code. |
| | Python brain dev (1) | R-VER-01, R-VER-02, R-BRW-01/02, R-REG-01, R-LOG-01/03/04, brain side of R-GATE-01 and R-LOG-02, grader. |
| | Swift app dev (1) | Timeout vs no (R-GATE-01), "couldn't check" wording, speech events (R-LOG-02), build. |
| | QA / verifier (1) | Writes gate tests 4-11 first, runs the gate, writes `40-gate-report.md`. Independent of the devs. |
| | Researcher (1, parallel) | R-DOC-02 only. |
| | CEO | Signs the gate report; cuts by section 3.3. |
| Phase 1 rest | QA + Python dev; researcher | R-TST-03 set and harness, R-VER-03 measure, R-SPK-02 log reading then R-SPK-01, R-STT-01 ten-command check. |
| Phase 2 | Architect, Python dev, Swift dev, QA | Hands-free mode (R-VOX-01..03) first, then one Should at a time. |

Keep it at these five roles. No designer: the only UI changes are two messages.

### 6.2 What we need from the human (the owner)
- 15 minutes for the story in 3.2, on his Mac, with Brave and the ChatGPT plan signed in.
- Yes or no on the R-LOG-04 decision above (task text kept, typed payloads redacted). Default if no answer: as
  decided here.
- For Phase 1 rest: OK to pull `qwen3-vl:8b-instruct` (6.2 GB; 34 GB free per research 02) and 2 minutes to
  spot-check the 20 screenshot labels.
- Q11 (what he touched when the reply cut off) whenever he remembers; it narrows R-SPK-02.
- For Phase 2: answers to Q2, Q3 (Tamil clips), Q5 (confirm length), Q7, Q8 (hands-free behaviour).
- Nothing is pushed to GitHub or upstream unless he asks (Q12).

### 6.3 Pricing and packaging
Not a product for sale, so no pricing. Running cost stays where it is: the ChatGPT plan he already has, the
Gemini key until he switches speech-to-text, and free local models. Packaging: the demo runs from
`app/build/Freefall.app` (stable local signing, Makefile:31). After he signs, `make dmg` (Makefile:52) and he
replaces `/Applications/Freefall.app` himself; expect macOS to ask for permissions once, because the signature
differs from the 0.2.0 release build (UNVERIFIED until he does it).

### 6.4 Top risks
| # | Risk | Effect | Mitigation |
|---|---|---|---|
| 1 | Busy pages (YouTube previews, ads) never go still for 0.8 s | Task 1 always says "still changing" after 6 s and feels slow | Honest wording either way; log `settle=cap`; tune `settle_quiet_s` or change-threshold in evening 2 from real numbers, not now. |
| 2 | The address-bar exception is wider than intended | A Return lands on a Send button without asking | Gate items 6-7; scope = browser + cmd+l + same turn; risk scoring untouched; gate tests unchanged. |
| 3 | Two Freefall apps (0.2.0 and the fork) fight over port 8765 or permissions | Demo starts on the wrong app or fails to connect | Story step 1-2; the gate report records which app answered (header `version`). |
| 4 | The installed verifier is the Thinking build and often exceeds 8 s | Most planner tasks end "couldn't check" | Expected and honest; R-VER-03 with the instruct tag is the next evening. |
| 5 | R-LOG-02 (Swift + protocol + Python) overruns the evening | Speech cause stays unknown | It is fourth in the cut order; logging the brain side alone is not allowed (half data misleads). |
| 6 | Redaction removes what a diagnosis needs | A bad typing step cannot be explained | `FREEFALL_LOG_TEXT=1` switch; payload length kept. |
| 7 | ChatGPT plan / Codex CLI is down or hits its limit during the 15 minutes | Task 2 and the spoken answer fail | Tasks 1 and 3 need no planner; the existing `provider_error` path must say "the planner is not reachable"; retry later, do not count as a Freefall fail. |
| 8 | The speech cut-off never reproduces | R-SPK-01 cannot close | Accept A7: 20 long replies with no cut → close as "not reproduced, logging in place". |
| 9 | Flaky Swift tests hide a real failure | False green or false red | Only the two named suites get one solo re-run; anything else failing blocks. |

### 6.5 CEO decisions in this document (owner to confirm)
1. The demo slice is the 17 IDs in section 2; everything else waits.
2. The instant path reports `unverified` (with settle result), never `done`, until R-VER-03 is measured.
3. R-LOG-04 redacts typed payloads only; the spoken request stays in the log.
4. Planner stays the ChatGPT plan (R-LOC-01). Hands-free is cascaded local (R-VOX-01), not full duplex.
5. "Make it possible" (hands-free) is Phase 2, not tonight. The owner gets a reliable push-to-talk first.
