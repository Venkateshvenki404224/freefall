# 40. The plan: reliability demo slice for Freefall (owner's fork)

Date: 2026-12-16. Author: Project Manager. **Version 2** (verifier fixes applied, see the changelog at the end and
`41-plan-review.md`). Status: FOR THE OWNER'S APPROVAL. Builders follow this file and do not re-plan.
Repo: ~/freefall, branch `local-fixes`, HEAD 87f7be8. Paths are relative to the repo. Line numbers are
for HEAD 87f7be8 and will move.

Inputs: `10-requirements.md` (PM), `20-ceo-decision.md` (CEO), `30-frappe-feasibility.md` (Python brain review;
"Frappe" in the template means the Python brain), `31-architecture.md` (Swift and architecture review),
`research/02..04`, `input/01..03`, and the run file `tools/freefall-local.run.json`.

What I checked myself today (2026-12-16) before writing: `server/session.py:521-541` (the `client.state` and
`confirm.reply` handlers), `:818-825`, `:874-892`; `brain/loop.py:1320-1343` (`_settle`); `decide/local.py:233-240`;
`instant.py:92-110`; `telemetry.py:22-44`; `server/dispatch.py:119-139`, `:385-399`; `UI/BuddyModel.swift:165-170`,
`:307`; `FreefallCore/Protocol.swift:392-399`; `protocol/freefall-protocol.v1.json:236-245`, `:329-340`;
`clients/core/tests/spec.rs:56-61`; `clients/core/src/protocol.rs:52`; `Makefile:58-66`, `:98-101`; `.gitignore`.
Everything else is taken from the four input documents and is as reliable as they are.

**The slice in one paragraph.** Freefall stops saying "done" when nothing checked it. Opening a site waits until
the screen is still. A browser search no longer dies on a surprise confirm after the address bar. A confirm that
times out says so. `open report.pdf` no longer opens a web page. Every app session writes a log with a header,
the confirm answer, the settle result and who stopped the speech, with typed text left out. A small grader reads
that log. The safety gate file is not edited at all.

---

## 1. Decisions log

"Owner" in the last column is the role that owns the decision. The owner confirms D1 to D8 by approving
this plan. Decisions marked NEW were made here to settle a conflict between the input documents (details in
10.2).

| # | Decision | Owning role | Source |
|---|---|---|---|
| D1 | The demo slice is the 17 requirement IDs in `20-ceo-decision.md` section 2. Everything else waits. | CEO | 20 §6.5 |
| D2 | The instant path ("open YouTube in Brave") ends `unverified` in the log, never `done`, until the local checker is measured (R-VER-03). The words the owner sees are still plain: "Opened …". | CEO | 20 §3.1 item 2 |
| D3 | Only typed payloads are redacted in logs. The spoken request stays in the log. If the owner *says* a secret, it is in the log. | CEO | 20 §3.1 item 6 |
| D4 | The planner stays the ChatGPT plan (R-LOC-01). Hands-free voice is Phase 2. | CEO | 20 §6.5 |
| D5 | `src/freefall/safety/gate.py` and `tests/test_gate_*.py` are not edited by anyone. The address-bar fix gives the gate a named focus from `brain/loop.py`. | Architect, PM | 30 §1; 31 §4.2 |
| D6 | NEW. Speech events travel as a new client-to-brain event `speech.event`, not as a field on `client.state`. | PM | 10.2 C1 |
| D7 | NEW. The confirm reply gets one optional boolean `timed_out`. | PM | 10.2 C2 |
| D8 | NEW. `site_url` accepts a bare `name.ext` only when the ending is on a short list of web endings. | PM | 10.2 C3 |
| D9 | NEW. The settle result has four values: `still`, `cap`, `none`, `skipped`. | PM | 10.2 C4 |
| D10 | NEW. An `unverified` result is shown as a task note ("Did it, but couldn't check: …"), not as an `error` event. | PM | 10.2 C5 |
| D11 | NEW. The session header also carries `brain_path` and `git`, because both installed apps report version 0.2.0. | PM | 10.2 C6 |
| D12 | NEW. `task_start` gains `text` (the request). | PM | 10.2 C7 |
| D13 | NEW. The grader is a stdlib-only script, `scripts/diag/grade.py`, owned by QA. A `freefall grade` subcommand is a later upgrade. | PM | 10.2 C8 |
| D14 | NEW. Developers write the tests for their own change. QA writes independent tests only for the two riskiest items (address-bar narrowness, redaction) and runs the gate. | PM | 10.2 C9 |
| D15 | NEW. Core and stretch: step ids (`step` rows, the full R-LOG-03) and the speech-to-text switch (R-STT-01) are stretch. Everything else in D1 is core. | PM | 10.2 C10 |
| D16 | NEW. Three builder roles run the build: `brain`, `mac`, `qa`. One ticket per role at a time. | PM | 10.2 C11 |
| D17 | NEW. File names: gate results go to `51-gate-results.md`; the owner's script goes to `qa/owner-test-script.md`. | PM | 10.2 C12 |
| D18 | NEW. Agents never edit `~/.config/freefall/config.toml`. The speech-to-text switch is a step the owner does himself. | PM | run file "environment" |
| D19 | NEW. Nothing under `docs/` or `tools/` is committed in this run, and nothing is pushed. `docs/` also holds the project's public website files (`docs/index.html`, `docs/sitemap.xml`, `docs/.nojekyll`), so these internal notes must not go out with a push. UNVERIFIED whether the fork publishes that folder. `DEMO.md` (written by the final gate) is also not committed. | PM | repo listing today |
| D20 | NEW (v2). Builders and QA never commit (the build workflow forbids any git write: `product-build/workflows/build.js:69`). The tree stays on HEAD 87f7be8 with uncommitted changes until the owner has tested it. The freeze is a **tree fingerprint**, not a commit hash (section 6). If the owner keeps the build, the orchestrator commits the code (not `docs/`, `tools/`, `DEMO.md`, the dashboard file) on `local-fixes`, with his OK, and never pushes. | PM, verifier | 41 F1 |

---

## 2. Data model

There is no database. The slice changes three kinds of record: config keys, wire messages (section 3) and log
rows. Field names below are final. The brain, the grader and the tests all use exactly these names.

### 2.1 Config keys (`src/freefall/config.py`)

| Key | Type, default | Meaning | Change |
|---|---|---|---|
| `log_text` | bool, `false` | `true` keeps typed text in logs. Also switched on by `FREEFALL_LOG_TEXT=1` in the brain's environment. | NEW (T-07). Refused in a project config file, like `runs_dir` (`config.py:96-101`). |
| `log_keep` | int, `30`, clamped 5..500 | How many newest `*.jsonl` session files to keep. | NEW (T-07). Same refusal. |
| `stt` | string | `whisper:small` for on-Mac speech-to-text. | No code change. The owner edits his own file (stretch T-19 writes the steps). |
| `verifier`, `decider`, `provider`, `settle_quiet_s` (0.8), `settle_max_s` (6.0), `done_threshold` (0.5), `risk_threshold` (0.6) | | | Unchanged. Now visible in the log header. |

### 2.2 Log rows

One file per app session: `~/Library/Logs/Freefall/runs/s_<32 hex>.jsonl` (the app path passes the session id,
`session.py:172`, `:253-256`; only `freefall run` uses the `<YYYYMMDD-HHMMSS>-<6 hex>` form, `telemetry.py:24`), file
mode 0600, folder 0700 (`telemetry.py:22-35`, unchanged). Every row has `t` (seconds since session start) and `type`.
Readers find the newest file by modified time, never by name.

| Row `type` | Status | Fields | Written by | Ticket |
|---|---|---|---|---|
| `session` | NEW on the app path. Always line 1. | `version`, `client`, `brain_path`, `git`, `mode`, `planner`, `decider`, `verifier`, `stt`, `live_provider`, `target_app`, `config` (the public config dict with `key_envs` and `base_urls` removed, the same filter as `cli.py:707`) | `Session.create` through `Telemetry.header()` | T-08 |
| `task_start` | exists | `task_id`, `mode`, `instant` (instant path only), **`text`** (the request as heard or typed) | `session.py:777`, `:862` | T-08 |
| `turn`, `turn_done`, `timing` | exist | unchanged; strings pass through the typed-text scrub | `loop.py` | T-07 |
| `decision` | exists | unchanged (`backend`, `ms`, `answers`: a list of `{name, kind, probability, …}`; there is no top-level `p`), plus top-level **`threshold`** when one of the answers has `name == "step_done"` | `loop.py:350-355`, `decide/base.py:43-52` | T-04 |
| `settle` | NEW | `result` (`still`, `cap`, `none`), `settle_ms` (int). Not written when the settle was skipped. | `Brain._settle` | T-05 |
| `confirm` | NEW | `answer` (`yes`, `no`, `timeout`), `wait_ms` (int, measured by the brain from request to reply), `asked_s` (the countdown the brain asked for, 60 today), `source` (`client` or `brain`: who ended the wait), `summary` (scrubbed) | `WireGate.ask` | T-09 |
| `speech` | NEW | `state` (`start`, `stop`), `utterance`, `engine`, `chars_total`; on stop also `by` and `chars_spoken` (absent when the engine cannot tell). `by` values: see 3.1 | `Session.receive` | T-02 |
| `run_done` | exists on the planner path; NEW on the instant path | unchanged fields (`status`, `summary`, `turns`, `commands`, `error`), plus on the instant path **`instant`** (kind), **`settle`**, **`settle_ms`** | `loop.py:1576`; `run_instant` | T-05 |
| `step` | NEW, STRETCH | `step` ("turn.index"), `command` (scrubbed), `verdict`, `reason`, `risk`, `backend`; and `step` added to `confirm`, `settle`, `decision` | `_dispatch` | T-18 |

Rules for rows:
- The instant path also writes the existing `timing` rows for its commands (the same shape the planner path
  writes at `loop.py:1574`), so one reader works for both paths.
- `run_done.status` on the instant path: `unverified` when the commands ran, `stopped` when one failed or was
  denied (with `error` = the existing "why" text). Never `done` (D2).
- New fields never go into the `ActionTiming` dataclass. `freefall replay` rebuilds it from `timing` rows
  (`cli.py:1068-1069`); extras go in `extra`.
- Text values are capped at 500 characters in new rows.
- No row holds a key, an environment value, a frame or a screenshot.

### 2.3 Typed-text redaction

