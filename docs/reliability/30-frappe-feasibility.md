# 30. Feasibility review: the Python brain (file name kept from the template)

Date: 2026-12-16. Author: Senior agent-systems developer (feasibility review). Status: DRAFT for the architect.
Repo: ~/freefall, branch `local-fixes`, HEAD 87f7be8. Paths are relative to the repo. Line numbers are for
HEAD 87f7be8 and will move.
Inputs: `10-requirements.md` (PM), `20-ceo-decision.md` (CEO), `input/01..03`, `research/02..04`.

## 0. How to read this

The template says "Frappe". This product has no Frappe. As instructed, "Frappe" is read as "the Python brain"
(`src/freefall/`). The Frappe words map like this:

| Template word | Meaning here |
|---|---|
| doctype / field | a record the brain keeps or writes: a JSONL log row (`type` + fields), a config key, or a protocol message |
| hook | a function in the loop, gate or session where the change goes |
| whitelisted method | an entry point a caller may use: a WebSocket event from the Mac app, a Python function, a CLI command |
| role | the caller: the Mac app, the brain itself, the owner's CLI, a log-reading agent. There are no user accounts. |
| demo data | fixtures that are clearly fake: scripted planner runs, FixtureApp, a synthetic log file |
| site / bench / migration | not applicable. The nearest thing is `scripts/install.sh` plus `~/Library/Application Support/Freefall/brain.json` |

How I checked (so the reader can trust the numbers):
1. Read the code at each place the requirements name. Every `file:line` below was read on HEAD 87f7be8 today.
2. Copied the repo (no `.git`, no `docs/`, no `tools/`) to my own scratch folder, applied the two smallest R-VER-01
   edits there, and ran the whole Python suite twice (before and after the second edit). Nothing under
   `~/freefall` was changed. The scratch folder is
   a temporary scratch folder outside the repo and can be deleted.
3. Ran the existing voice e2e tests against the unchanged repo: they pass (so the failures below come from my edit,
   not from the machine).
4. Checked installed state: `ollama list`, both apps' bundle ids and versions, `brain.json`, local Whisper models,
   port 8765 and running processes.
5. Not done: no Swift build or Swift test run (a full run is long and not needed to size the work), no Rust run, no
   live voice run. Anything that depends on those is marked UNVERIFIED.

No external web research was needed for this document. The only external fact is the Apple speech API (section 3.3), marked
UNVERIFIED.

---

## 1. Verdict and the findings that change the plan

**The demo slice is feasible by extending existing layers. Nothing needs a rebuild. The gate file `safety/gate.py` does not
need to change at all**, which is the strongest R-SAFE-01 argument we can make. The risky parts are the Swift speech work
(R-LOG-02) and the amount of work in one evening, not the Python.

Findings the PM and CEO documents do not have. Each one changes a ticket:

| # | Finding | Evidence | Effect |
|---|---|---|---|
| F1 | **R-REG-01's rule contradicts its own acceptance test.** The rule says a `name.ext` is a site only if it is in `SITES`, starts with `www.` or has a scheme. But `SITES` keys are spoken names (`youtube`, `github`), not domains, so `open youtube.com in Brave` would stop working. | `instant.py:62-100` (SITES keys); I ran `site_url` today: `report.pdf`, `notes.txt`, `keynote.app`, `index.html`, `main.py` all give `https://...` | Use a short allow-list of web endings (`com org net io dev ai co in edu gov me tv`) instead. See 1.1 row R-REG-01. |
| F2 | **The instant settle has a third outcome the gate does not allow.** `_settle` returns early with no wait when the screen shows no reaction within 1.5 s (`loop.py:1325-1326`). That is the demo's step 8 ("say it once more with Brave already open"). | `loop.py:1320-1343` | CEO gate item 5 must allow `settle` in {`still`, `cap`, `none`}. |
| F3 | **R-VER-01 breaks more tests than the CEO expects.** The one-line decider change alone breaks 7 existing tests: 1 in `test_local_decider.py` (expects 0.5) and 6 in `test_voice_e2e.py` (assert no `error` event after a `done`). If an unverified result is also shown as a note and not as an `error` event (CEO decision 3), the 6 voice tests pass unchanged. Then 2 tests need edits. | Measured in scratch, section 6.1 | Plan 2 test edits, not "tests that asserted 0.5". Gate item 3 lists them. |
| F4 | **A new protocol event turns the Rust spec test red.** `clients/core/tests/spec.rs:56-61` asserts the Rust client lists exactly the spec's events (`CLIENT_TO_BRAIN` in `clients/core/src/protocol.rs`). `make test` does not run cargo, but `make test-protocol` and CI do. | `Makefile:98-101`; `spec.rs:56-61` | Either add one constant in `clients/core/src/protocol.rs` (about 0.5 h, touches an out-of-scope folder), or carry speech on an existing event (section 3.3). Architect decides. |
| F5 | **The brain cannot tell "no" from "timeout".** The pill waits at most 10 s on the Mac (`SettingsView.swift:130`; `ClientSession.swift:718-723`) and then sends `approved=false` (`BuddyModel.swift:307`). The brain waits 60 s (`dispatch.py:138-139`) and reads only `approved is True` (`session.py:539-541`). | as cited | R-GATE-01 needs an optional `timed_out` field on `confirm.reply`. This is Swift + protocol + Python, not Python only. |
| F6 | **The log header cannot tell the fork from 0.2.0.** Both apps have bundle id `ai.freefall.app` and version `0.2.0`. The client name is a constant `Freefall.app/0.2` (`Protocol.swift:644`) and the brain version is `0.2.0` (`__init__.py:3`). CEO risk 3 relies on `version`. | `Info.plist` of both apps read today; `codesign -dv` shows the same identifier on both | Add `brain_path` (the path of the running `freefall` package) and the git short hash to the header. Cheap, and it does tell them apart: the fork's brain runs from `~/freefall/.venv`, 0.2.0's from inside `/Applications/Freefall.app`. |
| F7 | **The fork build has no brain inside it.** `/Applications/Freefall.app` has `Contents/Resources/brain`; `app/build/Freefall.app` does not. The fork finds its brain through `~/Library/Application Support/Freefall/brain.json`, which points at `~/freefall/.venv/bin/python`, and that venv has the repo installed as editable. | `ls` of both `Resources`; `brain.json`; `BrainLaunch.swift:188-190`, `:261-263` | Python edits go live on the next app launch, with no rebuild. So an agent still editing the tree changes what the owner tests. **Freeze the tree before the owner's 15 minutes.** |
| F8 | **Redaction has many leak sites, and one existing test forbids the obvious fix.** Typed text can reach the log through `timing` rows (`command`), `turn_done.text`, `rejected`, `repeat_skipped`, `after_done`, `*_refused` rows, and the `FREEFALL_TRACE` lines in `brain.log` (about 32 uses of `cmd.raw` / `as_written` in `loop.py`). `tests/test_safety_tasks_capture.py:289-298` requires that `Telemetry.event("x", text="typed secret")` is stored as is. | grep of `loop.py`; the test | Redact by syntax (a `type "..."` or `type #N "..."` pattern) in one place, not by field name. Details in 3.2. |
| F9 | **`Telemetry` opens a file for every connection, even an idle one.** `Session.__init__` creates it (`session.py:253-256`; `telemetry.py:30-33`). A retention of 30 files would be eaten by reconnects. | as cited | Open the file on the first event (lazy). Keeps the "first line is the header" rule, because the header is written in `create()`. |
| F10 | **The spoken request is not in an app log on the instant path, and not in `task_start` on any path.** `task_start` carries only `task_id` and `mode` (`session.py:777`, `:862`). On the planner path the text is inside `turn.context` ("Task: ..."). The instant path writes no `turn` row. The CEO decision to keep the request in the log needs a new field. | as cited | Add `text` to `task_start`. The grader needs it. |
| F11 | **`by=finished` and `chars_spoken` need a speech delegate that does not exist.** `SystemSpeech` has no `AVSpeechSynthesizerDelegate` (grep over `app/Sources`). Only `stop()` is hooked. | `Speech.swift:60-90` | R-LOG-02 is the largest ticket (section 5). Fits the CEO's "fourth to cut". |
| F12 | **`raw()` is shared.** `Brain.raw` (`dispatch.py:439-456`) is also used by MCP `act`, Live `act` and Insert. The settle must go in `run_instant` (`session.py:874-912`), not in `raw`. | `session.py:1156-1168` (`act` op) | Keeps those paths unchanged. |
| F13 | **The verifier auto-pick is ambiguous once the Instruct build is pulled.** `local_vision_model` returns the first installed name that starts with the first matching hint (`cli.py:1407-1425`), in Ollama's list order. After `ollama pull qwen3-vl:8b-instruct` both `qwen3-vl:8b` and `qwen3-vl:8b-instruct` match. | `cli.py:1407-1425`; `ollama list` shows `qwen3-vl:8b` only today | For R-VER-03 set `verifier = "structured:ollama:qwen3-vl:8b-instruct"` explicitly. Do not rely on `auto`. |
| F14 | **"Browser frontmost" depends on a client report that can lag.** `frontmost_app` comes from `client.state` (`dispatch.py:302-306`). The base `Brain.frontmost_app()` returns None (`loop.py:1356-1358`), so unit tests must use `SessionBrain`. If the report is old, R-BRW-01 simply does not apply and the gate asks as today. | as cited | Fail-closed, so safe. It can make task 2 ask once. Measure in the demo. |

