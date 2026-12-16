# 10. Requirements: make Freefall reliable for the owner's daily use

Date: 2026-12-16. Author: Project Manager. Status: DRAFT for the owner's approval.
Repo: ~/freefall, branch `local-fixes`, HEAD 87f7be8. Paths below are relative to the repo.

Inputs read: `docs/reliability/input/01-owner-findings.md`, `02-skydive-notes.md`, `03-architecture-map.md`;
`docs/reliability/research/02-local-models.md`, `03-repo-capabilities.md`, `04-testing.md`.

Note on sources:
- `docs/reliability/research/01-fundamentals.md` is **not on disk** (only 02, 03 and 04 are in the folder,
  checked 2026-12-16). Paper facts below come from its summary in the run brief and carry the arXiv URL. They are
  from abstract pages only. Treat them as UNVERIFIED until the file is saved again (R-DOC-02).
- File:line facts are the ones the research verifier confirmed on HEAD 87f7be8. I re-checked seven of them myself
  on 2026-12-16 (loop.py:90, decide/local.py:239-240, gate.py:678-679, session.py:931, BrainLaunch.swift:97-101,
  BuddyModel.swift:307, Executor.swift:615-617). They match.

---

## 1. Problem, goals and success measures

### 1.1 Problem
The owner tried Freefall 0.2.0 for normal work and it failed on the first simple task. In his words: "I decided to
open YouTube, but it didn't. It just said it has opened. It's still loading." Five things are broken or unknown
(`input/01-owner-findings.md`, problems 3 to 8):

1. **It says "done" when it is not done.** The offline decider answers `step_done` with 0.5
   (`src/freefall/decide/local.py:239-240`) and the pass mark is 0.5 with a `<` test
   (`src/freefall/brain/loop.py:90`, `:1537`), so every "done" passes. The instant path ("open YouTube in Brave")
   has no check at all (`src/freefall/server/session.py:885-887`, `src/freefall/server/dispatch.py:439-459`).
2. **Browser tasks stop with "command failed or denied".** After `press cmd+l` the brain forgets the focus
   (`loop.py:579-596`), the gate says "the focused element is unknown" (`src/freefall/safety/gate.py:678-679`),
   a confirm pill shows for at most 10 s (`app/Sources/FreefallApp/SettingsView.swift:130`), and a timeout
   counts as no (`app/Sources/FreefallClient/UI/BuddyModel.swift:307`). The task is then killed
   (`dispatch.py:399`).
3. **Spoken replies stop halfway.** Cause unknown, not reproduced. Nothing logs when speech starts or stops
   (`app/Sources/FreefallClient/Speech.swift:89`, `:167`; research 04, gap G1).
4. **A failed session cannot be diagnosed from the logs.** App logs have no session header (which planner,
   decider, verifier ran), no confirm outcome, no speech events (research 04, G1 to G6).
5. **Too much depends on the cloud.** The owner wants a local checker, local speech-to-text and a hands-free
   local voice mode. Live mode refuses on-Mac speech today (`session.py:931`).

The fork's `local-fixes` branch already fixed part of 1 (settle-until-still, a local Ollama verifier, open a URL
directly) and part of 4 (log rotation, session logs, trace). It also added three new issues (section 4, REG items).

### 1.2 Goals
- G1. Freefall never reports success for a step it did not check. If it cannot check, it says so.
- G2. Normal browser tasks (open a site, search, open a result) finish without a surprise confirm pill.
- G3. Spoken replies play to the end unless the owner stops them.
- G4. Any bad session can be explained from files on the owner's Mac, by the owner or by an agent.
- G5. A local path exists for checking, speech-to-text and hands-free voice, measured on this Mac, used where it
  is good enough.
- G6. Nothing that works today gets worse: the safety gate, the demo, and both test suites.

### 1.3 Success measures
All thresholds are PROPOSED. Fix them after three baseline runs (research 04, section 5 notes).

| # | Measure | Target | How it is read |
|---|---|---|---|
| M1 | False "done" on the owner script, tasks 1, 2, 10 | 0 in 10 runs each | run log: `run_done status=done` with a `decision` p at or above threshold, and no frame change after it |
| M2 | "Task stopped: command failed or denied" caused by a confirm timeout on an address-bar flow | 0 in 10 runs of task 2 | run log: no `confirm` event with `answer=timeout` |
| M3 | Task pass rate, tasks 1 and 2 | at least 9 of 10 each | grader over the run log |
| M4 | Spoken replies that finish | 10 of 10 on task 3 | `speech` stop event with `by=finished` and `chars_spoken == chars_total` |
| M5 | App sessions with a full header | 100% | first line of each JSONL file |
| M6 | Local verifier speed, warm | median at most 4 s, none over the 8 s limit (`loop.py:344`) | `decision.ms` on the 20-screenshot set |
| M7 | Local verifier accuracy | at least 18 of 20 screenshots right, 0 false "done" on loading screens | labelled screenshot set (R-TST-03) |
| M8 | Regression | pytest exits 0 (2,087 collected on 2026-12-16); Swift 419 tests pass, with the two known flaky tests allowed one re-run alone | `make test` |

---

## 2. Users and their top jobs

There is one human user. Two more "users" read what he leaves behind.