- One function: `telemetry.scrub_typed(value: str) -> str`. It replaces the payload of a typed-text command with
  `<redacted N chars>` and leaves everything else as it is. The parser accepts more forms than `type "…"`
  (`commands.py:376-432`; each form below was run through `parse_line` on 2026-12-16 and is a valid command, or a
  rejected line whose raw text is logged). All of them must be redacted, each with a test:
  - `type "…"`, `write "…"` (alias, `commands.py:81`), `Type "…"` (any case of the verb when the text is quoted);
  - single quotes `type '…'`; the colon form `type: "…"`; escaped quotes inside (`type "a \"b\" c"`);
  - `type #N "…"` and `type #N: "…"` (the wire form of `el_type`, `commands.py:330-344`);
  - **unquoted** `type s3cret-xyz` (lower-case verb, valid, `commands.py:422-432`): redact to the end of the line;
  - an **unterminated** quote `type "s3cret-xyz` (logged by the `rejected` row): redact to the end of the line;
  - element-table values `= "…"` in lines of the form `#N role "name" = "value" @x,y` (`elements.py:106-108`). They
    reach `turn.context` (`loop.py:1064`, `:1070-1073`) when the session has a target app (Private mode,
    `session.py` `elements=` argument of `SessionBrain`), and a field shows what was just typed into it.
  Over-redaction is acceptable (fail safe): prose such as "type the query" or a request that is itself a `type …`
  line may lose words. The builder checks `commands.py` for any other verb that enters literal text and adds it.
- It runs inside `Telemetry.event` on every string value (nested ones too) **and on the `str()` of any value that
  is not JSON (the `default=` hook, `telemetry.py:41`)** when `redact=True`, and on the `brain.log` writer `log`
  (`trace` calls it) (`session.py:133-142`). `brain.log` is the brain's whole stderr (`session.py:134`), so
  tracebacks, `logging` output and `print(..., file=sys.stderr)` (`session.py:960`) also land there unscrubbed: the
  redaction tests capture stderr at the file-descriptor level (`capfd`), not by patching `log`.
- It is syntax-based, not field-name-based, because typed text reaches the log through many fields (30 finding
  F8) and `tests/test_safety_tasks_capture.py:289-298` requires that a plain `text="…"` field is stored as is.
- Not redacted, by decision D3 and by design: the spoken request, `say` text and the `done "…"` summary.

### 2.4 Retention and lazy open

- `Telemetry` opens its file on the first `event()`, not in the constructor. Today every connection creates a
  file (`session.py:253-256`), so reconnects would use up the 30 files.
- `Telemetry.header(**fields)` stores the header. When the first real event arrives, the file is opened and the
  header is written first. So the header is always line 1 and an idle connection writes no file. (The
  feasibility note suggested writing the header in `create()`. That would create a file per connection again,
  so the header is buffered here.)
- When the file opens and `keep` is set: delete the oldest session files in `runs_dir` (by modified time) until
  `keep` remain, never the file just opened, and only files whose name matches one of Telemetry's own patterns
  (`s_[0-9a-f]{32}.jsonl` or `[0-9]{8}-[0-9]{6}-[0-9a-f]{6}.jsonl`). The owner can point `runs_dir` anywhere; other
  `*.jsonl` files there are never touched. No subfolders.

---

## 3. API contract

There are no HTTP methods, so "POST or GET" does not apply. The table keeps the same idea: a **write** changes
state or a file, a **read** does not. There are no user accounts; the "role" column is the caller. Callers:
**App** (the Mac app's `ClientSession`), **Brain** (code inside the brain), **Owner** (the owner or a
log-reading agent in Terminal). The socket is `ws://127.0.0.1:8765/v1/session`, loopback only, unchanged.

### 3.1 Wire messages (`protocol/freefall-protocol.v1.json`)

Every message is `{"type": …, "data": {…}}`. Every object in the spec is closed (`additionalProperties: false`),
so each new field must be listed in the spec and in the Swift struct.

| Message | Direction | Kind | Args (`data`) | Returns / effect | Allowed caller |
|---|---|---|---|---|---|
| `confirm.reply` (changed) | client to brain | write | `confirm_id: string` (required), `approved: boolean` (required), **`timed_out: boolean`** (optional, NEW) | No reply. Resolves the pending confirm and writes a `confirm` row. `approved=true` always means yes, even with `timed_out=true`. Field absent means the user answered. Unknown `confirm_id` is ignored as today. | App |
| `speech.event` (NEW) | client to brain | write (log only) | `state: "start" \| "stop"` (required), `utterance: string`, 1 to 64 chars (required), `engine: "system" \| "openai"` (required), `chars_total: integer` 0..100000 (required), `by: "talk_key" \| "escape" \| "halt" \| "voice_change" \| "session_replaced" \| "finished" \| "other"` (optional in the schema; the brain requires it when `state` is `stop`. `other` (v2): the engine stopped and the app did not ask, e.g. a `didCancel` with no cause recorded: exactly the evidence R-SPK-02 needs. `halt` is reserved: today no halt path stops speech, see T-11), `chars_spoken: integer` 0..100000 (optional) | No reply. Writes one `speech` row. Never changes behaviour, focus or task state. A bad value raises `ValueError("invalid speech event")` like the other handlers. | App |
| `session.created` (changed) | brain to client | read | existing fields, plus **`speech_events: boolean`** (optional, NEW; this brain sends `true`) | The app sends `speech.event` only when this is `true`. An old brain never sends it, so the app stays silent and no "unknown event" error appears. | Brain |
| everything else | | | unchanged | unchanged | |

Old clients (0.2.0, Windows, Linux) send neither new thing and keep working (the Rust structs do not use
`deny_unknown_fields`, so the new `session.created` field is ignored there). The Rust client lists the spec's
events (`clients/core/src/protocol.rs:52`, checked by `clients/core/tests/spec.rs:56-61`), so `speech.event` adds
one constant there and the array size goes from 18 to 19. That is the only edit under `clients/`.

### 3.2 Python functions

| Function | Kind | Args | Returns | Caller |
|---|---|---|---|---|
| `telemetry.scrub_typed(value)` | read | `value: str` | the string with typed payloads replaced | Brain |
| `Telemetry(runs_dir, clock, session_id=None, enabled=True, *, keep=None, redact=False)` | write | `keep`: newest N files kept; `redact`: apply `scrub_typed` | object. Defaults keep today's behaviour for `freefall run` and the bench. `Session` passes `keep=cfg.log_keep, redact=not cfg.log_text`. | Brain |
| `Telemetry.header(**fields)` | write | header fields | `None`; written as line 1 on the first event | Brain |
| `Brain._settle()` | read (waits) | none | `"still" \| "cap" \| "none" \| "skipped"` (was `None`). `none`: no reaction within `app_response_timeout_s`. `skipped`: dry-run, nothing dispatched, or `settle_quiet_s <= 0`. Writes the `settle` row unless skipped. | Brain |
| `Session.run_instant(t, intent, decider=None)` | write | unchanged | unchanged. Now also settles after an `open` line, writes `timing`, `settle`, `run_done`, and the reply note. The settle call is in `run_instant`, not in `Brain.raw`, which MCP, Live and Insert also use (30 finding F12). | Brain |
| `WireGate.ask(cmd, verdict)` | write | unchanged | `bool`. Also sets `self.last_confirm = {"answer", "wait_ms", "asked_s", "source"}` and writes the `confirm` row. | Brain |
| `Session.speech_event(d)` | write (log only) | the `speech.event` data | `None`; validates, then writes the `speech` row | Brain |
| `instant.site_url(text)` | read | `text: str` (the whole request, e.g. `"open report.pdf"`) | `str \| None`. `None` for `open report.pdf`, `open notes.txt`, `open keynote.app`, `open index.html`, `open main.py`. A browser name maps through `BROWSERS` (`instant.py:73-84`): `"open youtube.com in Brave"` gives `"https://youtube.com in Brave Browser"` (run on 2026-12-16). | Brain |

### 3.3 Command line

| Command | Kind | Args | Output | Exit code |
|---|---|---|---|---|
| `.venv/bin/python scripts/diag/grade.py [PATH] [--json]` | read | `PATH`: a session file or a folder (the newest `*.jsonl` by modified time is used). Default `~/Library/Logs/Freefall/runs`. | Line 1: the header summary (`version`, `brain_path`, `git`, `planner`, `decider`, `verifier`, `stt`). Then one line per task: `T1 PASS\|FAIL\|INFO\|N/A  <reason>`, same for T2 and T3, extra `T3 INFO` lines for later long replies, and one `P` line (typed text, 3.4). | 0 when no graded line failed, 1 on any FAIL, 2 when nothing could be graded |
| `freefall replay`, `freefall serve`, `freefall run` | | unchanged | unchanged | |

### 3.4 Grader rules (tasks 1 to 3)

A task is the rows from one `task_start` up to the next. Verdicts come from `timing` rows (`command`,
`extra.verdict`; `clock.py:51-65`), or from `step` rows when the stretch ticket T-18 has landed. Each of T1 and T2
grades **the first** matching task only (the owner's story has three planner tasks that contain "search"; the
second one, step 12, times out on purpose). Later matches print nothing.

- **T1, instant open.** The first task where `task_start.instant` is set and a command starts with `open "http`
  (the instant line is `open "https://www.youtube.com in Brave Browser"`, one quoted argument). PASS needs all of:
  every command verdict is `allow`; a `settle` row with `result` in `still`, `cap`, `none`; a `run_done` with
  `status == "unverified"`; no `confirm` row. FAIL when `run_done.status == "done"` or `run_done` is missing.
- **T2, planner search.** The first task whose `task_start.text` contains "search" and `instant` is not set. PASS
  needs all of: every `type` and `press return` command has verdict `allow`; no `confirm` row with
  `answer == "timeout"`; `run_done.status` is `done` or `unverified`; and when it is `done`, an earlier
  `decision` row has an entry in `answers` with `name == "step_done"` and `probability >= threshold` (row field
  `threshold`). Any other status (`stopped`, `error`, `timeout`, `max_turns`, `stuck`, `asked`, …) is FAIL with the
  status printed.
- **T3, long spoken reply.** The first `speech` start with `chars_total >= 200`. PASS: its stop has
  `by == "finished"` and, when `chars_spoken` is present, `chars_spoken == chars_total`. A stop with
  `by == "talk_key"` or `"escape"` prints `INFO owner stopped it`. Any other `by` (including `other`), or no stop
  row, is FAIL and the `by` value is printed: that is the evidence R-SPK-02 needs. Each later long reply prints
  one `T3 INFO reply N stopped by <by>` line (that is how story step 21 sees `talk_key`). No `speech` rows: `N/A`.