### 1.1 What I recommend the architect decides first
1. Speech carrier: new event `speech.event` (clean, costs a Rust constant) or a field on `client.state` (no new event,
   but it mixes two meanings in one event). I recommend the new event. See 3.3.
2. Unverified outcome shown as a note (`task.updated` note + a `say` line), not as an `error` event. This keeps 6 existing
   tests green and matches CEO decision 3.
3. Grader home: `src/freefall/grade.py` plus a `freefall grade` subcommand (reuses `iter_run`). Not `tools/`, which is
   the control room's folder and is untracked.

---

## 2. Requirement table (Phase 1 and the demo slice)

Class key (my words for the template's columns):
- **Out of the box**: works today, nothing to change.
- **Configure**: a config or environment change only.
- **Custom**: an additive edit inside an existing function.
- **New code**: a new function, module, event or CLI command in our fork.
- **Integration**: depends on something outside the repo (Ollama, Codex CLI, macOS).
- **Not feasible now**: none in Phase 1.

Hours are focused engineer-hours for one competent developer, including the tests for the change. They are my
estimates, not measurements. An agent takes less wall-clock time (section 6.4). Hours for the Swift parts are lower
confidence because I did not build the app.

| ID | Class | What exists, where it changes (file:line) | Hours |
|---|---|---|---|
| **R-VER-01** | Custom | `decide/local.py:239-240`: `step_done` falls into `else: probability = 0.5`. Add `elif q.name == "step_done": probability = None`. `loop.py:1530-1536` already ends "unverified" when `p is None` outside dry-run. Then `session.py:818-825`: for `unverified` write a note ("Did it, but couldn't check: ...") and do not emit `error`. Tests to edit: `tests/test_local_decider.py:70-76` (expects 0.5) and `tests/test_task_failure_messages.py:59-69` (expects an `error` event). Dry-run is unchanged (`loop.py:1530` skips it). Verified in scratch: after both edits the only other failure was a scratch-only test that needs `.git`. | 2.0 |
| **R-VER-02** | Custom + small New | In `run_instant` (`session.py:885-887`) after `await b.raw(lines)`: for an `open` intent call `b._settle()`. `_settle` (`loop.py:1320-1343`) returns nothing today; make it return `"still"`, `"cap"`, `"none"` (no reaction within `app_response_timeout_s`) or `"skipped"` (dry-run). Callers ignore the value, so this is additive. Write `settle`, `settle_ms` and a `run_done` row (the instant path writes none today, 04-testing G6). Reply through a note plus `say`. Status is `unverified` (CEO decision 1). Not in `raw()` (F12). `_last_dispatch_t` is set by `_dispatch` (`loop.py:833`) so the existing wait works. | 3.5 |
| **R-VER-03** | Configure + Integration | Config: `verifier = "structured:ollama:qwen3-vl:8b-instruct"` (`config.py:169`; wiring `session.py:653-657`). Needs the 6.2 GB pull (owner's OK). 8 s decision limit is hard-coded (`loop.py:344`, not a config key). `keep_verifier_warm` exists (`cli.py:1428-1452`). Work is measuring on R-TST-03, then deciding. Possible code: make the 8 s a config key (0.5 h) if the numbers say so. | 3.0 |
| **R-BRW-01** | Custom | `_plan` (`loop.py:532-596`). Today `press cmd+l` falls to the last `else` and sets `self._focus = None` (`loop.py:596`), so the next spaced `type` or `press return` gets no target and the gate floor fires (`gate.py:678-679`). Add: when `v == "press"`, keys are `cmd+l`, and `self.frontmost_app()` names a browser, set `self._focus` to a synthetic element `{role: "AXTextField", title: "Address bar", synthetic: True}`. `type` keeps it (`loop.py:588-589`); clear it after `press return` and on any other focus-moving line. Browser names: reuse `BROWSERS` values (`instant.py:73-84`). **`gate.py` is not edited.** | 4.0 |
| **R-BRW-02** | Custom (tests) | The exception ends at the turn boundary: clear the synthetic focus where `_client_stale` is reset (`loop.py:1025`), and in `_not_run` (`loop.py:405-409`). Four negative tests from CEO gate item 7, built on the replay harness in `tests/test_gate_focus_holds.py:48-120` (it sends `client.state` and fakes the decider). Case (d) works because `type` with a risky word is scored before the return (`gate.py:652-684`, local decider `RISKY`, `decide/local.py:25-33`). | 2.0 |
| **R-GATE-01** | Custom + Swift + protocol | Brain: `confirm.reply` handler (`session.py:539-541`) reads an optional `timed_out`; `WireGate.ask` (`dispatch.py:119-139`) records `answer` = `yes` / `no` / `timeout` and `wait_ms`; a brain-side 60 s expiry (`session.py:286-294`, returns None) is also `timeout`. `_dispatch` (`dispatch.py:399`) triggers the kill switch with "nobody answered the confirm"; `failure_message` (`session.py:156-157`) already prints "Task stopped: <reason>" (CEO wording "Stopped: ..." is a one-word change). Swift: `ConfirmReply` gets `timed_out: Bool?` (`Protocol.swift:392-399`), `BuddyModel.swift:307` passes it, `ClientSession.swift:255-257` forwards it. Protocol JSON: one optional property (the `ConfirmReply` def has `additionalProperties: false`, so it must be listed). An old client still works: field absent means `no`. | 6.0 |
| **R-SAFE-01** | Out of the box + QA | No gate code changes in my design. QA proves it: `git diff 87f7be8 -- tests/test_gate_*.py` only added lines; all seven `test_gate_*.py` files (1,792 lines) pass; add the four negative cases (R-BRW-02). | 1.0 |
| **R-SPK-01** | Custom, cause unknown | Not estimable until R-SPK-02 names the stop path. Candidates are the five paths in research 03 section D. One more to check (UNVERIFIED): a brain restart or reconnect replaces `ClientSession` and drops the synthesizer (`session_replaced` is in the planned `by` list for that reason). | 2 to 8 |
| **R-SPK-02** | Integration (owner Mac) | After R-LOG-02: reproduce with a 640-character reply (history shows up to 640, `input/01` problem 5), 20 long replies; read the `speech` rows. No code unless the log shows nothing. | 3.0 |
| **R-LOG-01** | Custom | Write the header in `Session.create` (`session.py:315-355`), after the mode is known, with `Telemetry.event("session", ...)`. Reuse the CLI's call (`cli.py:700-710`). Fields: `version` (`__version__`), `client` (from `session.create.client`), `brain_path`, `git` (short hash, UNVERIFIED how to stamp it in an editable install: `git rev-parse` at start is enough), `mode`, `planner` (`cfg.provider`), `decider`, `verifier` (`cfg.verifier` after `serve_notes` resolved `auto`, `cli.py:1505-1520`; the same `cfg` object reaches `Session`), `stt`, `live_provider`, `target_app`. Make `Telemetry` open its file lazily (F9). | 3.0 |
| **R-LOG-02** | New code across Swift + protocol + Python | Swift: an `AVSpeechSynthesizerDelegate` on `SystemSpeech` (`Speech.swift:60-90`) for finish, cancel and spoken-range; the same for `OpenAISpeech`; a reason passed into `stop(reason:)` from the callers `AppState.swift:878` (talk key), `ClientSession.swift:189` (voice change), `:197`/`:202` (halt, escape) and on session teardown. A new `speech.event` message (section 3.3). Python: `receive` case (`session.py:539` area) writes a `speech` row. Tests: `SpokenReplyTests.swift` for all six `by` values; `test_protocol_spec.py`. Delegate behaviour of the Apple API is UNVERIFIED (not read today). | 14.0 |
| **R-LOG-03** | Custom | Step id = `"{turn}.{index}"` (already the two fields of `ActionTiming`, `clock.py`). Write one `step` row per command at dispatch time (`loop.py:781-833`), not only at the end: `timing` rows are written after the run (`loop.py:1574-1575`), so a killed brain loses them. Fields: `step`, `command` (scrubbed), `verdict`, `reason`, `risk`, `confirm` (answer, wait_ms), `settle`, `settle_ms`. Add `step` and `threshold` to the `decision` row (`loop.py:350-355`). Instant commands write the same rows. Keep `timing` unchanged (`cmd_replay` builds `ActionTiming(**fields)`, `cli.py:1068-1069`, so new fields must go in `extra`, not in the dataclass). | 6.0 (3.0 trimmed) |
| **R-LOG-04** | Custom + New | New `scrub_typed(text)` in `telemetry.py`; called inside `Telemetry.event` on every string value (recursively), and on the `trace` / `log` line writers (`session.py:131-142`). Pattern: `type "..."`, `type #N "..."`, `el_type`, with the string's escapes (`commands.quote`, `commands.py:128-131`). Output `"<redacted N chars>"`. Off when `FREEFALL_LOG_TEXT=1` **or** config `log_text = true` (a Finder-launched app cannot easily get an env var). Retention: `Telemetry(..., keep=30)` prunes `*.jsonl` by mtime at open; used by `Session` only, not by `freefall run` or the bench. `BrainLaunch.swift:97-101` needs no change (it sets `LOG_SESSIONS` and `TRACE`, not text). Known gap, state it in the doc: the planner's `done "..."` summary and `say` text are not typed payloads and are not redacted. | 5.0 |
| **R-STT-01** | Configure | `stt = "whisper:small"` in `~/.config/freefall/config.toml` (user file only: `stt` is refused in a project config, `config.py:69-98`). `local_speech.installed('whisper:small')` is True and `runtime_available()` is True on this Mac (checked today). Side effect: Live mode refuses while speech is local (`session.py:931-936`); the owner's current comment in the config file already says this. The ten-command check is Phase 1 rest. | 0.5 now, 2.0 later |
| **R-LOC-01** | Out of the box | Planner stays `chatgpt:default` (`providers/chatgpt.py`). Nothing to build. | 0 |
| **R-REG-01** | Custom | `site_url` (`instant.py:95-110`) and `_DOMAIN` (`instant.py:92`). Replace "any `a.b`" with: in `SITES`, or `www.`-prefixed, or a scheme, or a domain whose last label is in an allow-list of web endings. Reason: `.py`, `.sh`, `.md`, `.zip`, `.mov`, `.app` are real web endings too, so a deny-list of file types would miss some. Tests: CEO gate item 8, plus `index.html`, `main.py`, `www.foo.com`. After the fix `open report.pdf` becomes an app/folder open and will most likely say "no app or folder by that name" (`INSTANT_ERRORS`, `session.py:866-872`): that is the honest result for the demo's step 15. | 1.5 |
| **R-OPS-01** | Out of the box (check) | Quit works by closing the brain's stdin: `exit_with_app` (`cli.py:1541-1558`) sends SIGTERM when stdin closes; `FREEFALL_EXIT_WITH_APP=1` is set by `BrainLaunch.swift:93`. Likely to pass; run the three commands of gate item 12. Ollama keeps the verifier loaded for 10 minutes after Quit (`keep_alive: "10m"`, `cli.py:1445-1447`): that is Ollama's process, not Freefall's, so the `pgrep` checks stay empty, but about 6 GB stays in use for a while. Say so in the demo script. | 1.0 |
| **R-OPS-02** | Configure + Integration | `make app-stable` = `FREEFALL_LOCAL_SIGN=1 scripts/install.sh` (`Makefile:31`). `app/build/Freefall.app` and `.build/debug/freefall-client` already exist. Same bundle id as 0.2.0 (F6). Build time not measured (UNVERIFIED). | 1.5 |
| **R-TST-01** | Out of the box + QA | `make test` = pytest (about 6 minutes on this Mac, two runs timed today) plus `app/scripts/test.sh` (time UNVERIFIED). Only edits to tests: the two in R-VER-01 (F3). | 2.0 |
| **R-TST-02** (tasks 1-3) | New code | New `src/freefall/grade.py` and `freefall grade` (section 3.4). Reads `iter_run` (`telemetry.py:60-90`). Needs R-LOG-01/02/03 rows to exist, or it falls back to the three `jq` lines in 3.4. `jq` is installed (`/usr/bin/jq`). | 4.0 |
| **R-TST-03** | New code + owner time | A capture-and-label script for 20 screenshots (kept outside git) and a harness that asks a verifier the `step_done` question on each (reuse `decide` and `bench`, `cli.py:1236`) and prints accuracy and median seconds. | 6.0 |
| **R-DOC-01** | Out of the box | `input/02-skydive-notes.md` exists. | 0 |
| **R-DOC-02** | Not mine | Researcher, parallel, docs only. | 3.0 to 4.0 (estimate) |
| **R-DOC-03** | Out of the box | `research/03-repo-capabilities.md` exists. | 0 |

No Phase 1 requirement is "not feasible now". Two are not estimable to the hour: R-SPK-01 (cause unknown) and the
exact Swift time for R-LOG-02.

---

## 3. Data model for the demo slice

### 3.1 Records the slice uses

There is no database. The brain keeps three kinds of record.

**A. Config keys** (`src/freefall/config.py`, read from `~/.config/freefall/config.toml`, the environment, or flags).

| Key | Today | Used by | Change |
|---|---|---|---|
| `provider` | `chatgpt:default` in the owner's setup | planner | none |
| `decider` | `openai:gpt-6-luna` default (`config.py:164`); falls back to `local` with no key (`cli.py:1455-1460`) | gate risk score, `step_done` when no verifier | none |
| `verifier` | `auto` (`config.py:169`) | `step_done` | set explicitly in R-VER-03 |
| `stt` | `gemini:gemini-3.5-flash-lite` in the owner's file; `whisper:small` for the switch | speech to text | the R-STT-01 switch |
| `log_sessions`, `runs_dir` | on, `~/Library/Logs/Freefall/runs` (set by `BrainLaunch.swift:97-101`) | logs | none |
| `settle_quiet_s` (0.8), `settle_max_s` (6.0) | `loop.py:84-87`, passed from `session.py:683-684` | R-VER-02 | none for the demo |
| `done_threshold` (0.5), `early_done_threshold` (0.8) | `loop.py:90-95` | verdict | none; now logged |
| `risk_threshold` (0.6) | `config.py:193` | gate | none (untouched) |
| **`log_text`** (bool, default false) | new | R-LOG-04 | add to `Config`; add to the project-config deny list next to `runs_dir` (`config.py:96-101`) so a cloned repo cannot turn text logging on |
| **`log_keep`** (int, default 30) | new | R-LOG-04 | same; clamp 5..500 |

**B. Result and verdict objects in memory** (no schema, but the new rows copy them).
`RunResult.status` is one of `done | asked | unverified | max_turns | timeout | stopped | stuck | error` (`loop.py:172`).
`Verdict.action` is `allow | confirm | deny` plus `reason`, `risk`, `decision_ms`, `backend` (`gate.py`).
`Answer.probability` may be `None` (the new meaning of "no check").

**C. Log rows** (the nearest thing to doctypes). One file per app session:
`~/Library/Logs/Freefall/runs/<YYYYMMDD-HHMMSS>-<6 hex>.jsonl`, mode 0600, folder 0700 (`telemetry.py:22-48`). Each row has
`t` (seconds since session start), `type` and fields.

| Row `type` | Status | Fields (new ones in bold) | Written at |
|---|---|---|---|
| `session` | new on the app path | `version`, `client`, **`brain_path`**, **`git`**, `mode`, `planner`, `decider`, `verifier`, `stt`, `live_provider`, `target_app`, `config` (public dict) | `Session.create` |
| `task_start` | exists | `task_id`, `mode`, `instant` (kind), **`text`** (the request) | `session.py:777`, `:862` |
| `turn`, `turn_done` | exists | planner text; `turn_done.text` is scrubbed (R-LOG-04) | `loop.py:1085`, `:1215` |
| `step` | **new** | `step` ("1.2"), `command` (scrubbed), `verdict`, `reason`, `risk`, `backend`, `confirm`: `{answer, wait_ms}` when asked | `_dispatch` after the verdict |
| `confirm` | **new** | `step`, `answer` (`yes`/`no`/`timeout`), `wait_ms`, `countdown_s`, `summary` (scrubbed) | `WireGate.ask` |
| `settle` | **new** | `step`, `result` (`still`/`cap`/`none`/`skipped`), `settle_ms` | after `_settle` |
| `decision` | exists | `backend`, `ms`, `answers`, **`step`**, **`threshold`** (for `step_done`) | `loop.py:350-355` |
| `speech` | **new** | `state` (`start`/`stop`), `by`, `chars_spoken`, `chars_total`, `engine`, `utterance` id | brain `receive` |
| `timing` | exists, unchanged | the `ActionTiming` fields | end of run, `loop.py:1574` |
| `run_done` | exists; **now also on the instant path** | `status`, `summary`, `turns`, `commands`, `error`, **`settle`**, **`settle_ms`**, **`instant`** | `loop.py:1576`; `run_instant` |

Masters or settings needed: none beyond A. No default records need to exist before the first run.

### 3.2 What our code must add (the whole list)

1. `telemetry.py`: `scrub_typed()`, lazy open, `keep` retention, `redact` switch. About 60 lines.
2. `brain/loop.py`: synthetic address-bar focus; `_settle` return value; `step` and `settle` rows; `step`/`threshold` on `decision`. About 70 lines.
3. `decide/local.py`: one `elif`.
4. `server/session.py`: header in `create`; `task_start.text`; `unverified` as a note; `run_instant` settle, `run_done`, reply; `speech.event` case; `confirm.reply.timed_out`. About 80 lines.
5. `server/dispatch.py`: confirm outcome record; the new stop reason. About 30 lines.
6. `instant.py`: `site_url` rule. About 15 lines.
7. `grade.py` and one `add_parser` in `cli.py` next to `replay` (`cli.py:1232-1234`). About 150 lines.
8. `protocol/freefall-protocol.v1.json`: `ConfirmReply.timed_out`, the `speech.event` def, the envelope enum and routing entry.
9. Swift: `Protocol.swift` (constant and struct), `Speech.swift` (delegate and reason), `ClientSession.swift`, `BuddyModel.swift`, `AppState.swift` (reason at the call site).
10. Rust: one constant in `clients/core/src/protocol.rs` if the architect picks the new event (F4).
11. Tests: listed in the CEO's gate items 4 to 11, plus the two edits in R-VER-01.

Where the redaction must sit (R-LOG-04), because there are many sites (F8): in `Telemetry.event` for the JSONL, and in the two
line writers `trace` and `log` (`session.py:131-142`) for `brain.log`. Do not scrub field by field in `loop.py`.

### 3.3 The speech carrier (the architect's choice)

| Option | Change | Cost | Problem |
|---|---|---|---|
| A. New client-to-brain event `speech.event` | spec def + envelope enum + routing rule, `Protocol.swift` constant, brain `case`, Rust constant | about 1 h more than B | Touches `clients/` by one line (F4). Tests that guard it: `tests/test_protocol_spec.py:82-97`, `:166-168`, `:408-414`; `clients/core/tests/spec.rs:56-61`. |
| B. Optional `speech` object on `client.state` | one optional property on `ClientState` | cheaper | `client.state` is "sent on change" and merged into `self.state` (`session.py:521-534`); speech is an event, not a state. Rust test only needs a subset of keys (`spec.rs:36-52`), so it stays green. |

My recommendation is A. Old clients keep working in both: the brain only reads what arrives. A new app talking to an old
brain (0.2.0 on port 8765, F6) would get `error` "unknown event" for A (`session.py:574-575` raises `ValueError`, handled at
`server/__init__.py:107`); the app should send speech events only when the brain's `session.created` says it supports them
(add `speech_events: true` to that event, one optional property). B has no such problem.

Apple documentation for `AVSpeechSynthesizerDelegate` (callbacks for finish, cancel and the spoken range):
https://developer.apple.com/documentation/avfoundation/avspeechsynthesizerdelegate . UNVERIFIED: I did not open the page
today. The R-LOG-02 ticket must start with a 30-minute check of it.

---

## 4. First draft of the API contract

There are no REST methods and no roles. The "API" has three surfaces. Callers: **App** = the Mac app's `ClientSession`;
**Brain** = code inside the brain; **Owner** = the owner or a log-reading agent on the Mac. Windows and Linux clients are out
of scope and must ignore everything new.

### 4.1 WebSocket events (client to brain), `ws://127.0.0.1:8765/v1/session`

Every message is `{"type": ..., "data": {...}}` (`protocol/freefall-protocol.v1.json`, `Envelope`).

| Event | Args (data) | Returns / effect | Allowed caller | Status |
|---|---|---|---|---|
| `confirm.reply` | `confirm_id: str`, `approved: bool`, **`timed_out?: bool`** | none on the wire. The brain resolves the pending confirm, writes a `confirm` row (`answer` = `timeout` if `timed_out` is true, else `yes`/`no`). A reply with `approved=true` and `timed_out=true` is treated as `yes` (approval wins; never read a timeout as consent the other way). Unknown `confirm_id` is ignored as today. | App | changed (optional field) |
| **`speech.event`** | `state: "start"\|"stop"`, `utterance: str` (max 64), `engine: "system"\|"openai"`, `chars_total: int >= 0`; for `stop`: `by: "talk_key"\|"escape"\|"halt"\|"voice_change"\|"session_replaced"\|"finished"`, `chars_spoken: int >= 0` (at most `chars_total`), `boundary?: "immediate"\|"word"` | none. Writes one `speech` row. Never changes behaviour (log only). Invalid values: raise `ValueError("invalid speech event")` like the other handlers. | App | new |
| `client.state`, `input.*`, `task.*`, `computer.command.results` | unchanged | unchanged | App | unchanged |
| `session.create` | unchanged; `client` already carries the app name (`Freefall.app/0.2`) | brain writes the `session` header row | App | unchanged |

Brain-to-client changes: `session.created` gains optional `speech_events: bool` (only if option A). Unverified results use the
existing `task.updated` note and the existing `say` event. No new brain event, no `error` for `unverified`.

### 4.2 Python functions (internal, signatures to code against)

| Function | Args | Returns | Caller |
|---|---|---|---|
| `telemetry.scrub_typed(value)` | `value: str` | same string with each typed payload replaced by `"<redacted N chars>"`; non-command text unchanged | Brain |
| `Telemetry(runs_dir, clock, session_id=None, enabled=True, *, keep=None, redact=True)` | `keep`: newest N files kept; `redact`: apply `scrub_typed` | object; the file opens on the first `event()` | Brain (`Session` passes `keep=cfg.log_keep`, `redact=not cfg.log_text`) |
| `Brain._settle()` | none | `"still"\|"cap"\|"none"\|"skipped"` (was `None`) | Brain |
| `Session.run_instant(t, intent, decider=None)` | unchanged | unchanged; now also writes `settle`, `run_done`, and the note | Brain |
| `WireGate.ask(cmd, verdict)` | unchanged | `bool`; also sets `self.last_confirm = {"answer", "wait_ms", "countdown_s"}` read by `_dispatch` | Brain |
| `instant.site_url(text)` | `text: str` | `str\|None`; `None` for `report.pdf`, `notes.txt`, `keynote.app` | Brain |
| `grade.grade_run(path) -> list[TaskGrade]` | `path`: a `.jsonl` file | one `TaskGrade(task, status, reasons)` per task found | Owner CLI |

### 4.3 CLI

| Command | Args | Output | Exit |
|---|---|---|---|
| `freefall grade [PATH]` | `PATH`: a run file or a folder (newest file used, same rule as `replay`, `cli.py:1031-1045`); `--json` | `T1 PASS\|FAIL\|N/A  <reason>`, same for T2, T3 | 0 all graded tasks pass, 1 any fail, 2 nothing to grade |
| `freefall replay <PATH>` | unchanged | unchanged (new rows are skipped today, `cli.py:1063-1078`; printing them is R-LOG-05, Phase 2) | |
| `freefall serve` | unchanged | unchanged | |

### 4.4 Grader rules for tasks 1 to 3 (draft, from research 04 section 5, corrected)

A task is the rows from one `task_start` to the next. The grader needs `task_start.text` (F10).
- **T1, instant open.** Text matches `open <site> in <browser>`. PASS needs: a `step` with verdict `allow` whose command starts
  `open "http`; a `settle` row; a `run_done` whose status is `unverified` (never `done` before R-VER-03); `settle` is
  one of `still`, `cap`, `none` (F2); no `confirm` row. FAIL if `run_done.status == "done"`.
- **T2, planner search.** Text contains `search`. PASS needs: every `step` for a `type` or `press return` has verdict
  `allow`; no `confirm` with `answer=timeout`; `run_done.status` in `done`, `unverified`; if `done`, a `decision` row with
  `step_done` `p >= threshold` before it. FAIL on `stopped`.
- **T3, long spoken reply.** The first long reply after a task. PASS: `speech` start, then stop with `by=finished` and
  `chars_spoken == chars_total`. A stop by `talk_key` is reported as `INFO owner stopped it` (that is demo step 18, wanted).
  Any other `by` is FAIL and the `by` value is printed: that is the R-SPK-02 evidence.

The fallback if the grader is cut (CEO cut order 3):
```
f=$(ls -t ~/Library/Logs/Freefall/runs/*.jsonl | head -1)
head -1 "$f" | jq .                                        # the session header
jq -c 'select(.type=="run_done" or .type=="confirm" or .type=="speech" or .type=="settle")' "$f"
grep -c 's3cret' "$f"                                      # must print 0
```

---

## 5. Demo data plan (invented, clearly fake)

There is no business data. The "demo data" is what makes the demo and the tests repeatable. Everything below is invented. The
only real things are public sites (YouTube, Google) that the story already names.

| Item | Content | Where it lives | How it loads | How it resets |
|---|---|---|---|---|
| Fake secret | `s3cret-xyz` (CEO gate item 10) | inside a test's fake planner script only | the test writes `type "s3cret-xyz"` into a `FakeProvider` script (`providers/fake.py`) | nothing to reset: the test uses `tmp_path` |
| Fake planner scripts | `["press cmd+l", 'type "tamil tech"', "press return", 'done "searched"']` and the four negative variants | in the test files | `FakeProvider` + the replay harness of `tests/test_gate_focus_holds.py:48-120` | per test |
| FixtureApp | the test window with a search field that answers `Results for Jev` | `app/build/FixtureApp.app` (exists) | `app/scripts/e2e_background.sh` opens it with `open -g -n` | the script runs `pkill -x FixtureApp` at start and end |
| Synthetic log | a hand-made `tests/fixtures/runs/demo-0001.jsonl` with every row type of 3.1: session id `20991231-000000-demo00`, fake task texts, `by` values for all six cases, one `confirm` timeout, one `run_done unverified` | new file in the repo, under 5 KB | `freefall grade tests/fixtures/runs/` and the grader unit tests read it | read-only |
| Redaction fixtures | 31 empty `*.jsonl` files named with dates in a `tmp_path` | created by the test | the retention test | per test |
| Owner's demo Mac state | Brave signed in; Brave and `/Applications/Freefall.app` quit; port 8765 free; verifier warm (`ollama ps` shows `qwen3-vl:8b`, wait about 15 s after launch); spoken replies switched on in Settings (off by default, `Speech.swift:27`) | the owner's Mac | the demo script's step 0 | see below |

Reset between demo attempts (do not delete the owner's real logs):
1. Quit the fork. Check `pgrep -x Freefall`, `pgrep -f "freefall.cli serve"` and `lsof -nP -iTCP:8765 -sTCP:LISTEN` print nothing.
2. Close extra Brave tabs. Leave the logs alone. The grader reads the **newest** file, so an old file does not matter.
3. If step 24 was run: put the config back with `cp ~/.config/freefall/config.toml.bak ~/.config/freefall/config.toml`, after
   taking `config.toml.bak` before the step. The file is the owner's, so the agent copies it and never edits without a backup.
4. For agent runs use a throwaway folder: `FREEFALL_RUNS_DIR=$(mktemp -d)`. Never point agents at the real runs folder
   with write access.

Real keys and the Keychain item are never touched by any of this.

---

## 6. Gotchas, prerequisites, "permission" pitfalls

### 6.1 Measured today: what the R-VER-01 change breaks
Full Python suite in the scratch copy, about 6 minutes each run.

| Run | Edit | Failures |
|---|---|---|
| 1 | `step_done` returns None in the local decider | 8: `test_local_decider` (1), `test_voice_e2e` (6, all `assert c.of("error") == []`), `test_ci_gate` (1, scratch only: needs `.git`) |
| 2 | run 1 + `unverified` shown as a note, no `error` event | 3: `test_local_decider::test_other_predicates_have_fixed_answers`, `test_task_failure_messages::test_each_status_has_its_own_message[unverified]`, and the same scratch-only `test_ci_gate` |

So the real list is two test edits. `test_voice_e2e` passes on the unchanged repo (checked).

### 6.2 Version and setup prerequisites
- Python 3.13 in `~/freefall/.venv` (uv's cpython 3.13.18). `make test-python` re-runs `pip install -e '.[dev]'` first
  (`Makefile:60-62`); offline behaviour of that step is UNVERIFIED.
- Swift 6.3.3 with Command Line Tools only. Plain `swift test` runs zero tests; use `app/scripts/test.sh` (it adds the
  Testing framework paths). The CEO's gate item 1 already says this.
- macOS 26.4.1, 30 GB free disk today (`df`), Ollama with `qwen3-vl:8b` (6.1 GB, the Thinking build per research 02) and
  `x/z-image-turbo` (12 GB, not related).
- `cargo` and `rustc` exist under `~/.cargo/bin`, so `make test-protocol` can be run (not run today).
- The Python edits run live from the repo tree (F7). `make app-stable` is needed only when Swift files change.
- Local Whisper: `whisper:small` and `parakeet:v3` are installed and the runtime is present (`local_speech.installed()`,
  `runtime_available()` both True today).

### 6.3 Pitfalls the dev agents will hit
1. **Port 8765 is one shared door.** The app, 0.2.0, and `app/scripts/e2e_background.sh` (it starts its own brain on 8765 and runs
   `pkill -x FixtureApp`) all use it. Run the e2e only when no Freefall is running, and never in parallel with the Quit check.
2. **Two apps, one bundle id.** Both are `ai.freefall.app`, version `0.2.0`, signed with no team id. macOS permissions and the
   Keychain item follow the bundle id and signature, so the fork may inherit or lose permission grants unpredictably
   (UNVERIFIED which). The CEO step 1 (quit 0.2.0 first) is the mitigation; do not run both at once.
3. **`confirm.reply` has an odd guard.** `if d["confirm_id"] != cmd_id: resolve(...)` (`session.py:540-541`). It is correct today
   (the confirm id is a uuid, `cmd_id` is `c_...`), but do not "tidy" it while adding `timed_out`.
4. **Every protocol object is closed** (`additionalProperties: false`). Any new field the Swift app sends must be in the JSON
   spec and in the Swift struct, or `test_swift_codable_fields_agree_with_the_spec` (`test_protocol_spec.py:414`) fails.
5. **The gate sees a "target" only through `_plan`.** `assess(..., targets=..., under=...)` is where a known focus reaches
   `floor()` (`gate.py:678-679`). Anything else that sets `self._focus` (the synthetic element) must have a `role` in
   `TEXT_ROLES` (`loop.py:58`) so `press return` keeps it for the next check, and a non-risky `title` ("Address bar"), because
   `floor()` reads the element's names for risky words (`gate.py:551-566`).
6. **The risk score for `type` runs even with a known focus.** With the `local` decider, `type "how to delete a git branch"`
   scores top (`decide/local.py:211-218`) and asks. That is wanted (demo step 12) and is why gate item 7(d) holds. If the owner
   later switches the decider to a model, the score varies and this is the same exposure as today, not a new one.
7. **`needs_replan` and `addressed_to_agent` in the local decider must keep their values** (`decide/local.py:233-238`); only
   `step_done` changes. The test at `test_local_decider.py:70-76` checks the pair, so edit it to `[0.1, None]`.
8. **`timing` rows are written after the run.** A grader that waits for them sees nothing for a run killed halfway. That is
   why the `step` row is written at dispatch time.
9. **`ActionTiming` is rebuilt from log rows by `replay`** (`cli.py:1068-1069`). Add fields to `extra`, never to the dataclass.
10. **Redaction must not break the other uses of `Telemetry`.** `freefall run` and `bench_live.py:350` create their own
    `Telemetry`. Defaults for them stay as today (`redact=False`, `keep=None`) unless the owner asks otherwise; the app path
    opts in. `FREEFALL_LOG_TEXT` is read in one place.
11. **`stt` and the other voice or provider keys are blocked in a project config file** (`config.py:69-98`). The R-STT-01 switch
    must go in `~/.config/freefall/config.toml` or on the command line.
12. **Live mode turns itself off with local speech** (`session.py:931-936`). The demo's step 24 therefore also disables Live.
    That is expected; the owner's config file already says so.
13. **Verifier timeout is 8 s and fixed** (`loop.py:344`). The Thinking build often misses it (CEO risk 4): then `_decide` logs
    `decision_error`, returns None, and the result is `unverified`. That is the correct, honest outcome; the demo script
    should say so.
14. **`_settle` does nothing in dry-run** (`loop.py:1323`). In dry-run an instant open returns `skipped`. The demo runs live.
15. **Mode and the frontmost report.** `frontmost_app` is sent "only the target's name or null" when a target app is set
    (`freefall-protocol.v1.json`, `ClientState` description). In Private (target) mode R-BRW-01 never applies. Fail-closed, so
    safe.
16. **Do not print or commit** the files under `~/Library/Application Support/Freefall/` other than `brain.json`
    (`signing-keychain.pass` is a credential file; I did not open it) or any key. Agents' reports must not quote them.
17. **Permission model (macOS).** Screen Recording, Accessibility and Microphone are per app signature (R-OPS-02). The brain has
    no roles. The only "permission" inside the brain is the gate: the plan is that no ticket edits `gate.py`.

---

## 7. Estimates

### 7.1 Demo slice (17 IDs), engineer-hours
Streams are the units that can run in parallel without touching the same files.

| Stream | Files owned | IDs and hours | Total |
|---|---|---|---|
| A. Verification and instant path (Python) | `decide/local.py`, `instant.py`, `server/session.py` (`run_instant`, `plan` result), `brain/loop.py` (`_settle`) | R-VER-01 2.0, R-VER-02 3.5, R-REG-01 1.5 | 7.0 |
| B. Browser and gate input (Python) | `brain/loop.py` (`_plan`, turn reset), `server/dispatch.py` | R-BRW-01 4.0, R-BRW-02 2.0, R-SAFE-01 1.0, R-GATE-01 Python half 3.0 | 10.0 |
| C. Logging and grader (Python) | `telemetry.py`, `config.py`, `cli.py`, new `grade.py`, `session.py` (`create`, `receive`) | R-LOG-01 3.0, R-LOG-03 6.0, R-LOG-04 5.0, R-TST-02 4.0, R-STT-01 0.5, speech row in Python 2.0 | 20.5 |
| D. Swift and protocol | `app/Sources/*`, `protocol/*.json`, `clients/core/src/protocol.rs` | R-GATE-01 Swift half 3.0, R-LOG-02 Swift and protocol 12.0 | 15.0 |
| E. QA (independent) | `tests/`, gate report | gate tests first, R-OPS-01 1.0, R-OPS-02 1.5, R-TST-01 2.0, e2e and Quit runs | 4.5 |
| F. Researcher | docs only | R-DOC-02 | 3.0 to 4.0 |
| Total (A to E) | | | **57.0** |

Streams A, B, C touch `loop.py` and `session.py` in different functions. Expect small merge conflicts; assign one owner per
file region as in the table, and merge A, then B, then C.

### 7.2 What fits in one evening
- The CEO's "never cut" set: R-VER-01, R-VER-02, R-BRW-01/02, R-SAFE-01, R-REG-01, R-LOG-01, R-LOG-04, R-OPS-02, R-TST-01
  = 2.0+3.5+6.0+1.0+1.5+3.0+5.0+1.5+2.0 = **25.5 h** of engineering. With three Python agents in parallel the longest
  stream is B (10 h) or A plus the share of C, so about 3 to 4 hours of agent wall-clock plus QA. This fits one evening.
- Adding R-GATE-01 (6.0), R-OPS-01 (1.0), R-LOG-03 (6.0): **38.5 h**. Likely still inside one long evening with four agents.
- Adding R-TST-02 (4.0) and R-LOG-02 (14.0): the full **57 h**. Not one evening. R-LOG-02 is the long pole (Swift, no prior
  build run, new delegate code), so start it first and cut it at a fixed time, as the CEO's order already says (cut 4).
- My advice: the demo is honest at 38.5 h. Treat R-TST-02 and R-LOG-02 as stretch, not as gate items, unless the owner wants
  to see the speech rows in the first run.

The "agent wall-clock is 25 to 40 percent of engineer-hours" rule of thumb I use here has no measurement in this repo behind it.
UNVERIFIED. Treat the evening claim as a risk to check after the first two tickets land.

### 7.3 Phase 1, rest (evenings 2 to 3)
| ID | Hours | Note |
|---|---|---|
| R-TST-03 | 6.0 | plus 2 minutes of owner label check |
| R-VER-03 | 3.0 | owner OK for the 6.2 GB pull first; 0.5 more if the 8 s limit becomes a config key |
| R-SPK-02 | 3.0 | needs R-LOG-02 in daily use |
| R-SPK-01 | 2.0 to 8.0 | unknown until R-SPK-02 |
| R-STT-01 full check | 2.0 | ten spoken commands, names like "Freefall" |
| Total | **16 to 22** | 1 Python agent, 1 QA; Swift agent only if R-SPK-01 lands in Swift |

### 7.4 Phase 2 (the Shoulds), rough, low confidence
| ID | Class | Hours | Note |
|---|---|---|---|
| R-VOX-01 to 03 | New code, Swift and Python | 20 to 30 | Reuse is real: `VoicePipeline.run(chunks)` takes an async stream of `(pcm, rate)` (`audio/voice.py:112`), `EnergyVAD` (`audio/vad.py`), `is_stop` (`utterance.py:135`), and the R-LOG-02 speech events tell the brain when it is speaking (R-VOX-02). New: a mic stream from the app while a mode is on, a session switch, mute while speaking. How the app's audio frames reach a long-running pipeline instead of one push-to-talk buffer (`session.py:428-460`) is UNVERIFIED. |
| R-LOC-02 | Integration | 8 | FixtureApp run, 20 tasks per model |
| R-STT-02 | Integration | 4 | needs the owner's clips (Q2, Q3) |
| R-GATE-02 | Swift, small | 2 | settings range and a clamp; the brain already asks 60 s (`dispatch.py:138`) |
| R-CHAT-01 | Custom or none | 2 | test first |
| R-LOG-05 | Custom | 2 | `cmd_replay` prints the new rows |
| R-REG-02 | Swift + docs | 2 | owner's choice Q4 |
| R-REG-03 | Swift tests | 4 | two timing-flaky suites |
| R-VER-04 | Custom | 4 | reading a tab URL is UNVERIFIED |
| R-TST-04 | Custom | 3 | address-bar flow on FixtureApp |
| R-TST-02 tasks 4 to 10 | New code | 4 | |
| Total | | **55 to 65** | |

### 7.5 How many backend agents
- **Demo slice: 3 Python agents** (streams A, B, C) plus **1 Swift agent** (D), **1 QA** (E, independent, writes the gate tests
  first) and the researcher. That matches the CEO's five roles if the CEO's "Python dev" becomes three in parallel. If the
  owner wants exactly one Python agent, plan for 2 to 3 evenings, not one.
- **Why not more:** streams A, B and C already share `loop.py` and `session.py`. A fourth Python agent would only add merge work.
- **Phase 1 rest:** 1 Python agent + 1 QA.
- **Phase 2:** 1 Python + 1 Swift + 1 QA, one Should at a time, hands-free first.

---

## 8. Corrections to hand back to the PM and CEO

1. R-REG-01 rule: replace with the allow-list rule (F1). The acceptance line stays.
2. CEO gate item 5: allow `settle` = `none` (F2).
3. CEO gate item 3: the expected changed tests are two named tests, not "tests that asserted 0.5" (F3). Gate item 11's protocol
   test must also pass `clients/core/tests/spec.rs` if the new event is chosen (F4).
4. CEO risk 3 and gate report: use `brain_path` to tell the apps apart; `version` cannot (F6).
5. CEO decision 2 needs `task_start.text` to exist (F10). It does not today.
6. CEO section 3.2 step 7: with `none` possible, a pass is also "Brave is open; the page did not change" for step 8.
7. Demo script: freeze the repo tree before the owner starts (F7); say that Ollama keeps the model loaded for 10 minutes after Quit.
8. R-GATE-01 is Swift + protocol + Python, not "message plus log row only" (F5). It stays Must but costs 6 h.
9. R-LOG-02 estimate: 14 h, not "cross-layer small". Cut it first among the log items if time is short, as the CEO's order says.

## 9. Still UNVERIFIED after this review
- Swift build time, Swift test time, and the exact Swift effort for R-LOG-02 (no build run).
- Whether the Rust spec test passes after adding the constant (not run).
- `AVSpeechSynthesizerDelegate` callback details (page not opened).
- How the fork build and 0.2.0 share or fight over macOS permissions and the Keychain item (same bundle id).
- Whether `make test-python`'s `pip install` works offline.
- Whether a stale `client.state.frontmost_app` makes R-BRW-01 miss often in real use (measure in the demo).
- Whether a Quit always ends the brain (code says yes; run gate item 12).
- The agent wall-clock rule of thumb in 7.2.
- All paper facts (the fundamentals note is still missing; none are used here).

## 10. Files touched by this review
Only this file was written: `~/freefall/docs/reliability/30-frappe-feasibility.md`. The scratch copy of the repo is in
a temporary scratch folder outside the repo and can be deleted. `git status` of the repo is unchanged apart from
`docs/reliability/`.