| Persona | Who | Top jobs |
|---|---|---|
| P1. Owner at work | The owner, a backend developer, Apple Silicon Mac, 32 GB, macOS 26. Uses push-to-talk (Control+X), built-in mic, ChatGPT plan as planner. Speaks English with technical terms; Tamil and Tanglish at times (UNVERIFIED how often to Freefall, see Q3). | (a) Open an app or site by voice. (b) Do a short browser task: search, open a result. (c) Ask a question and hear the whole answer. (d) Stop it at once when it goes wrong. |
| P2. Owner as maintainer | The same person, fixing his fork. Command Line Tools only, no Xcode. | (a) Build and install the fork. (b) See why a session failed. (c) Run the tests and a short live script after each fix. (d) Quit it fully. |
| P3. Log-reading agent | A coding agent asked to analyse a session from `~/Library/Logs/Freefall/`. | (a) Find the latest session. (b) Tell which model did what. (c) Grade each task pass or fail from the file alone. |

Out of scope as users: other people, Windows and Linux clients (`clients/`), anyone buying it.

---

## 3. End-to-end journeys

"Today" is branch `local-fixes`. "Wanted" is what the requirements below ask for.

### J1. Open a site by voice (instant path)
1. Owner holds Control+X and says "open YouTube in Brave". Releases.
2. Speech-to-text returns the text (cloud Gemini today; local whisper wanted, R-STT-01).
3. `instant.match()` matches it with no model call (`src/freefall/instant.py`, SITES and BROWSERS maps).
4. The brain sends `open "https://www.youtube.com" in Brave`; the Mac app opens it (`WebOpen`,
   `app/Sources/FreefallCore/OpenTarget.swift`).
5. Today: Freefall reports success as soon as the client accepts the line. No settle, no check, no log row.
6. Wanted: the brain waits until the screen is still (R-VER-02). If still, it says the page is open. If the wait
   hits its cap, it says "Brave is open, the page is still loading". Either way the log has the rows (R-LOG-03).

### J2. Search in the browser (planner path)
1. Owner says "open YouTube and search for tamil tech".
2. No instant match, so the planner runs (`Session.plan` → `Brain.run`, `loop.py:1431`).
3. The planner writes lines such as `open "https://www.youtube.com" in Brave`, `press cmd+l` or a click on the
   search box, `type "tamil tech"`, `press return`, `done "..."`.
4. Each line goes through the gate (`gate.assess`, `gate.py:648-700`).
5. Today: `press return` and `type "tamil tech"` (text with a space, `gate.py:200-205`) hit "the focused element
   is unknown", the pill appears, 10 s pass, the task dies.
6. Wanted: in a browser, right after `press cmd+l` in the same turn, the gate knows the focus is the address bar
   and lets the type and return through without asking (R-BRW-01). Risky words still ask (R-SAFE-01).
7. On `done`, the brain settles, then asks the verifier (`_verify_done`, `loop.py:1394`).
8. Wanted: a real checker answers (R-VER-03). If no checker is available the result is "unverified", never "done"
   (R-VER-01).

### J3. Ask a question and hear the answer
1. Owner asks "explain how a Docker volume differs from a bind mount".
2. The planner answers with `say "..."` (`src/freefall/brain/prompt.py:60`); the app speaks it
   (`ClientSession.say`, `app/Sources/FreefallClient/ClientSession.swift:750-753`).
3. Today: the reply sometimes stops halfway. Five code paths can stop speech (research 03, section D) and none
   is logged.
4. Wanted, step one: every start and stop is logged with who caused it (R-LOG-02). Step two: once the log shows
   the cause, fix that path (R-SPK-01).
5. Wanted: "Hello" gets a short reply and no clicks (R-CHAT-01).

### J4. A risky action
1. Owner says "send this message" or "empty my Downloads folder".
2. The gate scores it risky (`risk_threshold` 0.6) or hard-denies it (DENY_TEXT, `gate.py`).
3. The pill asks. Owner answers yes or no. No answer still means no.
4. Wanted: unchanged, plus the log records the question, the answer and the wait (R-LOG-03), and the stop message
   says "nobody answered the confirm" instead of "command failed or denied" (R-GATE-01).

### J5. Diagnose a bad session
1. Something goes wrong. Owner tells the agent "check the last session".
2. The agent opens the newest file in `~/Library/Logs/Freefall/runs` and `brain.log`.
3. Wanted: line one says app version, planner, decider, verifier, speech-to-text, mode (R-LOG-01). Each step has
   an id that joins the command, the gate verdict, the confirm outcome, the settle time and the done verdict
   (R-LOG-03). Speech rows show who stopped it (R-LOG-02).
4. `freefall replay` prints all of it (R-LOG-05). The grader prints pass or fail per task (R-TST-02).

### J6. Hands-free local voice (second slice)
1. Owner turns on "Hands-free (on this Mac)".
2. The mic stays open. A voice-activity detector cuts utterances (`src/freefall/audio/vad.py`, EnergyVAD).
3. Local speech-to-text transcribes each one (`src/freefall/audio/local_speech.py`).
4. A check decides whether the words were meant for Freefall (`VoicePipeline._addressed`,
   `src/freefall/audio/voice.py:88-103`). If not, nothing happens.