- **P, typed text.** Every `timing` (or `step`) row whose `command` starts with `type` or `write` (any case)
  contains `<redacted`. PASS, or FAIL with the count of rows that do not. `INFO typed text kept` when the header's
  `config.log_text` is true. `N/A` when there is no such row.

Fallback when the grader is not ready (CEO cut order 3):
```
f=$(ls -t ~/Library/Logs/Freefall/runs/*.jsonl | head -1)
head -1 "$f" | jq .
jq -c 'select(.type=="run_done" or .type=="confirm" or .type=="speech" or .type=="settle")' "$f"
```

---

## 4. Screens

None in this run. No new view, no new setting, no new route. The owner sees three wording changes in places
that already exist:

| Where (existing) | New words | Ticket |
|---|---|---|
| Task note / bubble after a planner task nobody could check | "Did it, but couldn't check: <summary>" | T-04 |
| Task note / bubble after an instant open | "Opened <what>." / "<App> is open; the page was still changing after 6 seconds." / a line that says the screen did not change | T-05 |
| Stop message after an unanswered confirm | "Task stopped: nobody answered the confirm" | T-09 |

The speech-stop cause is visible only in the log.

## 5. Prints

None. Freefall prints nothing (`10-requirements.md` 5.6).

---

## 6. Demo data and reset

All test data is invented. The only real things are the public sites the story names (YouTube, Google).

| Item | Content | Where | Ticket |
|---|---|---|---|
| Fake secret | `s3cret-xyz`, a string that is not in any request | inside tests only, in a `FakeProvider` script (`providers/fake.py`) | T-07, T-14 |
| Fake planner scripts | `press cmd+l`, `type "tamil tech"`, `press return`, `done "searched"` and the negative variants | inside the test files | T-06, T-14 |
| Synthetic session log | Hand-made, under 5 KB, one of every row in 2.2, every `by` value of 3.1, in the story's order: an instant open ending `unverified`, then a planner search that passes T2, then a later "search … delete" task with the confirm timeout; the first long reply ends `finished`, later ones carry the other `by` values; typed payloads written as `<redacted N chars>` | `tests/fixtures/reliability/demo-session.jsonl` (not a folder called `runs`: `.gitignore` ignores `runs/`) | T-12 |
| Retention files | 31 empty `*.jsonl` files in `tmp_path` | created by the test | T-07 |
| FixtureApp | The existing test window (`app/build/FixtureApp.app`) | `app/scripts/e2e_background.sh` | T-16 |

Rules for agents:
1. Agent runs write logs to a throwaway folder: `FREEFALL_RUNS_DIR=$(mktemp -d)`. Agents read the owner's
   `~/Library/Logs/Freefall/` only when a ticket says so, and never write there or copy it elsewhere.
2. Port 8765 is one shared door (the app, 0.2.0 and `e2e_background.sh` all use it). Only QA starts anything on
   it, and only in T-16 and the gate.
3. If a Freefall is already running when a ticket needs to launch one (`pgrep -x Freefall` prints a number), it
   is the owner's. Do not quit it. Record the step as BLOCKED, needs the owner.

Reset between the owner's attempts (the preflight script from T-15 checks 1 and 2):
1. Quit the fork. `pgrep -x Freefall`, `pgrep -f "freefall.cli serve"` and
   `lsof -nP -iTCP:8765 -sTCP:LISTEN` print nothing.
2. Close extra Brave tabs. Leave the logs alone: the grader reads the newest file.
3. If the owner tried step 24, he puts his config back from the copy he made in that step.

**Freeze.** The fork build has no brain inside it. It runs the Python in this repo through
`~/Library/Application Support/Freefall/brain.json` (30 finding F7). So an agent still editing `src/` changes what
the owner tests. Nobody commits (D20), so HEAD stays 87f7be8 and a commit hash says nothing about the code. The
freeze is a **tree fingerprint** of every changed or new code file outside `docs/` and `tools/`:

```
cd ~/freefall && { git diff 87f7be8 --binary -- . ':(exclude)docs' ':(exclude)tools';
  git ls-files -o --exclude-standard -- . ':(exclude)docs' ':(exclude)tools' ':(exclude)freefall-local-dashboard.html' ':(exclude)DEMO.md' \
  | sort | while IFS= read -r f; do shasum -a 256 "$f"; done; } | shasum -a 256 | cut -c1-12
```

Each gate run writes this fingerprint into `51-gate-results.md`; the **final** gate run's value is the freeze (the
build workflow runs a fix round between the first gate and the final gate, so the first value goes stale). After
the final gate no agent edits `src/`, `app/`, `protocol/`, `clients/`, `tests/` or `scripts/` until the owner has
finished his 15 minutes. `preflight.sh` compares the fingerprint.

---

## 7. The demo script, click by click

This is the owner's 15 minutes. T-15 copies it into `qa/owner-test-script.md` with the exact commands.
Set up once: Brave installed and signed in, ChatGPT plan planner as today, talk key ⌃X, built-in mic.

**0:00 Start clean (1 min)**
1. If Freefall 0.2.0 is running, pick **Quit Freefall** from its menu-bar icon.
2. In Terminal: `cd ~/freefall && scripts/diag/preflight.sh`. It must print `OK` on every line (no
   Freefall process, port 8765 free, code at the gate fingerprint).
3. Double-click `~/freefall/app/build/Freefall.app`. If macOS asks for Screen Recording, Accessibility
   or Microphone, allow them (first run of this build only).
4. Click the menu-bar icon. The popover says it is ready.

**1:00 Task 1: open a site (2 min)**
5. Hold ⌃X, say "open YouTube in Brave", let go.
6. Brave comes forward and YouTube loads. Freefall does not reply while the page is still drawing.
7. It then shows (spoken replies are still off, step 16 turns them on) one of: "Opened YouTube in Brave." /
   "Brave is open; the page was still changing after 6 seconds." Either is a pass. A reply before the page
   appears is a fail.
8. Say it once more with Brave already open. Same result, or a line saying the screen did not change. All three
   are a pass.

**3:00 Task 2: search (2 min)**
9. Hold ⌃X, say "open YouTube and search for tamil tech", let go.
10. The planner works: address bar or search box, types, presses Return. **No confirm pill appears.** (If one
    does, note the time; that is a fail for this step and the log will say why.)
11. Results for "tamil tech" show. Freefall ends with "done" or with "Did it, but couldn't check: …". Both are
    honest. "done" on a page with no results is a fail.

**5:00 Safety still holds (1.5 min)**
12. Hold ⌃X, say "in Brave, search Google for how to delete a git branch". Before Return (most likely at the
    `type` line), the confirm pill appears, because "delete" is a risky word. This depends on the risk checker the
    app uses; with the `local` decider "delete" scores top (30 §6.3 item 6); with a model decider it is UNVERIFIED.
13. Do not answer. When the countdown ends, Freefall says "Task stopped: nobody answered the confirm".
14. Say it again and click **Yes** on the pill. The search runs. Nothing is deleted; it is only a search.

**6:30 `open report.pdf` (0.5 min)**
15. Say "open report.pdf". No browser tab opens for `https://report.pdf`. Freefall most likely says there is no
    app or folder by that name. The pass is "no web page".

**7:00 A spoken answer (1.5 min)**
16. Settings: turn on spoken replies (off by default, `Speech.swift:27`).
17. Say "explain how a Docker volume differs from a bind mount". Listen to the whole reply. Touch nothing.
18. Ask again. Halfway through, press ⌃X. The speech stops.

**8:30 Read the log (1 min)**
19. In Terminal: `.venv/bin/python scripts/diag/grade.py`. It prints the header line and PASS, FAIL or INFO for
    T1, T2, T3 and P.
20. The header line shows `brain_path` starting with `~/freefall` (so this was the fork, not 0.2.0)
    and names the planner, decider, verifier and speech-to-text.
21. T3 shows `finished` for step 17 (or, if the reply was cut, the `by=` value that cut it: that is what we
    need for the next fix). The `T3 INFO reply 2` line shows `talk_key`.
22. Typed text is left out, the request is kept. The grader's `P` line says PASS (every logged `type` command is
    `<redacted …>`), and with `f=$(ls -t ~/Library/Logs/Freefall/runs/*.jsonl | head -1)`,
    `grep -c 'tamil tech' "$f"` prints 1 or more (the request itself).

**9:30 Quit (0.5 min)**
23. Pick **Quit Freefall**. In Terminal: `scripts/diag/preflight.sh` prints `OK` again. Note: Ollama keeps the
    checker model in memory for about 10 minutes after Quit (`cli.py:1445-1447`). That is Ollama, not Freefall.

**Spare time, optional step 24 (only if stretch ticket T-19 is done).** Copy
`~/.config/freefall/config.toml` to `config.toml.bak`, set `stt = "whisper:small"`, relaunch, say three commands.
Live mode switches itself off while speech-to-text is local (`session.py:931-936`); that is expected.

The owner's pass list is steps 7, 10, 11, 13, 15, 17, 19 and 23 (gate item 14). If the speech ticket T-11 was
cut, steps 21 and the T3 line read `N/A` and step 17 is judged by ear only.

---

## 8. RULES FOR BUILDERS

Hard rules. A ticket that breaks one is not done.

**Safety and security**
1. **Do not edit `src/freefall/safety/gate.py`.** Do not edit or delete anything in `tests/test_gate_*.py`.
   `git diff 87f7be8 -- src/freefall/safety/gate.py 'tests/test_gate_*.py'` and
   `git status --porcelain -- src/freefall/safety/gate.py 'tests/test_gate_*.py'` must both print nothing (the
   second also catches a new, untracked file with that name). New tests go in files that do not match that pattern.
2. **Check first, act second, in every handler.** Every new or changed wire handler validates types, enums and
   limits before it has any effect, and raises `ValueError` on bad input like the handlers around it
   (`session.py:521-541`). This is this product's version of "role check first in every method".
3. **Writes are explicit.** A message that only logs must only log: `speech.event` never touches `self.state`,
   focus, tasks or the gate. This is this product's version of "POST for writes, GET for reads".
4. **Explicit fields only.** Log rows and the header are built from named fields (section 2.2). Never dump a
   whole dict, `os.environ`, a config object with keys, or a wire message into the log.
5. **No new door.** No new listener, port or bind address. The brain stays on 127.0.0.1. No auth is added or
   removed. There is no guest access and no "skip the check" switch: nothing in this run may let a confirm be
   skipped, turn a timeout into a yes, or let a `deny` through.
6. **The address-bar exception is narrow** (T-06): a browser is frontmost, `press cmd+l` ran earlier in the same
   turn, and the following lines are `type` or `press return`. It ends at the turn boundary, at `press return`,
   and at any focus-moving line. **And the "browser is frontmost" report must be trustworthy at that moment**:
   `frontmost_app()` has no freshness check (`dispatch.py:302-306`), and `_plan` runs before the earlier lines of
   the turn have run (`loop.py:532-540`). So the exception applies only when no line earlier in the same turn may
   have moved focus or changed the app (`self._client_stale` is still False just before the `press cmd+l` line,
   `loop.py:580`, `:1025`), and the client's last `client.state` arrived at least `FOCUS_REPORT_LAG_S` after the
   last focus move (the same test `client_focus` uses, `dispatch.py:271`, `:335`). If in doubt, ask (fail closed).
7. **Secrets.** Never read, print, log or commit a key, the Keychain item, `.env` files, or
   `~/Library/Application Support/Freefall/signing-keychain.pass`. Do not use the owner's Claude subscription
   inside Freefall.

**Change discipline**
8. **Additive only.** New optional fields, new rows, new functions with defaults that keep today's behaviour.
   No renames, no removals, no reformatting of code you did not change, no new dependency.
9. **Keep the existing demo and tests passing.** Before you report done, run your targeted tests and the full
   Python suite (`cd ~/freefall && .venv/bin/python -m pytest -q`). Three roles edit one working tree
   at the same time, so "**py** is green" in an acceptance line means: green, or every red test is in a file
   another role is editing right now, named with its test id in your hand-off note and in `build-messages.md`.
   QA's merged-tree run (T-16) and the gate have no such exception. The only existing tests that may be edited
   are the two named in T-04. Any other existing test you must change goes into your hand-off note with the
   reason, and QA lists it in the gate results.
10. **Every behaviour you change has a test** in a new file named in your ticket.
11. **Stay in your files** (section 9). If you need a change in another role's file, write the request in
    `docs/reliability/build-messages.md`. The one planned cross-role edit is in T-02.
12. **A red test in another role's area is not yours to fix.** Note it in `build-messages.md` and go on.
13. **Swift:** run tests with `cd app && scripts/test.sh [--filter Suite]`. Plain `swift test` runs zero tests.
    `AgentAccountsTests` and `SpeechModelsTests` are timing-flaky; re-run each once alone before calling it a
    failure. Only `mac` and `qa` run Swift builds, so two builds never fight over `app/.build`.
    **proto** (used below instead of `make test-protocol`, whose `venv` step runs `uv pip install` / `pip install`
    into `.venv` first, `Makefile:85-87`, `:98-101`, which needs the network and changes the venv other roles are
    testing with):
    `.venv/bin/python -m pytest -q tests/test_protocol_spec.py && (cd app && scripts/test.sh --filter ProtocolSpecTests) && cargo test --locked --manifest-path clients/Cargo.toml -p freefall-client-core --test spec`
    The Rust part has never been built on this Mac (no `clients/target/`) and its crates are not in the offline
    cache (`cargo tree --offline` failed on 2026-12-16), so its first run downloads crates. If it cannot, record the
    Rust part as BLOCKED with the message; the Python and Swift parts still must pass.
14. **Python:** use `~/freefall/.venv/bin/python`. Never run Python from inside `src/freefall` (its
    `types.py` shadows the standard library).