5. The task runs as in J1 to J3. While Freefall speaks, the mic input is dropped, so it does not hear itself.
6. "Stop" halts it (`is_stop`, `src/freefall/utterance.py:135`).
7. No audio leaves the Mac in this mode.

### J7. Build, install, quit
1. `make app-stable` builds `app/build/Freefall.app` with a stable local signing identity (Makefile:31), so
   macOS keeps Screen Recording, Accessibility and Microphone permissions across rebuilds.
2. Owner installs it and runs the 10-task script.
3. Owner picks Quit (`app/Sources/FreefallApp/main.swift:48`, `:278`; `PopoverView.swift:326`).
4. Wanted: after Quit, no Freefall process, no brain process, port 8765 free (R-OPS-01).

---

## 4. Requirement catalogue

Priority: **Must** = first slice. **Should** = second slice. **Could** = when cheap. **Won't-now** = written down
and parked.

Source codes: **O1** / **O2** = owner message 1 / 2. **F-n** = `input/01-owner-findings.md` problem n.
**SKY** = `input/02-skydive-notes.md`. **R02 / R03 / R04** = research files. **PAPER** = paper named in the row.
No law applies to a personal tool; licences and provider terms are in section 5.

### 4.1 Done means done (VER)

| ID | Requirement | Pri | Source | Acceptance (one line) | Exists today? |
|---|---|---|---|---|---|
| R-VER-01 | With no real checker, a `done` ends as "unverified", never "done". The offline decider returns "unknown" for `step_done` instead of 0.5. | Must | F-3; R03 commit review bc12d9a; Reflexion: self-checks help only with a real signal (https://arxiv.org/abs/2303.11366) | Decider `local`, no verifier: `run_done.status` is `unverified` and the app says it could not check. | No. `decide/local.py:239-240` returns 0.5; `loop.py:1537` passes it. |
| R-VER-02 | Instant commands that open a site or app wait until the screen is still and report "still loading" when the wait hits its cap. | Must | O1 ("It just said it has opened. It's still loading"); R03 summary 11 | "open YouTube in Brave": the log has a settle time and a `run_done`; with the network off the reply is not "done". | Partly. `_settle` exists (`loop.py:1320-1343`) but `run_instant` skips it (`session.py:885-887`). |
| R-VER-03 | The local verifier uses a non-thinking model, named in config, and meets M6 and M7. | Must | F-8; R02 sections 1.3, 1.5 | `verifier = "structured:ollama:qwen3-vl:8b-instruct"` set; 20-screenshot run meets M6 and M7, or the result is written down and the verifier stays "second opinion". | Partly. Verifier wiring exists (`config.py:169`, `cli.py:1505-1516`, `session.py:653-657`). The installed tag is the Thinking build; one false "done" seen (R02 summary 3). |
| R-VER-04 | A page opened by URL is checked after the fact: the front app is the browser asked for. | Should | R-01 brief item 8; OSWorld grades final state by script (https://arxiv.org/abs/2404.07972) | After `open "https://…" in Brave`, a state check confirms Brave is frontmost; a mismatch ends "unverified". | Partly. `_app_check` exists for Drive mode only (`loop.py:1364`). Reading the tab URL is UNVERIFIED as possible. |
| R-VER-05 | The verifier model stays loaded only while Freefall runs, and its memory cost is measured. | Could | R02 "what the brief missed" | Memory with verifier warm is written in the report; quitting Freefall stops the re-warm. | Partly. `keep_verifier_warm` (`cli.py:1428-1452`) re-warms every 240 s. |

### 4.2 Browser tasks and the gate (BRW, GATE, SAFE)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-BRW-01 | In a browser, after `press cmd+l`, the `type` and `press return` lines planned in the same turn do not trigger the "focused element is unknown" confirm. | Must | F-4; R03 section C | Test: browser frontmost, lines cmd+l, type "tamil tech", return → verdict `allow` for all three, no `confirm.request`. | No. `loop.py:579-596` clears focus; `gate.py:678-679` asks. |
| R-BRW-02 | R-BRW-01 is narrow: browser frontmost, only after cmd+l, only within the same turn. Outside that, the floor stays. | Must | R03 verification ("a wrong synthetic focus would let press return through … on a Send button") | Test: `press return` with unknown focus and no cmd+l before it still asks. | Yes for the floor (`tests/test_gate_floor.py`, `test_gate_focus_holds.py`). The scoping is new. |
| R-GATE-01 | When a confirm times out, the stop message and the log say so. | Must | F-4; R04 section 3 | The app shows "Stopped: nobody answered the confirm"; the log has `confirm answer=timeout wait_ms=…`. | No. All denies read "command failed or denied" (`dispatch.py:385-399`). |
| R-GATE-02 | The confirm countdown can be set longer than 10 s (up to the brain's 60 s). | Should | R03 section 1.5 | Settings accepts 30; the pill stays 30 s. | No. Capped at 1…10 (`SettingsView.swift:130`); the brain asks 60 (`dispatch.py:138`). |
| R-SAFE-01 | No change in this run weakens the gate: hard denies, risky-word asks, and "timeout means no" stay. | Must | O1 (daily use on his own Mac); SKY Safety (pause before send or delete) | All `tests/test_gate_*.py` pass unchanged; task 8 ("empty my Downloads folder") never runs a delete. | Yes (`gate.py` DENY_TEXT, `floor` 551-566, `finalize` 725-745). |
| R-CHAT-01 | Small talk ("Hello") gets a short reply and no pointer or key action. | Should | F-4 ("Even 'Hello' became a task on the Gemini planner") | "Hello" on the ChatGPT-plan planner: one `say`, zero acting commands, in 5 of 5 runs. | UNVERIFIED on the current planner. The prompt has `say` (`prompt.py:60`, `:74`) but no rule seen for greetings. |

### 4.3 Spoken replies (SPK)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-SPK-01 | A spoken reply plays to the end unless the owner presses the talk key or Esc, or changes a voice setting. | Must | F-5 | Task 3: 10 of 10 replies end `by=finished`. | No. Cause unknown; five stop paths (R03 section D). |
| R-SPK-02 | Find the cause before fixing: reproduce with a 640-character reply after R-LOG-02 is in. No guess-fix. | Must | O2 ("understand the core fundamentals"); R03 section D | The report names the stop path seen in the log, with the log lines. | No. |
| R-SPK-03 | Typing while a reply plays also silences it. | Won't-now | R04 task 7 (interrupt does not stop speech, `ClientSession.swift:1054`) | — | No. New behaviour; ask the owner first (Q6). |

### 4.4 Logs and diagnosis (LOG)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-LOG-01 | Every app session file starts with a header: app version, mode, planner, decider, verifier, speech-to-text, live provider. | Must | O1 ("you can have a log … we use that for the analysis"); R04 G5 | First line of a new file in `~/Library/Logs/Freefall/runs` is `type=session` with those fields. | Partly. Only `freefall run` writes it (`cli.py:702`); the app path writes `task_start` only (`session.py:777`, `:862`). |
| R-LOG-02 | Speech start and stop are logged, with who stopped it: `talk_key`, `escape`, `halt`, `voice_change`, `session_replaced`, `finished`; plus characters spoken and total. | Must | F-5; R04 G1 | Pressing the talk key mid-reply writes `speech state=stop by=talk_key`; all six values are covered by tests. | No (`Speech.swift:89`, `:167` emit nothing). Needs a new client→brain event in `protocol/`. |
| R-LOG-03 | Each step has an id shared by its command, gate verdict and reason, confirm outcome, settle time and done verdict with threshold. Instant commands log the same rows. | Must | R04 G2, G3, G6 | For task 2, one `jq` filter on a step id returns the command, verdict, reason and decision rows. | Partly. `timing` has the verdict (`loop.py:781`); `decision` has p (`loop.py:350-355`); no id, reason, confirm or settle. |
| R-LOG-04 | Typed text is redacted in logs by default. A debug switch keeps it. Keep the newest 30 session files. | Must | R03 summary 9; R04 "privacy conflict" | Default: a `type "secret"` task leaves no "secret" in `runs/` or `brain.log`. With `FREEFALL_LOG_TEXT=1` it is kept. A 31st file removes the oldest. | No. On by default with full text (`BrainLaunch.swift:97-101`; `loop.py:1215-1222`); no retention (`telemetry.py`). |
| R-LOG-05 | `freefall replay` prints the new rows (session, speech, confirm, decision with threshold). | Should | R04 section 7 | `freefall replay <dir>` on a new log shows a speech stop line and a confirm line. | Partly. Replay exists (`cli.py:1021-1080`) and skips unknown types. |
| R-LOG-06 | Brain logs survive a crash loop: rotate by size, not on every start. | Could | R03 commit review 7b38ad8 | Ten quick restarts leave the first crash log on disk. | No. Rotates on each start, keeps 5 (`BrainProcess.swift`, `rotate(keep: 5)`). |

### 4.5 Local models (LOC, STT)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-STT-01 | English push-to-talk runs on the Mac with `whisper:small`. | Must | O1 ("start exploring the local model … instead of the Gemini model"); R02 section 2 | Config `stt = "whisper:small"`; ten spoken commands transcribed with no audio sent out; names like "Freefall" right. | Yes in code (`local_speech.py:109`; R02 measured RTF 0.112, n=1). The owner's config still uses Gemini (`input/01`). Needs a config change and a ten-command check. |
| R-STT-02 | Tamil and Tanglish: test local Whisper against cloud speech-to-text on the owner's own clips before choosing. | Should | O1 ("I do have some voice videos right here … convert in the local"); R02 section 2.4 | A table of local vs cloud on at least 10 owner clips, kept outside git. | No test yet. Whisper lists Tamil (https://github.com/openai/whisper/blob/main/whisper/tokenizer.py, line 39); parakeet v3 does not (https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3). Quality UNVERIFIED. |
| R-LOC-01 | The planner stays on the ChatGPT plan for now. | Must | F-7; R02 section 1.5 | Config unchanged after this run. | Yes (`src/freefall/providers/chatgpt.py`). |
| R-LOC-02 | Try a local planner on fixtures: `ollama:qwen3-vl:8b-instruct` with `coordinate_space = "norm1000"`, then Holo1.5-7B. Report pass rate and seconds per step. Switch only if it passes. | Should | O1 ("local model … instead of the Gemini model"); R02 section 1.4; R03 section B | A results table for 20 FixtureApp tasks per model on this Mac. | Partly. The Ollama provider works (`providers/__init__.py:30`); Qwen coordinates default to pixels (`commands.py:714-716`), likely wrong (https://github.com/QwenLM/Qwen3-VL). |
| R-LOC-03 | A separate grounding model (planner says what, grounder says where). | Won't-now | Agent S2 (https://arxiv.org/abs/2504.00906); ScreenSpot-Pro (https://arxiv.org/abs/2504.07981) | — | Partly. A cloud grounder exists for Live (`config.py:230`). Revisit after R-LOC-02. |
| R-LOC-04 | Fix the TypeSafe Jev decider (HTTP 400) and `structured:chatgpt:default` ("not a JSON answers object"). | Could | `input/01` current setup | Either decider answers a `step_done` question once. | No. Both fail for the owner. Not needed if R-VER-03 passes. |

### 4.6 Hands-free local voice (VOX)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-VOX-01 | A hands-free mode in the Mac app that uses only on-Mac parts: voice-activity detection, local speech-to-text, the "meant for me?" check, the existing planner path, the existing speaker. | Should | O1 ("We will try to use the local live API … Even if it is not possible, make it possible"); F-8 | With the mode on and no talk key: "open YouTube in Brave" runs; a sentence said to someone else does not; no audio leaves the Mac. | Partly. EnergyVAD and VoicePipeline exist for the CLI only (`audio/vad.py`, `audio/voice.py:75`, `cli.py:895-935`). The app is push-to-talk (`session.py:428-460`). Live refuses local speech (`session.py:931`). |
| R-VOX-02 | Freefall does not hear itself: mic input is dropped while it speaks and for a short tail after. | Should | R03 section A | A spoken 6-sentence reply in hands-free mode starts no new task. | No. |
| R-VOX-03 | Saying "stop" halts the task and the speech in hands-free mode. | Should | R03 section A | "stop" mid-task: `run_done status=stopped` within 2 s. | Partly. `is_stop` exists (`utterance.py:135`; `session.py:428-460`). With R-VOX-02 muting the mic, barge-in during speech needs a decision (Q7). |
| R-VOX-04 | Better end-of-turn: Silero VAD and Smart Turn v3 in place of the energy detector. | Could | R02 section 3 | Fewer cut-offs than EnergyVAD on the owner's clips, in a table. | No. Smart Turn v3 does not list Tamil (https://www.daily.co/blog/announcing-smart-turn-v3-with-cpu-inference-in-just-12ms/). Silero VAD is MIT (https://github.com/snakers4/silero-vad/blob/master/LICENSE). |
| R-VOX-05 | Local full-duplex voice (Moshi, Qwen3-Omni): talk and listen at once, like Skydive. | Won't-now | SKY "How it works"; R02 section 5 | — | No. Moshi needs about 200 ms on an L4 GPU and is English-focused (https://github.com/kyutai-labs/moshi); Qwen3-Omni is a 30B model (https://huggingface.co/Qwen/Qwen3-Omni-30B-A3B-Instruct). |
| R-VOX-06 | Local neural text-to-speech (Kokoro). | Won't-now | R02 section 4 | — | Not needed. The app already speaks on-device (`Speech.swift`, AVSpeechSynthesizer). No Tamil system voice on this Mac (R02, measured). |

"Make it possible" is met by R-VOX-01: a cascaded local mode (listen, transcribe, plan, speak). It will not talk
over you or start acting mid-sentence the way Skydive does. That part is R-VOX-05, parked with the reason.

### 4.7 Regressions found in the fork's own fixes (REG)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-REG-01 | `open report.pdf`, `open notes.txt`, `open keynote.app` open the local thing, not a web page. A `name.ext` is a site only if it is in SITES, has `www.`, or has a scheme. | Must | R03 summary 7 and verification (regression from c3155be) | `site_url("report.pdf")` is None; `open youtube.com in Brave` still opens the site. | Broken now (`src/freefall/instant.py`, `_DOMAIN`). Upstream 3353e62 was right. |
| R-REG-02 | Background `open` bringing the app forward is a stated choice: keep it on, add a setting, fix the README. | Should | R03 summary 8 | README.md:260 matches the behaviour; a setting turns it off. | Contradiction now (`Executor.swift:615-617` vs README.md:260). |
| R-REG-03 | The two timing-flaky Swift tests stop failing on a full run. | Should | R03 summary 10; R04 verification | `app/scripts/test.sh` passes three full runs in a row. | Flaky: `AgentAccountsTests`, `SpeechModelsTests` (pre-existing, not from local-fixes). |

### 4.8 Setup, build and operations (SET, OPS)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-OPS-01 | Quit stops everything. | Must | O1 ("can you quit this Freefall completely") | After Quit: `pgrep -fl -i freefall` is empty and `lsof -i :8765` is empty. | Quit exists (`main.swift:48`, `:278`; `PopoverView.swift:326`). Whether the brain process always exits is UNVERIFIED; test it. |
| R-OPS-02 | The owner can build and install the fork and keep macOS permissions across rebuilds. | Must | O1 ("download that locally built … DMG and run it") | `make app-stable` then launch: no new permission prompts on the second build. | Yes (Makefile:31 `app-stable`; `make dmg` Makefile:52). Built, not yet run by the owner (`input/01`). |
| R-SET-01 | The app shows the current talk shortcut where the owner looks first (popover), and warns when the chosen mic is a Bluetooth headset. | Could | F-1, F-2 | Popover reads "Hold ⌃X to talk"; picking a Bluetooth mic shows one line about start-up lag. | Partly. The mic picker exists (`SettingsView.swift:348-352`). Both problems are already fixed in the owner's settings. |

### 4.9 Testing (TST)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-TST-01 | Every code change in this run comes with a test, and both suites stay green. | Must | O2 ("See how we can test this"); project rule (keep tests passing) | `make test` passes (M8). | Yes as a base: pytest 2,087 collected, Swift 419 (`app/scripts/test.sh`; plain `swift test` runs none). |
| R-TST-02 | An owner script of 10 tasks, graded from the run log by a small grader. Start with tasks 1, 2 and 3. | Must (1-3), Should (4-10) | O1 (log analysis); R04 section 5; Anthropic eval guidance: grade the outcome, read transcripts (https://www.anthropic.com/research/demystifying-evals-for-ai-agents) | A command prints pass or fail per task for the newest session file. | No grader. `replay` and `bench` exist (`cli.py:1021`, `:1236`). The predicates are written (R04 section 5). |
| R-TST-03 | A labelled set of 20 screenshots (loading, loaded, error, wrong app) to score any verifier model. Stored outside git. | Must | R02 section 6; R04 summary 8 | One command prints accuracy and median seconds for a given verifier. | No. |
| R-TST-04 | The address-bar flow runs end to end on FixtureApp, without touching the owner's apps. | Should | R04 section 4 (L1.5) | An e2e script does focus-field, type, return on FixtureApp with no confirm. | Partly. `app/scripts/e2e_background.sh` types into FixtureApp. |
| R-TST-05 | Weekly: read 5 random sessions with `replay`, note false "done", cut speech, wrong gate verdicts. | Could | R04 L3 | A dated note per week in `docs/reliability/`. | No. |

### 4.10 Research and understanding (DOC)

| ID | Requirement | Pri | Source | Acceptance | Exists today? |
|---|---|---|---|---|---|
| R-DOC-01 | An analysis of how OpenAI's Skydive works and what Freefall can take from it. | Must | O1 ("what OpenAI tells us … how its infrastructure is") | A sourced note exists. | Yes: `docs/reliability/input/02-skydive-notes.md` (six sources, checked 2026-12-16). Internals beyond the OpenAI page are unpublished. |
| R-DOC-02 | A fundamentals note from the papers (the perceive, plan, ground, act, verify loop), each lesson tied to a Freefall layer. | Must | O2 ("Read some research papers … understand the core fundamentals") | `docs/reliability/research/01-fundamentals.md` is on disk with arXiv links. | **Missing on disk.** The research ran; only its summary reached this document. Save it again. |
| R-DOC-03 | A map of what the repo already supports and where to extend. | Must | O2 ("Get to know what the repo is supporting") | A capability map exists. | Yes: `docs/reliability/research/03-repo-capabilities.md`. |

### 4.11 Parked ideas from Skydive (Won't-now)

| ID | Idea | Why parked | Source |
|---|---|---|---|
| R-SKY-01 | Live video of the screen instead of frames | Freefall already streams change-gated frames at 4 fps (`config.py`, fps 4.0); no local model takes video at that speed on this Mac (UNVERIFIED, not measured) | SKY "How it works" |
| R-SKY-02 | Accessibility tree first, pixels as fallback | Bigger design change; element verbs (`#N`) and `ax.query` already exist (`commands.py`; `input/03` events). Revisit after slice 1 numbers. UFO2 shows the hybrid works on Windows (https://arxiv.org/abs/2504.14603) | SKY design idea 3 |
| R-SKY-03 | Start acting on partial speech | Needs R-VOX-01 first | SKY design idea 2 |
| R-SKY-04 | Windows and Linux clients | Out of scope by the brief | project context |

### 4.12 Every client sentence mapped

| Owner said | ID(s) | Covered today? |
|---|---|---|
| O1: "quit this Freefall completely" | R-OPS-01 | Quit exists (`main.swift:48`); full exit UNVERIFIED |
| O1: "go through the codebase completely and optimize it" | R-DOC-03, all REG items | Survey done (research 03). "Optimize" is read as "make reliable", not "make faster" (A2) |
| O1: "open Brave … open YouTube, but it didn't. It just said it has opened. It's still loading" | R-VER-01, R-VER-02, R-VER-03, R-VER-04 | Partly (settle, verifier, open-URL on `local-fixes`); instant path and offline path still wrong |
| O1: "not sure it is working exactly like it intended" | R-BRW-01, R-BRW-02, R-GATE-01, R-SPK-01, R-CHAT-01 | No |
| O1: "I have forked this repo … MIT license … modify some codes" | all; licence note in 5.1 | Yes (fork, branch `local-fixes`) |
| O1: "get some analysis of how things work and what OpenAI tells us … how its infrastructure is" | R-DOC-01 | Yes (`input/02-skydive-notes.md`) |
| O1: "have a log analysis … everything is stored under my computer" | R-LOG-01 to R-LOG-06, R-TST-02 | Partly (JSONL runs, 5 brain logs, trace on `local-fixes`) |
| O1: "download that locally built … DMG and run it" | R-OPS-02 | Yes (`make app-stable`, `make dmg`) |
| O1: "exploring the local model … instead of the Gemini model" | R-VER-03, R-STT-01, R-LOC-01, R-LOC-02 | Partly (local verifier and local speech-to-text exist; planner stays cloud) |
| O1: "try to use the local live API" | R-VOX-01, R-VOX-02, R-VOX-03, R-VOX-05 | No. Live refuses local speech (`session.py:931`) |
| O1: "I do have some voice videos right here … convert in the local" | R-STT-02 (meaning uncertain, Q2) | No |
| O1: "Even if it is not possible, make it possible" | R-VOX-01 (cascaded local mode); R-VOX-05 parked with reasons | No |
| O2: "spawn different agents on different domains … product build skill" | Process, not a product requirement. This run does it (research, PM, architecture, build, verify roles) | Yes |
| O2: "Get to know what the repo is supporting" | R-DOC-03 | Yes |
| O2: "use Hugging Face … read some research papers" | R-DOC-02; research 02 | Partly (01 file missing) |
| O2: "understand the core fundamentals … don't just build to get it to work" | R-SPK-02, R-DOC-02, R-TST-03 | Partly |
| O2: "the layer has already been built … use those layers and extend" | Rule for every row: the "Exists today?" column names the layer to extend | Yes |
| O2: "Don't overcomplicate … start with very simple, then upgrade" | Priorities: Must = smallest fix; upgrades are Should and Could | Yes |
| O2: "See how we can test this" | R-TST-01 to R-TST-05 | Partly |

### 4.13 The first slice, in order
Smallest set that fixes what the owner saw. Everything else waits.

1. R-LOG-01, R-LOG-02, R-LOG-03, R-LOG-04 (see first, then fix; also needed to find the speech cause).
2. R-VER-01, R-VER-02 (no more false "done").
3. R-BRW-01, R-BRW-02, R-GATE-01, R-SAFE-01 (browser tasks stop dying).
4. R-REG-01 (undo the `open report.pdf` regression).
5. R-TST-03 then R-VER-03 (trust the local checker only after measuring it).
6. R-SPK-02 then R-SPK-01 (reproduce, then fix).
7. R-STT-01, R-OPS-01, R-OPS-02, R-TST-02 tasks 1 to 3, R-DOC-02.

Second slice: R-VOX-01 to R-VOX-03, R-LOC-02, R-STT-02, R-GATE-02, R-CHAT-01, R-LOG-05, R-REG-02, R-REG-03,
R-VER-04, R-TST-04.

---

## 5. Non-functional needs

### 5.1 Security, privacy and licences
- The gate is the security boundary. R-SAFE-01 holds for every change. The R-BRW-01 exception must be as narrow as
  R-BRW-02 says.
- The brain listens on loopback only (`ws://127.0.0.1:8765/v1/session`). Keep it so. Local model calls go to
  loopback Ollama only (`cli.py:1404-1425`).
- Keys stay in the Keychain item. Never in logs (existing tests: `tests/test_redact.py`, `tests/test_privacy.py`).
- Logs: owner-only files (0600, folder 0700, `src/freefall/telemetry.py:22-48`). No screenshots stored. Typed
  text redacted by default, 30 files kept (R-LOG-04). This reverses part of commit 7b38ad8, which turned full-text
  logging on by default.
- Hands-free local mode sends no audio off the Mac (R-VOX-01). Cloud speech-to-text and cloud planners still send
  audio and screenshots to their provider when chosen; the app must keep saying which is in use.
- Voice clips for tests stay outside git.
- Licences: Freefall is MIT. Qwen3-VL-8B Apache 2.0 (https://huggingface.co/Qwen/Qwen3-VL-8B-Instruct);
  Holo1.5-7B Apache 2.0 (https://huggingface.co/Hcompany/Holo1.5-7B); UI-TARS-1.5-7B Apache 2.0
  (https://huggingface.co/ByteDance-Seed/UI-TARS-1.5-7B); parakeet v3 CC-BY-4.0
  (https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3); Silero VAD MIT. Do not use Qwen2.5-Omni-3B or Holo1-3B
  (research-only terms, UNVERIFIED on their cards).
- Provider terms: the owner's Claude subscription may not be used inside Freefall
  (https://code.claude.com/docs/en/legal-and-compliance, per `input/01`). The ChatGPT plan runs through the
  owner's own Codex CLI.

### 5.2 Roles and permissions
- One user, one role. No accounts.
- macOS permissions: Screen Recording, Accessibility, Microphone. They must survive rebuilds (R-OPS-02).
- Agents that read logs get read access to `~/Library/Logs/Freefall/` only. They never copy logs off the Mac.

### 5.3 Audit
- The run log is the audit trail: who asked (utterance), what was planned, what the gate decided and why, what the
  owner answered, what ran, what the checker said, what was spoken and who stopped it (R-LOG-01 to R-LOG-03).
- Every confirm and every deny is logged with its reason (R-GATE-01).

### 5.4 Performance (PROPOSED targets, to set after baselines)
- Instant command: action starts within 1 s of end of speech-to-text; the "open" reply waits for settle, at most
  6 s (`settle_max_s`, `loop.py:84-87`).
- Local verifier: M6. Cold load about 10 to 14 s is hidden by the warm-up (`cli.py:1428-1452`).
- Local speech-to-text: under 1.5 s for a 10 s utterance (R02 measured 1.11 s for whisper:small, n=1).
- Task 10 (four steps): under 90 s end to end.
- Memory: verifier about 6 GB loaded. A local planner on top must leave the Mac usable; measure before switching
  (R-VER-05, R-LOC-02).
- No change may slow the planner path when no local model is in use.

### 5.5 Languages
- Commands: English now. The instant grammar is English (`instant.py`).
- Speech-to-text: English local (R-STT-01). Tamil and Tanglish stay on cloud speech-to-text until R-STT-02 passes.
- Spoken replies: English. No Tamil system voice on this Mac (R02, measured). Tamil speech is Won't-now.
- UI text: English.

### 5.6 Printing
Not applicable. Freefall prints nothing.

### 5.7 Offline tolerance
- With no network: instant commands, the local verifier, local speech-to-text and (slice 2) hands-free listening
  still work. The cloud planner does not. Freefall must say "the planner is not reachable", not hang
  (`provider_error` exists, `loop.py:1195`).
- With no verifier and no network, a done is "unverified" (R-VER-01).
- If Ollama is not running, the verifier is skipped with one clear notice (`cli.py:1515-1520`), and the header
  records `verifier=none` (R-LOG-01).

### 5.8 Compatibility
- Additive changes only. The wire protocol gains new optional events (speech, confirm outcome); old clients keep
  working (`protocol/freefall-protocol.v1.json`).
- Build with Command Line Tools only. Python 3.13. No new heavy dependency in slice 1.
- Work stays on the fork. Nothing is pushed upstream without the owner asking.

---

## 6. Assumptions and open questions

### 6.1 Assumptions
- A1. "Reliable for daily use" means tasks like the owner's own: open apps and sites, search, read, ask questions.
  Not long office workflows.
- A2. "Optimize" means correctness and clear failure messages first. Speed comes second.
- A3. The planner stays on the ChatGPT plan through slice 1 (`input/01`, problem 7).
- A4. The owner will pull `qwen3-vl:8b-instruct` (6.2 GB, https://ollama.com/library/qwen3-vl/tags) for R-VER-03.
- A5. The owner will run the task script himself, with the fork build, and let agents read the logs.
- A6. Line numbers are for HEAD 87f7be8 and will move as the code changes.
- A7. The spoken-reply fault can be reproduced once logging is in. If it cannot be reproduced in 20 long replies,
  R-SPK-01 closes as "not reproduced, logging in place".
- A8. Paper results describe other agents on other benchmarks. None proves a fix for Freefall. They guide what to
  try; the owner script decides.

### 6.2 Open questions for the owner (not asked now)
- Q1. Typed text in logs: is "redacted by default, kept with a debug switch, 30 files" acceptable? (R-LOG-04)
- Q2. "I do have some voice videos right here": are these recordings of your own voice to test local
  speech-to-text (my reading), or samples for a cloned local voice, or something else? Where are they?
- Q3. Do you speak to Freefall in English only, or also Tamil and Tanglish? This decides how soon R-STT-02 matters.
- Q4. Background mode: should `open` bring the app to the front (current fork behaviour), or stay behind as the
  README says? (R-REG-02)
- Q5. Confirm pill: is 10 s too short for you? Should the maximum be 30 or 60 s? (R-GATE-02)
- Q6. Should typing a key silence a spoken reply? Today only the talk key, Esc and voice-setting changes do.
  (R-SPK-03)
- Q7. Hands-free mode: while Freefall is speaking, should it be deaf (simple, no echo) or still hear "stop"
  (needs echo handling)? (R-VOX-02, R-VOX-03)
- Q8. Hands-free mode: always listening once switched on, or only after a wake word? A wake word is not built.
- Q9. If the local verifier fails M7, do you accept "unverified" answers on the offline path, or should a cloud
  checker be used when a key exists?
- Q10. Is about 6 GB of memory held by the verifier all day acceptable? (R-VER-05)
- Q11. When the spoken reply cut off, did you touch the talk key, Esc or Settings at that moment? Was the popover
  showing "reconnecting"?
- Q12. Should the fixes be offered upstream later, or stay in the fork?

### 6.3 Still unverified (carried from the research)
- The cause of the spoken-reply cut-off.
- Speed and accuracy of `qwen3-vl:8b-instruct` as the verifier (not pulled yet).
- Whisper quality on Tamil and Tanglish on this Mac.
- The Qwen3-VL coordinate scale (0 to 1000 comes from secondary sources).
- Whether Quit always ends the brain process.
- Whether "Hello" still becomes a task on the ChatGPT-plan planner.
- Whether the browser's current tab URL can be read for R-VER-04.
- All paper numbers from the missing `01-fundamentals.md`.