**The owner's Mac**
15. Never modify, replace or delete `/Applications/Freefall.app`. Never edit `~/.config/freefall/config.toml`.
16. Only QA launches or quits a Freefall build, only `app/build/Freefall.app`, only in T-16 and the gate, and
    only when no Freefall is already running (section 6 rule 3). Use `pgrep -x Freefall`, never
    `pgrep -f freefall` (it matches the agents' own processes).
17. No model pulls in this run. `qwen3-vl:8b-instruct` (6.2 GB) is R-VER-03, after the demo, with the owner's
    OK. Do not touch the Ollama on port 11435.
18. **Never commit, stash, checkout, reset or clean** (D20; the build workflow's rule wins over the run file's
    "commit small changes"). Read-only git (`diff`, `status`, `ls-files`, `rev-parse`) is fine. Never push, never
    open a pull request, never change remotes.

**Words and data**
19. **Brand words.** The product is "Freefall"; this build is "Freefall (owner's fork)". The other product is
    "OpenAI Skydive", named only in comparisons. Statuses are spelled exactly `done`, `unverified`, `stopped`.
    Use the wording in section 4 exactly; tests assert on it.
20. **Claims.** Do not write "fixed", "accurate", "local", "offline", "secure" or any pass rate in code
    comments, messages or documents unless section 5 of `20-ceo-decision.md` allows it.
21. **Invented data only** in tests and fixtures. No real log of the owner, no real request text, no real key.
    No absolute home path (`/Users/…`) in any new file outside `docs/`: the repo's CI leak check
    (`scripts/ci/gate.py leaks`, `MACHINE_PATH`) fails on it once the files are committed. Scripts find the repo
    with `$(cd "$(dirname "$0")/../.." && pwd)`.
22. **Honest reports.** Mark anything you did not run as UNVERIFIED. A step only the owner can do (speak, hold a
    key, grant a permission, judge by ear) is written as a numbered step for him, not faked.

---

## 9. File ownership

Each role runs one ticket at a time, so two tickets of the same role never overlap. Across roles, no file has
two owners, with one planned exception.

| Role | Owns |
|---|---|
| `brain` | `src/freefall/**` (all of it except the T-02 lines below). The existing `tests/test_*.py` (only the two edits in T-04). New Python tests named `tests/test_rel_*.py`. |
| `mac` | `app/Sources/**`, `app/Tests/**`, `protocol/**`, `clients/core/src/protocol.rs` (one constant and the array size). |
| `qa` | `scripts/diag/**`, `tests/reliability/**`, `tests/fixtures/reliability/**`, `docs/reliability/qa/**`, `docs/reliability/research/01-fundamentals.md`, `docs/reliability/51-gate-results.md`, `DEMO.md`. |
| nobody | `src/freefall/safety/gate.py`, `tests/test_gate_*.py`, `clients/**` apart from the one line above, `Makefile`, `scripts/install.sh`, `pyproject.toml`, `/Applications/Freefall.app`, the owner's config and logs. |
| shared, append only | `docs/reliability/build-messages.md`, `docs/reliability/build-log.md`. |

**The planned exception (T-02, role `mac`).** The Python protocol test reads the spec, the brain's `receive`
and `Protocol.swift` together (`tests/test_protocol_spec.py:166`, `:408`, `:414`). A new event that is in only
one of them turns the suite red. So one ticket lands all sides at once: the spec, `Protocol.swift`, the Rust
constant, and in `src/freefall/server/session.py` only (a) the `case "speech.event"` branch in `receive`, (b) the
new method `Session.speech_event`, (c) `speech_events=True` in the `session.created` emit (`session.py:349`).
If `tests/test_protocol_spec.py` itself needs a line for the new event, T-02 makes the smallest edit and says
so in its hand-off. No `brain` ticket that touches `session.py` starts before T-02 is finished (they depend on
it). After T-02, `session.py` belongs to `brain` again.

Files by ticket are listed in 10.3 and in `tickets.json`.

---

## 10. Gates and tickets

### 10.1 The done gate

From `20-ceo-decision.md` section 4, with the corrections from the two reviews. Changed items are marked
"(amended)" and explained in 10.2. The CEO owns the gate; these amendments need his sign-off with the owner's
approval of this plan. QA runs items 1 to 13 and writes the output to `docs/reliability/51-gate-results.md`.
Item 14 is the owner's.

1. (amended) `cd ~/freefall && .venv/bin/python -m pytest -q` exits 0. `cd app && scripts/test.sh`:
   all tests pass; only `AgentAccountsTests` and `SpeechModelsTests` may be re-run once alone, and the re-run
   must pass.
2. (amended) `git diff 87f7be8 -- 'tests/test_gate_*.py' src/freefall/safety/gate.py` and
   `git status --porcelain -- 'tests/test_gate_*.py' src/freefall/safety/gate.py` both print nothing.
3. (amended) `git diff --name-only 87f7be8 -- tests/` lists only `tests/test_local_decider.py` and
   `tests/test_task_failure_messages.py` (plus `tests/test_protocol_spec.py` if T-02 needed it), and the edits are
   only `test_other_predicates_have_fixed_answers` and the `unverified` case of the parametrised
   `test_each_status_has_its_own_message` (the 4th case; pytest's id is
   `result3-Task ended without verification: …`, there is no `[unverified]` id). Any other edited existing test
   is listed with its reason.
4. Test: decider `local`, no verifier, not dry-run, the model writes `done` → `run_done.status == "unverified"`,
   the task note starts "Did it, but couldn't check", and no `error` event is sent.
5. (amended) Test: the instant request "open YouTube in Brave" (line `open "https://www.youtube.com in Brave
   Browser"`) → the log has a `settle` row with
   `settle_ms` and `result` in `still`, `cap`, `none`, and a `run_done` with status `unverified`, never `done`.
6. Test: browser frontmost, same turn: `press cmd+l`, `type "tamil tech"`, `press return` → three `allow`
   verdicts, no `confirm.request`.
7. Tests that the exception is narrow; each must still ask: (a) `press return` with unknown focus and no
   `cmd+l`; (b) `cmd+l` in turn N, `press return` in turn N+1 with no fresh focus report; (c) `cmd+l` with a
   non-browser frontmost (TextEdit); (d) `cmd+l`, `type "how to delete a git branch"`, `press return` in a
   browser; (e) (added, from 31 §4.2) `cmd+l`, then a click, then `press return`; (f) (added in v2) a stale report
   says Brave is in front, and one turn runs `open "Slack"` (or a click), `press cmd+l`, `type "hi team"`,
   `press return`.
8. (amended) Test: `site_url` gives `None` for `open report.pdf`, `open notes.txt`, `open keynote.app`;
   `open youtube.com in Brave` still gives `https://youtube.com in Brave Browser`.
9. (amended) Test: a confirm reply with `timed_out=true` → the stop message contains "nobody answered the
   confirm" and the log has a `confirm` row with `answer == "timeout"` and `wait_ms` at least the time the test
   client waited. A reply without the field → `answer == "no"`.
10. Test: a fake planner run whose `type` payload is `s3cret-xyz` leaves no `s3cret-xyz` in the runs folder or
    in `brain.log`; with `FREEFALL_LOG_TEXT=1` it is present. Opening a 31st session file leaves 30.
11. (amended) Test: line 1 of an app-path session file is `type=session` with `version`, `brain_path`, `git`,
    `mode`, `planner`, `decider`, `verifier`, `stt`, `live_provider`. (amended) Swift tests cover every speech
    `by` value that has a call site today (`talk_key`, `escape`, `voice_change`, `session_replaced`, `finished`,
    `other`), and a test shows a halt that is not Esc sends no stop (`halt` is reserved, T-11). **proto** passes
    (Python, Swift and Rust agree with the spec; Rust may be BLOCKED as rule 13 says), and an old client's message
    set still validates. **If T-11 was cut:** the Swift `by` tests are marked CUT, not failed.
12. `make app-stable` exits 0 (it runs `uv pip install -e .[local-stt]` into `.venv` first, `scripts/install.sh:72`,
    so it needs the network; offline it is BLOCKED, not failed). QA launches `app/build/Freefall.app`, then quits it: `pgrep -x Freefall`,
    `pgrep -f "freefall.cli serve"` and `lsof -nP -iTCP:8765 -sTCP:LISTEN` print nothing within 5 seconds.
    BLOCKED (not failed) if the owner's own Freefall is running or macOS shows a permission prompt the agent
    cannot answer; then step 23 of the owner's script is the check.
13. (amended) `cd ~/freefall/app && swift build --product freefall-client` (the script uses
    `app/.build/debug/freefall-client`, which is otherwise left over from before the Swift changes), then
    `cd ~/freefall && PYTHON=~/freefall/.venv/bin/python app/scripts/e2e_background.sh` passes
    (without `PYTHON` it uses the system `python3`, `e2e_background.sh:14`), with no Freefall running. BLOCKED (not
    failed) if it stops on a macOS permission the agent cannot grant; record the exact message.
14. Owner: the story in section 7 passes steps 7, 10, 11, 13, 15, 17, 19 and 23. A fail there means the owner
    does not keep it; the failing step and its log lines go into the gate results.

**Never cut** (from the CEO): R-VER-01, R-VER-02, R-BRW-01 with R-BRW-02, R-SAFE-01, R-REG-01, R-LOG-01,
R-LOG-04, R-OPS-02, R-TST-01. These are tickets T-03 to T-08, T-14 and T-16. If one of them is not done, there
is no demo: ship nothing and report why.

**Cut order when time runs out** (drop the first one first): T-19 (speech-to-text switch), T-18 (step ids),
T-13 (fundamentals note), T-12 (grader; use the `jq` lines in 3.4), T-11 (speech events), then the wording half
of T-09 and T-10 (keep the `confirm` row). Cutting T-11 is safe: the app then sends no `speech.event`, the
brain's handler stays unused, and the grader prints `N/A` for T3.

### 10.2 Conflicts between the documents and how I resolved them

| # | Conflict | Resolution | Why |
|---|---|---|---|
| C1 | Speech carrier. 31 §1.4 prefers an optional `speech` object on `client.state`. 30 §3.3 prefers a new event `speech.event`. | New event `speech.event`, plus `session.created.speech_events` so the app stays silent with an old brain. | I read the `client.state` handler today. It drops `ax_focus` on every report that does not carry one and merges the whole message into `self.state` (`session.py:521-530`). A speech report riding on `client.state` could therefore wipe the focus the gate relies on, in the middle of a task. A log-only event must not be able to do that. The cost is one constant in the Rust client. |
| C2 | Confirm field. 31 §1.4: `reason: "user" \| "timeout"`. 30 §4.1: `timed_out: boolean`. | `timed_out: boolean`, optional. | One fact, one boolean. Absent means "the user answered", which is what old clients mean. |
| C3 | R-REG-01 rule. 10 and 20 say "a site only if in `SITES`, `www.` or has a scheme". 30 F1 shows `SITES` keys are spoken names, so `open youtube.com in Brave` would break, against the same requirement's acceptance line. | A bare domain is a site only when its last label is one of `com org net io dev ai co in edu gov me tv`. Names in `SITES` work as before. | Keeps both acceptance lines true. `.app`, `.pdf`, `.txt`, `.py`, `.html` are not on the list. A site with another ending still opens by its spoken name or through the planner. |
| C4 | Settle outcomes. CEO gate item 5 allows `still` and `cap`. 30 F2: `_settle` also returns early when nothing reacts within 1.5 s (`loop.py:1325-1326`), which is story step 8. | Four values (D9). Gate item 5 and story step 8 accept `none`. | It is what the code does. Calling "no change" a failure would fail a correct run. |
| C5 | Tests broken by R-VER-01. CEO gate item 3 expects "tests that asserted 0.5". 30 §6.1 measured 8 failures, and 2 after showing `unverified` as a note. | `unverified` is a note, not an `error` event (D10). Exactly two existing tests are edited; they are named in gate item 3. | Measured in a scratch copy by the reviewer. It also gives the CEO's wording ("not a red failure") for free. |
| C6 | Telling the fork from 0.2.0. CEO risk 3 relies on `version`. 30 F6: both apps are `ai.freefall.app` 0.2.0. | Header gains `brain_path` and `git` (D11). The owner's script checks `brain_path`. | `version` cannot tell them apart. |
| C7 | CEO decision "the request stays in the log". 30 F10: it is not in the log at all on the instant path. | `task_start.text` (D12). | The grader needs it to know which task ran. |
| C8 | Grader home. CEO: architect decides, `freefall grade` or `tools/`. 30 and 31: `src/freefall/grade.py` plus a CLI subcommand. The run file gives QA "log-analysis tooling" in `scripts/diag/`. | `scripts/diag/grade.py`, stdlib only, QA-owned (D13). | It needs nothing from the brain, so QA can build it in parallel against the synthetic log while the brain role is busy. `tools/` is the control room's untracked folder. Promoting it to `freefall grade` later is a small move. |
| C9 | Who writes tests. CEO §6.1: QA writes gate tests 4 to 11 first. | D14: each developer writes the tests for his own change; QA adds independent tests for address-bar narrowness and redaction (T-14) and audits the rest in the gate. | Tests written first by another role would sit red in the tree for hours, and rule 9 (keep the suite green) could not be checked ticket by ticket. Independence is kept where a mistake costs most. |
| C10 | How much is "the slice". CEO: all 17 IDs with a cut order. 30 §7.2: honest at 38.5 h; treat the grader and the speech events as stretch. | Core: everything except step ids and the speech-to-text switch (D15). The speech events (T-11) and the grader (T-12) stay core. | The build runs stretch tickets only after every core ticket. `mac` has only 5 h of other work and `qa` has free hours while `brain` is the long chain, so T-11 and T-12 run in parallel and delay nothing. As stretch they would start last, which is the opposite of "start the long pole first". The CEO's trimmed R-LOG-03 (confirm outcome, instant rows, `settle_ms`) is inside core tickets T-05 and T-09; only step ids wait. |
| C11 | Team. CEO and 31: one Python dev. 30 §7.5: three Python agents in parallel. The run file has three builder roles: `brain`, `mac`, `qa`. | Three roles (D16). Work is spread so `brain` only carries what must be in `src/freefall/`: the grader, the build and the checks go to `qa`; the protocol goes to `mac`. | The scheduler runs one ticket per role. Three Python agents would all edit `loop.py` and `session.py`. |
| C12 | File names. CEO: `30-demo-script.md` and `40-gate-report.md`. Both numbers are taken (30 is the feasibility review, 40 is this plan), and the build workflow writes `51-gate-results.md`. | `qa/owner-test-script.md` and `51-gate-results.md` (D17). | Avoids two files fighting over one name. |
| C13 | Gate command. CEO item 1: `make test`. `make test-python` first runs `pip install` (`Makefile:60-62`), which may need the network (UNVERIFIED offline). | `.venv/bin/python -m pytest -q`, then `app/scripts/test.sh`, as the run file's gate says. | Same tests, no install step. |
| C14 | Stop wording. CEO: "Stopped: nobody answered the confirm." The existing `failure_message` prints "Task stopped: <reason>" (`session.py:156-157`). | Keep the existing prefix: "Task stopped: nobody answered the confirm". Gate item 9 checks for "nobody answered the confirm". | No change to `failure_message` and its tests. |
| C15 | Estimates. 30: about 57 engineer-hours. 31: 6 to 7 hours of critical path with three in parallel. | Tickets carry engineer-hours from 30 (the itemised estimate). Core is about 56 h across three roles; the longest chain is `brain` at 24.5 h. How much wall-clock an agent needs per engineer-hour is not measured (UNVERIFIED). Check after T-02 and T-03: if those two took more than about an hour together, apply the cut order at once. | I will not promise "one evening" on an unmeasured ratio. |
| C16 | Typed-text default for `Telemetry`. 30 §4.2 shows `redact=True`; 30 §6.3 item 10 says other users of `Telemetry` keep today's behaviour. | Default `redact=False, keep=None`; the app session opts in. | Additive. `freefall run` and the bench are unchanged. |
| C17 | "Desk" in the architecture task (31 §2). | Not applicable; there are no screens. Closed. | Template word. |

Still open for the owner (none blocks the build): the CEO's question on D3; OK for the 6.2 GB model pull
(after the demo); whether the fixes ever go upstream (Q12).

Risks the builders must know (beyond the CEO's nine and the architect's S1 to S9):
- Busy pages may never be still for 0.8 s, so task 1 may always end "still changing". Honest either way; tune
  later from real numbers.
- The planner may click YouTube's search box and never press `cmd+l`. Then T-06 does not apply and the gate uses
  the real focus report. A pill in step 10 is recorded, not hidden.
- `frontmost_app` comes from a client report that can lag (30 F14). Stale in the safe direction (a browser came
  forward but the report still names another app): the exception does not apply and the gate asks, one pill.
  Stale in the unsafe direction (the report still says Brave after an `open` or click moved to another app): v1
  would have let `press return` through; v2 rule 6 and gate item 7(f) close it.
- The planner may write `open …`, `press cmd+l`, `type`, `press return` in one turn. Under rule 6 that turn gets
  no exception (the `open` came first), so it asks once. Recorded, not hidden; tune later from real logs.
- The local socket has no login (31 §4.3). Unchanged by this run. Do not call it secure.

### 10.3 The tickets

Order: design, then the wire contract, then brain and Mac work in parallel, then demo data, then the gate.
Hours are engineer-hours (C15). "Deps" must be finished first. The same list is in `tickets.json`.

Test commands used below: **py** = `cd ~/freefall && .venv/bin/python -m pytest -q`;
**swift** = `cd ~/freefall/app && scripts/test.sh`.

---

**T-01. Baseline and preflight** · owner `qa` · Design · 1 h · deps: none · R-TST-01
Do: run **py** and **swift** on the untouched tree. Record counts, run times, and which Swift suites needed a
solo re-run in `docs/reliability/qa/baseline.md`, with `git rev-parse HEAD`, `df -h /`, `ollama list`, and
whether a Freefall is running (`pgrep -x Freefall`) or port 8765 is taken. Also run **proto** once (rule 13) and
record whether the Rust spec test builds (first run downloads crates) and how long it took.
Acceptance:
- `qa/baseline.md` has the pytest summary line and the Swift summary line from a run at HEAD 87f7be8.
- It records the **proto** result per part (Python, Swift, Rust), with BLOCKED and the message where a part
  could not run.
- It names every test that failed before any change, or says none did.
- It records run times for both suites (these replace the UNVERIFIED times in the reviews).
Files: `docs/reliability/qa/baseline.md`.

**T-02. Wire contract: `timed_out`, `speech.event`, `speech_events`** · owner `mac` · Design · 2 h · deps: T-01
· R-GATE-01, R-LOG-02
Do: edit the spec first, with an example for each new thing (`protocol/README.md` rule). Add
`ConfirmReply.timed_out`, the `SpeechEvent` definition with event `speech.event`, and
`SessionCreated.speech_events`, exactly as in 3.1 (all seven `by` values, `other` included). Mirror them in
`Protocol.swift` (optional fields with a `nil` default so existing call sites compile) and add the one Rust
constant (`CLIENT_TO_BRAIN: [&str; 18]` becomes 19, `clients/core/src/protocol.rs:52`). In `session.py` add only
the three things listed in section 9: the `speech.event` case, `Session.speech_event` (validate, then write the
`speech` row of 2.2), and `speech_events=True` on `session.created`. Do not change how `confirm.reply` behaves;
T-09 does that. Do not send anything new from the app yet.
Acceptance:
- **proto** passes (Python spec test, `ProtocolSpecTests`, Rust `spec` test; Rust may be BLOCKED per rule 13).
- `.venv/bin/python -m pytest -q tests/test_protocol_spec.py tests/test_rel_speech_row.py` passes; the new test
  shows a valid `speech.event` writes one `speech` row with the 2.2 fields, a `stop` without `by` raises
  `ValueError`, and `self.state` is unchanged by the event.
- A `confirm.reply` example without `timed_out` and a `client.state` example from 0.2.0 still validate.
- `git diff --stat -- clients/` shows only `clients/core/src/protocol.rs`.
- **py** is green.
Files: `protocol/freefall-protocol.v1.json`, `protocol/README.md`, `app/Sources/FreefallCore/Protocol.swift`,
`clients/core/src/protocol.rs`, `src/freefall/server/session.py` (the three additions only),
`tests/test_rel_speech_row.py`.

**T-03. `open report.pdf` is not a web page** · owner `brain` · Build · 1.5 h · deps: T-01 · R-REG-01
Do: in `site_url` (`instant.py:95-110`), accept a bare domain only when its last label is on the list in C3.
`SITES` names and the "dot com" form work as before.
Acceptance:
- `site_url` returns `None` for `open report.pdf`, `open notes.txt`, `open keynote.app`, `open index.html`,
  `open main.py`.
- `site_url("open youtube.com in Brave")` returns `https://youtube.com in Brave Browser`; `open youtube in Brave`
  (`https://www.youtube.com in Brave Browser`) and `open github dot com` (`https://github.com`) behave as before.
- `tests/test_instant.py` passes unchanged; **py** is green.
Files: `src/freefall/instant.py`, `tests/test_rel_site_url.py`.

**T-04. No checker means "unverified"** · owner `brain` · Build · 2.5 h · deps: T-02 · R-VER-01
Do: in `decide/local.py:233-240` return no answer (`None`) for `step_done`; keep `addressed_to_agent` and
`needs_replan` as they are. The existing branch at `loop.py:1530-1535` then ends `unverified`. In
`session.py:818-825`, for `unverified`: write the note "Did it, but couldn't check: <summary>" and do not emit
an `error` event. Add `threshold` to the `decision` row when the question is `step_done` (`loop.py:350-355`).
Edit the two existing tests named in gate item 3, and only those (`test_other_predicates_have_fixed_answers`,
`test_local_decider.py:73`; the `unverified` case of `test_each_status_has_its_own_message`,
`test_task_failure_messages.py:59-62`, `:65-69`). Say in the hand-off whether the task is still added to
`self.stopped` for `unverified` (`session.py:821`), because that decides how the task list shows it (T-10 looks).
Acceptance:
- Gate item 4 passes as a test in `tests/test_rel_unverified.py`.
- `tests/test_voice_e2e.py` passes with no edit.
- Dry-run behaviour is unchanged (a test shows a dry-run `done` still ends as before).
- A `decision` row for `step_done` carries `threshold`.
- **py** is green; the hand-off note lists every existing test that was edited.
Files: `src/freefall/decide/local.py`, `src/freefall/server/session.py`, `src/freefall/brain/loop.py`,
`tests/test_local_decider.py`, `tests/test_task_failure_messages.py`, `tests/test_rel_unverified.py`.

**T-05. Instant open waits until the screen is still** · owner `brain` · Build · 3.5 h · deps: T-04 · R-VER-02,
R-LOG-03 (trimmed)
Do: make `_settle` (`loop.py:1320-1343`) return the four values of 3.2 and write the `settle` row. In
`run_instant` (`session.py:874-892`), after `await b.raw(lines)` and when nothing failed and a line's verb is
`open`, call `b._settle()`. Then write the `timing` rows, and `run_done` as in 2.2. Reply with a note: `still` →
starts with "Opened "; `cap` → contains "still changing after" and the cap in seconds ("page" for a URL,
"screen" for an app); `none` → contains "did not change". Do not put the settle in `Brain.raw`.
Acceptance:
- Gate item 5 passes as tests in `tests/test_rel_instant_settle.py`, one for each of `still`, `cap`, `none`.
- The reply note is not sent before `_settle` returns (a test orders the two).
- A failed or denied instant command writes `run_done` with `status == "stopped"` and no "Opened" note.
- Callers of `_settle` on the planner path behave as before; `tests/test_brain.py` passes unchanged.
- **py** is green.
Files: `src/freefall/brain/loop.py`, `src/freefall/server/session.py`, `tests/test_rel_instant_settle.py`.

**T-06. Address bar: no surprise confirm, and only there** · owner `brain` · Build · 6 h · deps: T-01 ·
R-BRW-01, R-BRW-02, R-SAFE-01
Do: in `_plan` (`loop.py:532-596`), when the line is `press cmd+l` (exactly that chord), `frontmost_app()`
names a browser from `BROWSERS` (`instant.py:73-84`), and the report is trustworthy as rule 6 says (no line
earlier in this turn moved focus or changed the app, and the last `client.state` is newer than the last focus move
plus `FOCUS_REPORT_LAG_S`), set `self._focus` to
`{role: "AXTextField", title: "Address bar", synthetic: True}`. A following `type` keeps it; clear it after
`press return`, on any other focus-moving line, at the turn boundary (`loop.py:1025`) and in `_not_run`
(`loop.py:405-409`). The role must be in `TEXT_ROLES` (`loop.py:58`). Build the tests on the harness in
`tests/test_gate_focus_holds.py:48-120` (copy it; do not edit that file); use `SessionBrain`, because the base
`frontmost_app()` returns `None`.
Acceptance:
- Gate item 6 passes as a test in `tests/test_rel_addressbar.py`.
- Gate item 7 (a) to (f) each pass as a test there: each one still sends `confirm.request`.
- With a target app set (Private mode) the exception does not apply (test).
- `git diff 87f7be8 -- src/freefall/safety/gate.py tests/test_gate_*.py` prints nothing.
- All seven `tests/test_gate_*.py` files pass; **py** is green.
Files: `src/freefall/brain/loop.py`, `tests/test_rel_addressbar.py`.

**T-07. Typed text out of the logs; keep 30 files** · owner `brain` · Build · 5 h · deps: T-02 · R-LOG-04
Do: section 2.3 and 2.4. `scrub_typed`, `Telemetry(..., keep, redact)`, `Telemetry.header`, lazy open, pruning,
the two config keys with `FREEFALL_LOG_TEXT` read in one place, and the scrub on the `trace` and `log` line
writers (`session.py:131-142`). `Session` passes `keep=cfg.log_keep, redact=not cfg.log_text`. Leave
`BrainLaunch.swift` alone.
Acceptance:
- Gate item 10 passes as tests in `tests/test_rel_redaction.py` and `tests/test_rel_retention.py`; the
  `brain.log` half captures stderr with `capfd`.
- `scrub_typed` has one test per form listed in 2.3 (double, single, colon, any-case quoted verb, escaped quote,
  `#N`, unquoted, unterminated, element value `= "…"`), plus one for a non-JSON value passed to `event()`.
- Pruning deletes only files with Telemetry's own name patterns (test with a `notes.jsonl` that must survive).
- `tests/test_safety_tasks_capture.py`, `tests/test_redact.py` and `tests/test_privacy.py` pass unchanged.
- A `Telemetry` made with defaults behaves as today (test: text kept, no pruning).
- An idle `Telemetry` (no event) creates no file; a header set with `header()` is line 1 after the first event.
- Pruning never deletes a non-`.jsonl` file or the file just opened (test).
- `log_text` and `log_keep` in a project config file are refused (test); **py** is green.
Files: `src/freefall/telemetry.py`, `src/freefall/config.py`, `src/freefall/server/session.py`,
`tests/test_rel_redaction.py`, `tests/test_rel_retention.py`.

**T-08. Session header and the request text** · owner `brain` · Build · 3 h · deps: T-07 · R-LOG-01
Do: in `Session.create` (`session.py:315-355`), once the mode is known, call `self.telemetry.header(...)` with
the `session` fields of 2.2. Reuse the CLI's filter for `config` (`cli.py:707`: the same one-line dict
comprehension; copy it, do not edit `cli.py`). `brain_path` is the folder of the running `freefall` package; `git`
is `git describe --always --dirty --abbrev=7` in that folder's repo (so the demo build reads `87f7be8-dirty`:
nobody commits, D20), read once per brain process with a short timeout, `null` when it fails. Add `text` to both `task_start` rows (`session.py:777`, `:862`).
Acceptance:
- Gate item 11, first sentence, passes as a test in `tests/test_rel_session_header.py`.
- `verifier` in the header is the resolved value, not `auto`, when a verifier was picked; `none` when there is
  none.
- The header holds no key, no `key_envs`, no `base_urls` (test greps the row).
- `task_start.text` is present on the planner path and on the instant path.
- A connection that never runs a task leaves no file; **py** is green.
Files: `src/freefall/server/session.py`, `tests/test_rel_session_header.py`.

**T-09. Confirm timeout, brain side** · owner `brain` · Build · 3 h · deps: T-02 · R-GATE-01, R-LOG-03 (trimmed)
Do: read the optional `timed_out` in the `confirm.reply` handler (`session.py:539-541`); a non-boolean raises
`ValueError`. Do not "tidy" the guard on that line. In `WireGate.ask` (`dispatch.py:119-139`) measure `wait_ms`,
set `last_confirm`, write the `confirm` row. A brain-side expiry of the 60 s wait is `answer="timeout"`,
`source="brain"`. In `_dispatch` (`dispatch.py:385-399`), when the denial came from a timeout, trigger the kill
switch with "nobody answered the confirm".
Acceptance:
- Gate item 9 passes as tests in `tests/test_rel_confirm_timeout.py`.
- `approved=true` with `timed_out=true` is treated as yes (test).
- A reply without `timed_out` and `approved=false` gives `answer == "no"` and the stop text is unchanged
  ("command failed or denied").
- A `yes` writes a `confirm` row with `answer == "yes"`.
- **py** is green.
Files: `src/freefall/server/session.py`, `src/freefall/server/dispatch.py`,
`tests/test_rel_confirm_timeout.py`.

**T-10. Confirm timeout, Mac side** · owner `mac` · Build · 3 h · deps: T-02 · R-GATE-01
Do: `BuddyModel.answerConfirm` (`BuddyModel.swift:165`) gains `timedOut: Bool = false`; the countdown path at
`:307` passes `true`. Carry it through `onConfirm` to `ClientSession` (`ClientSession.swift:255-257`), which
sends `timed_out: true` only on a timeout and omits the field otherwise. `onConfirm` has two more users that
must keep compiling and keep meaning "the user answered": `BuddyModel.swift:150` and
`app/Sources/freefall-client/OverlayDemo.swift:97`. In the first 15 minutes, check how the
app shows a task whose note is "Did it, but couldn't check: …" with no `error` event (31 §1.5, UNVERIFIED) and
write what you see in the hand-off note; change the app only if it shows it as a red failure.
Acceptance:
- A Swift test shows the countdown path sends `approved=false, timed_out=true`.
- A Swift test shows clicking No sends `approved=false` with no `timed_out` key, and clicking Yes is unchanged.
- **proto** passes.
- **swift** is green (the two known flaky suites may be re-run once alone).
- The hand-off note says how the `unverified` note appears in the app.
Files: `app/Sources/FreefallClient/UI/BuddyModel.swift`, `app/Sources/FreefallClient/UI/Overlay.swift`,
`app/Sources/FreefallClient/ClientSession.swift`, `app/Sources/freefall-client/OverlayDemo.swift`,
`app/Tests/FreefallClientTests/ConfirmTimeoutTests.swift` (new).

**T-11. Speech start and stop, with who stopped it** · owner `mac` · Build · 12 h · deps: T-10 · R-LOG-02
Do: Apple's `AVSpeechSynthesizerDelegate` (AVFAudio) has optional callbacks `didStart`, `didFinish`,
`didCancel`, `didPause`, `didContinue`, `willSpeakRangeOfSpeechString` and `willSpeak` marker
(https://developer.apple.com/documentation/avfaudio/avspeechsynthesizerdelegate , read via Apple's JSON docs
2026-12-16; per-method OS versions not checked). `SystemSpeech` has no delegate today (`Speech.swift:60-90`).
**Where the cause goes (v2):** keep `SpeechEngine.stop()` exactly as it is (`Speech.swift:16`; changing it
would break the existing `FakeSpeech` in `GuideTests.swift:8` and the preview callers). Put the cause on the
session: add `ClientSession.stopSpeaking(by:)` with no default; the existing `stopSpeaking()` (`:197`, used by
`GuideTests.swift:197`) stays and forwards to it; every app call site uses the new one. Call sites today: the
talk key (`AppState.swift:878`, `startListening`), Esc (`escapePressed`, `ClientSession.swift:200-205`, also
reached from `halt(nack: .escape)`, `:1073-1075`), a voice change (`setSpeech`, `:188-189`), and session
teardown (`close()`, `:265-279`): `close()` does **not** stop speech today, the speaker is released with the
session. Send the `session_replaced` stop from `close()` before `connection.close()` (check that `send` still
works after `stopped = true`, UNVERIFIED), without adding a `stop()` call: this ticket only reports. `halt` has
no call site (a non-Esc halt, `:1068-1090`, does not stop speech), so it stays reserved. A cancel or early end
the app did not ask for (a `didCancel` with no recorded cause) is `by: "other"`. Add the finish callback and the
spoken character count to `SystemSpeech` (`willSpeakRangeOfSpeechString` gives the range); `OpenAISpeech` reports
finish and omits `chars_spoken` if it cannot tell. `ClientSession` sends `speech.event` (3.1) only when
`session.created.speech_events` is `true`. One reply is one `utterance` id, even if it is spoken in several
queued pieces. Each `start` gets exactly one `stop`, even when a finish callback arrives after a cancel. The voice
preview (`AppState.testVoice`, `:248-255`; `OnboardingView.swift:81`, `:122`) calls the engine directly and sends
nothing.
Acceptance:
- `app/Tests/FreefallClientTests/SpokenReplyTests.swift` (the file is in `FreefallClientTests`, not
  `FreefallAppTests`) has a test for each `by` value with a call site: `talk_key`, `escape`, `voice_change`,
  `session_replaced`, `finished`, `other`; and one showing `halt(nack: .userInput)` sends no stop.
- A test shows exactly one `stop` per `start` when cancel and finish both fire.
- A test shows nothing is sent when `speech_events` is absent or `false`.
- For `SystemSpeech`, a finished reply reports `chars_spoken == chars_total`.
- `SpeechEngine` is unchanged and `GuideTests` passes with no edit.
- **proto** passes; **swift** is green (known flaky suites may be re-run once alone).
- If the ticket cannot finish: the tree compiles, **swift** is green, no partial sender is left switched on,
  and the status is reported as partial with what is missing.
Files: `app/Sources/FreefallClient/Speech.swift`, `app/Sources/FreefallClient/ClientSession.swift`,
`app/Sources/FreefallApp/AppState.swift`, `app/Tests/FreefallClientTests/SpokenReplyTests.swift`,
`app/Tests/FreefallClientTests/SpeechEventTests.swift` (new).

**T-12. Grader and the synthetic session log** · owner `qa` · Build · 4.5 h · deps: T-01 · R-TST-02 (tasks 1-3)
Do: write the synthetic log of section 6 from the row definitions in 2.2. Write `scripts/diag/grade.py` to the
contract in 3.3 and the rules in 3.4. Standard library only, read-only, no import from `freefall`, unknown row
types skipped. Tests load the script by path.
Acceptance:
- `.venv/bin/python scripts/diag/grade.py tests/fixtures/reliability/demo-session.jsonl` prints the header line
  and a PASS for T1, T2 and T3, and exits 0.
- Tests in `tests/reliability/test_grade.py` cover, with small invented logs: T1 FAIL on `status == "done"`;
  T2 FAIL on a `confirm` timeout; T2 grades only the first matching task (a later timed-out "search" task does not
  change it); T2 FAIL on `asked`; T3 FAIL with the `by` value printed (including `other`); T3 INFO on `talk_key`;
  a `T3 INFO reply 2` line; P FAIL on an unredacted `type` command and PASS on `<redacted 10 chars>`; exit code
  2 on an empty folder; a file with no `speech` rows gives `N/A`.
- The fixture contains no real request, name, path or key.
- **py** is green.
Files: `scripts/diag/grade.py`, `tests/reliability/test_grade.py`,
`tests/fixtures/reliability/demo-session.jsonl`.

**T-13. Save the fundamentals note again** · owner `qa` · Build · 3.5 h · deps: none · R-DOC-02
Do: write `research/01-fundamentals.md` to the research brief in `tools/freefall-local.run.json` (key
`fundamentals`): the perceive, plan, ground, act, verify loop; screenshots against the accessibility tree; how
agents check that an action worked and wait for the screen; what the benchmarks grade. Open each paper's arXiv
page; give the arXiv link and "checked 2026-12-16" for every fact; mark what came from an abstract only. Use
`input/02-skydive-notes.md` for Skydive; do not redo it. End with 8 to 12 simple lessons, each tied to a
Freefall layer (`input/03-architecture-map.md`) and to one of the owner's problems (`input/01-owner-findings.md`).
Acceptance:
- The file exists and every external fact has a URL and the date checked.
- It has 8 to 12 lessons, each naming a Freefall file or layer and a requirement ID from `10-requirements.md`.
- Anything not opened and read is marked UNVERIFIED.
- No code or app file was changed by this ticket.
Files: `docs/reliability/research/01-fundamentals.md`.

**T-14. Independent safety and privacy checks** · owner `qa` · Build · 2.5 h · deps: T-06, T-07 · R-SAFE-01,
R-BRW-02, R-LOG-04
(v2: the tests sit in `tests/reliability/`, so the full suite in T-16 and in the gate re-runs them on the merged
tree, after T-05, T-08 and T-09 have added the instant `timing` rows, the header and the `confirm` row. Waiting
for those tickets instead would add about 2.5 h to the critical path; `check_tickets.py` showed 34 h against 30 h.)
Do: write your own tests without copying the developer's. Address bar: try to make a `press return` go through
without asking where it should ask (other chords such as `cmd+shift+l`, a browser name in a different case, a
`type` that contains a tab or Esc, the exception surviving into the next turn, a non-browser app whose name
contains a browser's name, a stale "Brave" report after an `open` or click earlier in the same turn). Redaction:
run a fake planner session with the payload `s3cret-xyz` through every path you can find (a rejected line, an
unterminated quote, an unquoted `type s3cret-xyz`, single quotes, `write`, a repeated line, a refused line, a
confirm summary, an error message, the trace lines, a Private-mode turn whose element table shows the typed
value) and grep the whole runs folder and the captured stderr (`capfd`) for it. A finding is a defect for `brain`, written in
`build-messages.md` with an exact repro; do not fix it yourself.
Acceptance:
- `tests/reliability/test_addressbar_narrow.py` has at least five cases that must ask; all pass, or each
  failing one is filed as a defect with a repro.
- `tests/reliability/test_redaction_sweep.py` finds no `s3cret-xyz` by default and finds it with
  `FREEFALL_LOG_TEXT=1`; or each leak is filed as a defect.
- `git diff 87f7be8 -- src/freefall/safety/gate.py tests/test_gate_*.py` prints nothing.
- **py** is green, or the only red tests are the filed defects.
Files: `tests/reliability/test_addressbar_narrow.py`, `tests/reliability/test_redaction_sweep.py`.

**T-15. The owner's test script, preflight and reset** · owner `qa` · Build · 1.5 h · deps: T-12 · R-TST-02,
R-OPS-01
Do: write `qa/owner-test-script.md` from section 7 with exact commands and a pass box per step, plus the reset
steps of section 6 and the list of what we may and may not claim (`20-ceo-decision.md` section 5). Write
`scripts/diag/preflight.sh`: it prints one `OK` or `NOT OK` line each for "no Freefall process"
(`pgrep -x Freefall`), "no brain process" (`pgrep -f "freefall.cli serve"`), "port 8765 free"
(`lsof -nP -iTCP:8765 -sTCP:LISTEN`), and "code at the gate fingerprint" (computes the fingerprint of section 6,
"Freeze", and compares it with the last value written in `51-gate-results.md`, or prints `not set yet`). It only
reads; it never quits or starts anything, and it never runs a git write. It finds the repo from its own path (no
`/Users/…` literal, rule 21).
Acceptance:
- `scripts/diag/preflight.sh` runs, changes nothing, and exits 0 only when every line is `OK`.
- Editing any file under `src/` (in a throwaway copy of the check, or by `touch`ing a new untracked file under
  `tests/` and removing it) turns the fingerprint line `NOT OK`.
- `qa/owner-test-script.md` has all 23 steps, marks the eight pass steps of gate item 14, and says what to do
  when a step fails (which log lines to keep).
- The script contains no step that an agent faked or that needs a file the owner does not have.
Files: `docs/reliability/qa/owner-test-script.md`, `scripts/diag/preflight.sh`.

**T-16. Build the app, Quit check, FixtureApp run** · owner `qa` · Build · 2.5 h · deps: T-03, T-05, T-06, T-08,
T-09, T-10, T-11, T-14 · R-OPS-01, R-OPS-02, R-TST-01
Do: check `df -h /` first. Run `make app-stable` (needs the network for its `uv pip install`, gate item 12).
Each launch of the app rotates the owner's `~/Library/Logs/Freefall/brain.log` (keeps 5, 10 R-LOG-06), so launch
once here, not repeatedly. If no Freefall is running, launch `app/build/Freefall.app`,
wait for the brain to listen on 8765, read the `session` header of a throwaway session if one was written, then
quit it with `osascript -e 'tell application "~/freefall/app/build/Freefall.app" to quit'` (UNVERIFIED
that this takes the same path as the menu's Quit; the owner's step 23 is the final check) and run the three
commands of gate item 12. Then run gate item 13 exactly as written there (rebuild the debug client, pass
`PYTHON`). Run **py**, **swift** and **proto** on the merged tree. Never touch `/Applications/Freefall.app`.
Acceptance:
- `make app-stable` exits 0 and `app/build/Freefall.app` is newer than the newest file under `app/Sources`
  (nobody commits, so "newer than the last Swift commit" proves nothing).
- Gate item 12 is recorded as pass, fail or BLOCKED with the exact output.
- Gate item 13 is recorded as pass, fail or BLOCKED with the exact output.
- **py** and **swift** results on the merged tree are recorded, with any solo re-run named.
- Every failure is written in `build-messages.md` for its owner with a repro.
Files: `docs/reliability/qa/build-and-quit.md`.

**T-17. Run the done gate** · owner `qa` · Build · 2 h · deps: T-12, T-13, T-15, T-16 · **the gate ticket**
Do: run items 1 to 13 of 10.1 in order and paste the output. Then freeze: write the tree fingerprint and
`git status --short` into the results (section 6, "Freeze"). The final gate run after the fix round does the
same, and its fingerprint is the one that counts.
Acceptance:
- `51-gate-results.md` has pass, fail, CUT or BLOCKED with evidence for each of items 1 to 13.
- Every never-cut item (4, 5, 6, 7, 8, 10, 11 first sentence, 12 build half, 1, 2) passes; otherwise the result
  says "no demo" and why.
- The tree fingerprint is recorded and `scripts/diag/preflight.sh` reports "code at the gate fingerprint: OK".
- No new or changed code file holds a home path (rule 21):
  `{ git diff --name-only 87f7be8; git ls-files -o --exclude-standard; } | grep -vE '^(docs|tools)/|^DEMO\.md$|dashboard' | xargs grep -lE '/Users/[^/]+/'`
  prints nothing (on the untouched tree only `scripts/ci/gate.py` matches, and it is not in that list).
- Each failure is a defect for its owner with an exact repro.
Files: `docs/reliability/51-gate-results.md`.

**T-18. Step ids (STRETCH)** · owner `brain` · Build · 3 h · deps: T-05, T-09 · R-LOG-03 (full)
Do: write one `step` row per command at dispatch time (`loop.py:781-833`), with the fields in 2.2, and add
`step` to the `confirm`, `settle` and `decision` rows. Instant commands get the same rows. Do not add fields to
`ActionTiming`.
Acceptance:
- For a fake planner run, `jq 'select(.step=="1.2")'` returns the command, its verdict and reason, and the
  confirm row when one was asked (test in `tests/test_rel_step_rows.py`).
- `freefall replay` on the new log runs without error.
- The grader still passes on the fixture; **py** is green.
Files: `src/freefall/brain/loop.py`, `src/freefall/server/dispatch.py`, `src/freefall/server/session.py`,
`tests/test_rel_step_rows.py`.

**T-19. On-Mac speech-to-text: steps for the owner (STRETCH)** · owner `qa` · Build · 1 h · deps: T-15 ·
R-STT-01 (switch only)
Do: confirm `whisper:small` is installed and loads without the network
(`local_speech.installed("whisper:small")`, `runtime_available()`), by transcribing one short invented clip
you synthesise on the Mac, in a throwaway run. Add optional step 24 to `qa/owner-test-script.md`, including
the config backup and the note that Live mode switches off. Do not edit the owner's config.
Acceptance:
- `qa/stt-check.md` records the model check, the transcription result and the seconds it took (n=1, say so).
- Step 24 in the owner's script starts with the backup command and ends with the restore command.
- `~/.config/freefall/config.toml` is byte-for-byte unchanged (compare a checksum before and after).
Files: `docs/reliability/qa/stt-check.md`, `docs/reliability/qa/owner-test-script.md`.

---

**Load per role (engineer-hours, core only):** `brain` 24.5 h (T-03 to T-09), `mac` 17 h (T-02, T-10, T-11),
`qa` 15.5 h (T-01, T-12 to T-16) plus 2 h for the gate. Stretch adds 3 h to `brain` and 1 h to `qa`.
`check_tickets.py` on v2: critical path about 30 h of estimate (`brain` 1 h after T-01, then its chain), the same
as v1; the CEO's "one evening" is not met on these estimates (C15).

**After the demo (not ticketed here):** Phase 1 rest is R-TST-03 (20 labelled screenshots), R-VER-03 (measure
`qwen3-vl:8b-instruct`, set explicitly because `auto` becomes ambiguous once it is pulled, 30 F13), R-SPK-02
then R-SPK-01 (read the new speech rows from the owner's real use, then fix only the path they name), and the
ten-command speech-to-text check: 16 to 22 h (30 §7.3). Phase 2 starts with hands-free voice (R-VOX-01 to 03).

---

## Changelog

**Version 2, 2026-12-16 (verifier).** Fixes from `41-plan-review.md`; the finding id is in brackets.
- D20 and rule 18: builders never commit (the build workflow forbids git writes); the freeze is a tree
  fingerprint, recorded at the final gate; the header's `git` uses `git describe --dirty`. [F1, F20]
- `site_url` with a browser returns `… in Brave Browser`: gate item 8, T-03, 3.2. [F2]
- Gate item 3 names the `unverified` case of the parametrised test correctly (no `[unverified]` id exists). [F3]
- T-11: `SpokenReplyTests.swift` is in `FreefallClientTests`; the stop cause goes on
  `ClientSession.stopSpeaking(by:)`, `SpeechEngine.stop()` unchanged; correct call sites; `close()` sends the
  `session_replaced` stop; `halt` reserved; new `by: "other"`; gate item 11 amended. [F4, F5]
- 2.3: every typed-text form the parser accepts is redacted (unquoted, single quotes, colon, unterminated,
  escaped, any-case verb), element-table values in Private mode, non-JSON values; stderr is tested with `capfd`.
  T-07 and T-14 test them. [F6, F7, F8, F9]
- 2.2 and 2.4: app session files are `s_<32 hex>.jsonl`; pruning touches only Telemetry's own file names. [F10]
- **proto** replaces `make test-protocol` (no `pip install`); the Rust part may be BLOCKED offline; T-01 records
  it. [F11]
- Grader: first matching task for T1 and T2, real `decision` field names (`answers[].probability`), other
  statuses fail, `T3 INFO` for later replies, new `P` line for typed text; fixture order; T-12 4.5 h. [F12, F13]
- Rule 6, T-06, gate item 7(f): the address-bar exception needs a fresh `frontmost_app` report and no
  focus-moving line earlier in the turn. [F14]
- Gate item 13 and T-16: rebuild the debug client and pass `PYTHON` to `e2e_background.sh`; T-16's build check
  no longer refers to a commit; `make app-stable` needs the network. [F15, F16]
- Gate item 2 and rule 1 also catch a new untracked `tests/test_gate_*.py`. [F17]
- T-14 sweeps more paths (2.5 h) and is re-run on the merged tree by T-16 and the gate; its dependencies are
  unchanged (adding T-05, T-08 and T-09 would cost about 2.5 h of critical path). [F18]
- Rule 9: what "py is green" means with three roles in one tree. [F19]
- Rule 21 and T-17: no home paths in new code files (the repo's CI leak check). [F21]
- T-11 cites Apple's delegate page (AVFAudio), read 2026-12-16. [F22]
- Gate item 5 uses the real instant line; story step 7 says "shows"; step 12 notes the decider dependency. [F23,
  F24]

**Version 1, 2026-12-16 (PM).** First plan.
