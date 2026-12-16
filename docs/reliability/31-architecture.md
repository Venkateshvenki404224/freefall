# 31. Architecture and feasibility for the demo slice

Date: 2026-12-16. Author: senior macOS/Swift developer. Status: DRAFT for the Python dev, Swift dev and QA.
Repo: ~/freefall, branch `local-fixes`, HEAD 87f7be8.
Inputs: `10-requirements.md` (PM), `20-ceo-decision.md` (CEO). Code cites below were read on HEAD today.
Anything I did not run or read is marked UNVERIFIED. `research/01-fundamentals.md` is still missing, so no paper
fact is used here.

Short answer: **GO.** All 17 demo IDs are additive changes to code that already exists. Three need a protocol
touch (R-GATE-01, R-LOG-02, and maybe nothing else). Nothing needs a new service, a new model or a new UI.
Honest estimate: one long evening for the 14 non-protocol IDs, and the speech log (R-LOG-02) is the one item likely
to slip past it. Section 6.

---

## 1. Target architecture

### 1.1 What lives where

```
 Owner (voice, ⌃X)
   │
 ┌─▼───────────────────────────── Freefall.app (Swift 6, menu bar) ─────────────┐
 │ Client = the hands and ears, no decisions                                    │
 │  capture (ScreenCaptureKit) · mic (AVAudioEngine) · speak (AVSpeechSynth.)   │
 │  AX read · CGEvent / AX actions · confirm pill · settings · Quit             │
 └──────────────────────────────┬───────────────────────────────────────────────┘
        ws://127.0.0.1:8765/v1/session   (protocol/freefall-protocol.v1.json)
 ┌──────────────────────────────▼───────────────────────────────────────────────┐
 │ Brain (Python 3.13, `python -m freefall.cli serve`) = all decisions          │
 │  session.py (instant path, task lifecycle) · brain/loop.py (plan, settle,    │
 │  verify) · safety/gate.py (verdicts) · server/dispatch.py (confirm, deny)    │
 │  decide/ (local, structured, jev) · telemetry.py (JSONL) · instant.py        │
 └──────────────────────────────┬───────────────────────────────────────────────┘
                                │ files only
   ~/Library/Logs/Freefall/runs/*.jsonl  and  brain.log   ──►  grader (new CLI)
```

Brain launch is `python -m freefall.cli serve` from `BrainLaunch.swift:267` (CEO doc cite; I re-read
`BrainLaunch.swift:90-102`, where session logs and trace are switched on by default).

### 1.2 Rule for placing a change

| Change type | Goes in | Why |
|---|---|---|
| "What is true / what should happen" (verdicts, status, settle, redaction, retention, site parsing) | **Brain (Python)** | It is where the gate, the loop and the telemetry already are. Python tests are fast (about 2,087 collected, PM doc) and run without macOS permissions. |
| "What the Mac actually did" (speech started or stopped, who cancelled, confirm countdown ran out) | **Client (Swift)**, reported to the brain | Only the client sees `AVSpeechSynthesizer` callbacks and the pill timer. The brain must not guess these. |
| Wording the owner reads | Brain composes the message; client only shows it | The client already shows brain messages. One place to change, one place to test. |
| Safety rules | **Unchanged** | R-SAFE-01. We add a narrow input to the gate (a named focus), never a new allow rule inside `gate.py`. |

Justification in one line: the client is the thing that needs TCC permissions (Screen Recording, Accessibility,
Microphone) and a signed identity; every extra line there raises the chance of a permission or signing problem on
the owner's one Mac. The brain is plain Python and can be tested a thousand times in a minute.

### 1.3 Per-ID placement (demo slice)

| ID | Layer | Touch point (file:line, read today) | Protocol change |
|---|---|---|---|
| R-VER-01 | Brain | `decide/local.py:236-240`: `step_done` returns 0.5 for any predicate that is not `addressed_to_agent` / `needs_replan`. Return "no answer" for `step_done`. Branch already exists: `brain/loop.py:1530-1535` sets `status="unverified"` when `p is None` and `verify_done` is on. | No |
| R-VER-02 | Brain | `server/session.py:880-887` `run_instant` calls `b.raw(lines)` and returns without settling. `_settle` is at `brain/loop.py:1320-1343`. Call it after `b.raw` for `open` lines; set status `unverified` plus `settle=still\|cap`. | No |
| R-BRW-01/02 | Brain | `brain/loop.py:579-596` (`_plan` focus tracking) and `safety/gate.py:678-679` (the "focused element is unknown" floor). | No |
| R-SAFE-01 | Tests only | `tests/test_gate_*.py` unchanged. | No |
| R-GATE-01 | Brain, plus client reply reason | Client side: `BuddyModel.swift:307` sends `answerConfirm(false)` on timeout, same as a "no". Brain: `server/dispatch.py:385-399` kills with the fixed text "command failed or denied". | **Yes, one optional field** (1.4) |
| R-REG-01 | Brain | `instant.py:92` `_DOMAIN`, `:104` `site_url` (`SITES.get(site) or (https://site if _DOMAIN.match(site))`). | No |
| R-LOG-01 | Brain | App path: `session.py:253-256` creates `Telemetry` and `:777` writes only `task_start`. CLI writes the header at `cli.py:702-710`. Write the same `session` row at session create. | No |
| R-LOG-02 | **Client** + brain | `Speech.swift:86` (`speak`), `:89` (`stop`); callers `ClientSession.swift:189`, `:197`. No event goes to the brain today. | **Yes** (1.4) |
| R-LOG-03 | Brain | `loop.py` (`timing` rows, `decision` rows), `dispatch.py`, `session.py` instant path. | No (log rows are not protocol) |
| R-LOG-04 | Brain (+ one Swift default) | `telemetry.py:38-44` `event()` writes raw fields. Redact in one place there. `loop.py:1215-1222` logs typed text. `BrainLaunch.swift:97-101` turns logging on by default (keep it on; the redaction is what changes). | No |
| R-OPS-01 | Check first | `main.swift:48`, `:278`; `FREEFALL_EXIT_WITH_APP=1` is set in `BrainLaunch.swift:92`. | No |
| R-OPS-02 | Build only | `Makefile` target `app-stable` runs `FREEFALL_LOCAL_SIGN=1 scripts/install.sh`. | No |
| R-TST-01 | Both suites | `make test`; Swift runs through `app/scripts/test.sh` (plain `swift test` runs zero tests on Command Line Tools, comment at the top of that script). | No |
| R-TST-02 | New CLI | `freefall grade <runs-file>`, next to `replay` (`cli.py:1021-1080`). Reads JSONL only. | No |
| R-STT-01 | Config | `audio/local_speech.py:109` has `whisper:small`. | No |
| R-DOC-02 | Docs | Research agent. | No |

### 1.4 The two protocol touches, designed small

Rule from `protocol/README.md`: edit the schema first with an example, then the brain, the Swift client and
`clients/core/src/protocol.rs`; a new **optional** field keeps v1; removing or renaming does not. Three
implementations are checked by tests: Python (`tests/test_protocol_spec.py`), Swift (`ProtocolSpecTests.swift` and the
same Python test reading `Protocol.swift`) and Rust (`clients/core/tests/spec.rs`).

**Touch A, R-GATE-01: optional `reason` on `confirm.reply`.**
- Today `ConfirmReply` is `{confirm_id, approved}` with `additionalProperties: false`
  (`freefall-protocol.v1.json:237-240`). The brain reads it at `session.py:539-541`.
- Add `reason: "user" | "timeout"` (optional). Client sets `timeout` where `BuddyModel.swift:307` auto-answers.
  Brain treats a missing `reason` as `user` (so 0.2.0 clients and the Windows/Linux clients keep working).
- Brain: when `approved` is false and `reason == "timeout"`, record `confirm answer=timeout wait_ms=…` and raise the
  stop message "Stopped: nobody answered the confirm." in place of the generic one at `dispatch.py:399`.
- Cheaper fallback if Rust sync becomes a problem tonight: the brain measures `wait_ms` itself and calls it a timeout
  when it is within about 0.5 s of the client's countdown. The brain does not know that countdown (the client sets
  1 to 10 s, `SettingsView.swift:130` per the CEO doc; the brain asks for 60), so this would be a guess. I prefer the
  explicit field. Decision for the Swift dev: if the Rust change takes more than 20 minutes, ship the fallback and
  log `reason_source=inferred`.

**Touch B, R-LOG-02: speech events from the client.** Two options, I recommend the first.
1. **Optional `speech` object inside `client.state`** (`{state: "start"|"stop", by, chars, total}`).
   No new event name, so the "same event set" check in `clients/core/tests/spec.rs:56-61` is not affected.
   Whether Rust also needs a struct change for an optional spec-only field is UNVERIFIED (I read the test names, not
   the body of `client_payloads_fit_the_spec`). Risk: `client.state` is "sent on change" and the client may coalesce
   it; a rapid start then stop could merge. Mitigation: send one `client.state` per speech event, not coalesced.
2. **New client event `speech.event`.** Cleaner, but it forces an edit to the Rust client (event list must match).
   Use if option 1 loses events in testing.

Six `by` values and where the Swift code emits them (all UNVERIFIED as exact call sites until the Swift dev reads
`ClientSession.swift`; the two I confirmed are `Speech.swift:89` and `ClientSession.swift:189`/`:197`):

| `by` | Cause |
|---|---|
| `finished` | `AVSpeechSynthesizerDelegate.didFinish` (delegate hook must be added; `Speech.swift` shows no delegate in the lines I read) |
| `talk_key` | owner presses ⌃X while speaking; calls `stopSpeaking()` |
| `escape` | Esc handling |
| `halt` | brain `halt` / stop command |
| `voice_change` | Settings voice change (`Speech.swift` rebuilds the voice) |
| `session_replaced` | a new session replaces the old one |

Design rule: `stop()` takes a `by:` argument with no default, so no caller can forget to say why. That is the point of
R-SPK-02 later: the log names the real stop path instead of us guessing.

### 1.5 Instant path ends `unverified` (CEO decision 1), one wrinkle

`run_instant` today calls `self.tasks.note(...)` and returns (`session.py:889-892`); the success status is set by the
caller. The settle result has to travel from `run_instant` to the point that emits `run_done`. Use a field on the
task result (`settle`, `settle_ms`) rather than a new return type, and keep `status="unverified"` on this path even
when `settle=still`. The Swift app already shows the `unverified` summary (R-VER-01 wording change is in the brain,
`session.py:820-825`: today `unverified` is emitted as an `error` event, which is why it looks like a red failure).
Change: emit a normal result event with the "Did it, but couldn't check: …" text. This is a brain-only change if the
client renders any non-error message as before; confirm in the Swift dev's first 15 minutes (UNVERIFIED).

---

## 2. "Frontend" for the demo slice

This run has **no new UI**. No routes, no new views, no new state in the app. Say it that way in the demo.

How the owner reaches each feature, using what already exists in the macOS app and on disk:

| Feature | Where the owner sees it | How he triggers it |
|---|---|---|
| Wait-until-still, "unverified" wording | The existing bubble / task text under the menu-bar icon | Hold ⌃X, say "open YouTube in Brave" |
| Address-bar flow without a pill | Nothing shown (that is the point); the log shows `allow` | "open YouTube and search for tamil tech" |
| Confirm pill, now with a true timeout message | The existing confirm pill (`BuddyModel.swift` `confirm`) | "search Google for how to delete a git branch"; do not answer for 10 s, then answer Yes on the next try |
| `open report.pdf` | Finder / Preview opens; no browser tab | Say it |
| Speech stop cause | **Not visible in the app.** In the log only | Let one reply finish; stop one with ⌃X |
| Logs and grade | Terminal | `.venv/bin/python -m freefall.cli grade ~/Library/Logs/Freefall/runs/<newest>.jsonl` |
| STT switch | `config.toml`, one line `stt = "whisper:small"` | edit, relaunch |

"Desk" in the task text: I read it as the owner's working surface for this fork, which here is the existing menu-bar
app plus Terminal and the log folder. No Desk-specific code exists in this repo that I found, and I did not search
for one. If Desk means something else, tell me and I will redo this section. (UNVERIFIED reading.)

**State:** the only new client state is a speech-stop reason enum and a confirm-reply reason. Both are values passed
to a call, not stored. No persistence added to the app.

**Sign-in:** none. The brain listens on 127.0.0.1 only; the client and brain run as the same macOS user. The planner
uses the owner's existing ChatGPT plan through Codex CLI (`src/freefall/providers/chatgpt.py`); we do not touch it.

**Build and serve steps (for the owner and for QA):**
1. `cd ~/freefall`
2. Quit 0.2.0 if running: menu-bar Quit, then `pgrep -x Freefall` must print nothing and `lsof -i :8765` must print
   nothing. (Do not use `pgrep -f freefall`: it also matches the control-room process, per the CEO doc.)
3. `make test` (Python plus Swift).
4. `make app-stable` (signs with a local identity so macOS keeps Screen Recording, Accessibility and Microphone
   across rebuilds, per the Makefile help text).
5. `make open` (opens `app/build/Freefall.app`).
6. After Quit: `pgrep -x Freefall` and `pgrep -f "freefall.cli serve"` both empty; port 8765 free.

Two builds at once is the big risk (CEO risk list): 0.2.0 at `/Applications/Freefall.app` may already hold port 8765.
The new fork's brain then fails to bind and the app may talk to the old brain. Step 2 is therefore a hard gate, and
QA should add a check that prints the brain's version from the first `session` row (R-LOG-01 gives us this for free).

---

## 3. Integrations: done or stubbed

| Integration | Status in demo slice | Notes |
|---|---|---|
| ScreenCaptureKit (frames) | Reused, untouched | Needed by `_settle` (`ring.wait_change_after`, `ring.wait_for`). No new permission. |
| Accessibility (AX focus, `client.state.ax_focus`) | Reused | The synthetic "address bar" focus is brain-side only; real AX reads are unchanged. A real AX read could later replace it (R-SKY-02, parked). |
| CGEvent / AX actions | Reused | Same verbs; the gate decides first. |
| AVSpeechSynthesizer | Reused; **one addition**: delegate callbacks and a `by:` argument on `stop` | `Speech.swift:86-89`. System voices only. No Tamil voice on this Mac (R02, per the PM doc). |
| AVAudioEngine (mic) | Reused, untouched | Hands-free listening (R-VOX) is Phase 2. |
| ChatGPT plan planner (Codex CLI) | Reused, untouched (R-LOC-01) | |
| Ollama verifier (`qwen3-vl:8b` Thinking build) | **Not called on the instant path tonight** (CEO decision 1). Planner path keeps what `local-fixes` already wired | A model pull (`qwen3-vl:8b-instruct`, 6.2 GB) needs the owner's OK and is R-VER-03, not tonight. |
| whisper STT | Config switch only (`stt = "whisper:small"`); the ten-command check is evening 2 | Needs the model files already on disk; if the first spoken command downloads a model, the Wi-Fi-off step fails. QA must pre-warm it. (UNVERIFIED whether files are cached; research 02 measured RTF 0.112, n=1.) |
| Telemetry JSONL | Extended (header, new rows, redaction, retention) | |
| Grader | New, local, reads files only | No network. |
| Gemini / OpenAI Live | Untouched | |
| Windows / Linux clients | Untouched except possibly one Rust optional field (1.4) | Out of scope; they must still pass `make test-protocol`. |

Nothing is stubbed. Every integration the slice needs already exists; we add rows and wording.

---

## 4. Security and privacy design

The "roles x methods" matrix is small here: one human, one machine, one local socket.

### 4.1 Roles x methods

| Caller | Can send (client→brain) | Can do via brain | Cannot |
|---|---|---|---|
| Owner's Swift client (same user, loopback) | all client events, including new `confirm.reply.reason`, `client.state.speech` | start tasks, answer confirms | override a gate `deny`; skip the confirm |
| Other local process (same user) | UNVERIFIED: could open the WebSocket on 8765 | anything the protocol allows | Not changed by this run. See 4.3. |
| Remote host | nothing | nothing | brain binds 127.0.0.1 only (protocol README; I did not re-check the bind line) |
| Grader CLI | read files | none | it never writes to the log or calls the brain |
| Windows/Linux clients | old payloads still valid | | |

### 4.2 Safety gate: unchanged

- Hard denies, risk-word confirms and "no answer means no" stay. Proof: `git diff 87f7be8 -- tests/test_gate_*.py`
  shows only added lines (done-gate check 2).
- The address-bar exception (R-BRW-01/02) is a **named focus given to the gate**, not a new gate rule. The gate's
  floor at `gate.py:678-679` still fires when focus is unknown. The exception is valid only when all hold:
  1. frontmost app is in `BROWSERS` (`instant.py:73`);
  2. the line `press cmd+l` ran earlier **in the same turn**;
  3. the next lines are `type` or `press return`;
  4. it clears at turn end, at any focus-moving command (existing `moves_focus` logic, `loop.py:579-596`), and on any
     `press tab`/escape inside typed text (the existing `leaves_field_at` check stays above it).
- Four must-still-ask tests (CEO done-gate): (a) `press return` with unknown focus and no `cmd+l`; (b) `cmd+l` in a
  **non-browser** app; (c) `cmd+l`, then a click, then `press return`; (d) `cmd+l`, `type "delete all"`-style risky text
  still scores through `risk()` (risk scoring is untouched, so risky words still ask).
- Worst case if this exception is wrong: `press return` goes through on the wrong control. That is why a narrow scope
  and four negative tests are part of the slice, not later work.

### 4.3 Local socket

The WebSocket has no login. That is today's design and this run does not change it. UNVERIFIED: whether the brain
rejects a second client, checks `Origin`, or requires a token. I did not read `server/` for this. Recommended after the
demo, not tonight: ask the brain to refuse non-loopback peers and any browser `Origin` (a web page could otherwise try
`ws://127.0.0.1:8765`). Logged as a follow-up risk, not a slice item. There are no cookies or CSRF tokens because
there is no web UI.

### 4.4 Field limits

| Field | Limit | Where |
|---|---|---|
| `confirm.reply.reason` | enum `user`, `timeout` only | schema `enum`, `additionalProperties: false` |
| `client.state.speech.by` | enum of the six values | schema `enum` |
| `speech.chars`, `speech.total` | integers 0 to 100000 | schema; brain clamps |
| Log row text fields | cap each string at 500 characters (new; suggestion) | `Telemetry.event` |
| Existing | memory text `MAX_MEMORY_CHARS` (`session.py:546`) | unchanged |

### 4.5 Audit

The log is the audit. After the slice, one session file has: a `session` header (R-LOG-01); per step an id, the
command, gate verdict and reason, confirm answer and wait, settle result and decision `p` with threshold (R-LOG-03);
speech start and stop with `by` (R-LOG-02). `freefall replay` already skips unknown row types (PM doc), so older tools
do not break.

### 4.6 Redaction and retention (R-LOG-04)

- Redact in **one place**: `Telemetry.event()` (`telemetry.py:38`) before `json.dumps`. A second pass for `brain.log`
  trace lines at the point the step line is formed (`session.py:139`, the `trace` printer set at `:669`).
- What is redacted: payloads of `type` and `el_type` commands, written as `"<redacted N chars>"`.
- What is **not** redacted (CEO decision 2): the spoken request. Consequence the owner must know: if he *says* a
  secret, it is in the log. The acceptance test therefore uses a payload `s3cret-xyz` that is not in the request.
- Weak spots to test: the same payload can appear in (a) the command `raw` string, (b) `said`/`note` rows, (c) the
  planner's echo in a trace line, (d) an exception message. QA greps all of `runs/` and `brain.log*` for the token.
- `FREEFALL_LOG_TEXT=1` keeps text (debug only). It must be read from the brain's environment; the app should not set
  it.
- Retention: keep the newest 30 files in `runs_dir`, pruned when a new `Telemetry` opens
  (`telemetry.py:22-35`). Sort by modified time, never delete a file the current session holds open, delete only
  `*.jsonl` inside `runs_dir`. Files are already created with mode 0600 in a 0700 dir
  (`telemetry.py:30-35`): keep that.
- Screen contents are not in the JSONL (UNVERIFIED: I did not grep for frame fields in log rows). Check in review.

### 4.7 Rate limits

None needed. One user, one socket. The only bound we add is the settle cap (`settle_max_s` 6 s,
`config.py:189`) so a busy page cannot hold the instant path forever. `run_instant` is also inside
`asyncio.timeout(self.cfg.max_seconds)` (`session.py:877`).

### 4.8 Secrets

- No new secrets. API keys stay in the owner's config and environment (`FREEFALL_APP_KEYS` mechanism,
  `BrainLaunch.swift:91`); the planner uses the ChatGPT plan login.
- The grader, the docs and the test fixtures must not print environment or config values. `session` header uses
  `cfg.public_dict()` minus `key_envs` and `base_urls` (the existing filter at `cli.py:707`); reuse it exactly.
- Code signing: `app-stable` uses a local identity (`FREEFALL_LOCAL_SIGN=1`); it is not notarised and not for
  distribution. TCC grants are tied to that identity, so do not switch between `make app` and `make app-stable`
  during the demo (that changes the identity and asks for permissions again). UNVERIFIED how the Makefile treats an
  ad-hoc build after a stable one; QA should run the second build once before the owner sees it.

---

## 5. Hosting and environments

Not applicable in the usual sense. There is one environment: the owner's Mac (Apple Silicon, 32 GB, macOS 26).

| Need | Plan |
|---|---|
| Dev loop | Python tests with the repo's venv; Swift tests with `app/scripts/test.sh` (Command Line Tools only, no Xcode) |
| Safe e2e | FixtureApp scripts (`app/scripts/e2e_background.sh` and a new one for the address-bar flow, R-TST-04 is Phase 2) so tests never touch the owner's real apps |
| Real run | `make app-stable`, `make open`, one 10-minute story |
| Disk | Rendering aside (that was another project), `make app-stable` needs free disk; check `df -h` first. No figure from me. |
| Logs | `~/Library/Logs/Freefall/runs` (30 files) and `brain.log` (5 kept) |
| Rollback | `/Applications/Freefall.app` (0.2.0) stays installed, untouched; the fork lives at `app/build/Freefall.app` |

Two flaky Swift suites are known and pre-existing: `AgentAccountsTests`, `SpeechModelsTests` (PM doc, R-REG-03).
The gate lets each re-run once, alone.

---

## 6. Feasibility verdict and estimate

### 6.1 Verdict: GO, with these conditions

1. Instant-path status stays `unverified` (CEO decision 1). No claim of "done" anywhere on that path.
2. R-GATE-01 and R-LOG-02 are the only cross-layer items. Order them last in the evening, behind a clear cut line.
3. The gate tests are not edited, only added to.
4. `make test` is run before and after, so the two flaky suites are known before we start.

### 6.2 Risks I add to the CEO's nine

| # | Risk | Mitigation |
|---|---|---|
| S1 | Optional `speech` field or new event breaks the Rust spec test in the out-of-scope client | Try option 1 (field in `client.state`) first; run `make test-protocol` after the schema edit; fall back to the new event plus a small Rust edit |
| S2 | `AVSpeechSynthesizer` delegate must be added to `Speech.swift`; the class may be a non-delegate wrapper and Swift 6 strict concurrency may complain | Use a small `NSObject` delegate that hops to the main actor; test with a fake synth if there is a protocol seam (UNVERIFIED) |
| S3 | `finished` fires after `didCancel` on some paths, giving two stop rows | Keep one `stopped` flag per utterance; log once |
| S4 | A reply is spoken in several queued utterances (`speak` queues, `Speech.swift:86`), so "start" and "finished" can repeat | Log per reply id, not per utterance, with `chars` and a running `total` |
| S5 | Synthetic focus leaks across turns, or survives a focus change | Clear it in the same place `_focus` is reset; tests (a)-(d) in 4.2 |
| S6 | Redaction misses a copy of the payload (trace line, exception text) | QA grep for `s3cret-xyz` over every file in `runs/` and `brain.log*` |
| S7 | Retention deletes a file the next session needs | Prune only older than the newest 30, by mtime, in `runs_dir`, `*.jsonl` only |
| S8 | whisper model not cached, so "Wi-Fi off" step fails | Pre-warm before the demo; this is optional step 24 and the first thing on the cut list |
| S9 | Local socket accepts any local process or browser page | Follow-up, not tonight (4.3); do not mention "secure" in the demo |

### 6.3 Estimate (agent wall-clock, parallel where noted)

These are my estimates, not measurements.

| Work package | Owner | Effort | Depends on |
|---|---|---|---|
| WP1: R-VER-01, R-REG-01, R-LOG-01, R-LOG-04 (incl. retention) | Python dev | about 1.5 h | none |
| WP2: R-VER-02 (instant settle + status) and R-LOG-03 rows | Python dev | about 1.5 h | WP1 header |
| WP3: R-BRW-01/02 + four negative gate tests + R-SAFE-01 diff check | Python dev | about 1.5 h | none (parallel to WP1) |
| WP4: R-GATE-01 (schema, brain, Swift reply reason, Rust if needed) | Swift dev + Python dev | about 2 h | schema edit first |
| WP5: R-LOG-02 (schema, Swift delegate + `by`, brain row, six-value test) | Swift dev | about 2.5 h; **highest slip risk** | schema edit; WP4 shares the schema work |
| WP6: grader for tasks 1-3 (`freefall grade`) | Python dev | about 1 h | WP2, WP4, WP5 row names fixed first |
| WP7: R-OPS-01 check, R-OPS-02 build, R-STT-01 config | QA | about 1 h | WP1-WP5 merged for the final build |
| WP8: R-TST-01/02 run, FixtureApp e2e, 14-point done gate, owner story rehearsal | QA/verifier | about 1.5 h | all |
| WP9: R-DOC-02 | Researcher (parallel) | not on the critical path | none |

Critical path with three people working in parallel (Python dev on WP1-3 then 6, Swift dev on WP4-5, QA preparing the
grader's test logs and the e2e script): about **6 to 7 hours** from start to the owner's story. If R-LOG-02 slips, the
CEO's cut order handles it: R-LOG-02 is fifth on the list, after the STT switch, R-DOC-02 and the grader.

Agent count: one architect (this doc), one Python dev, one Swift dev, one QA/verifier, one researcher in parallel, plus
the CEO for the gate. Five working agents.

### 6.4 Demo-slice slice test (what proves it)

Run this exact order and keep the output: `make test`; `git diff 87f7be8 -- tests/test_gate_*.py | grep '^-[^-]'`
(must print nothing); targeted pytest for the nine test families in the done gate; `make test-protocol`;
`make app-stable`; FixtureApp e2e; then the owner's 10-minute story; then Quit and the two `pgrep` checks and
`lsof -i :8765`.

### 6.5 Claims allowed from this architecture

Allowed: "the instant path says it did not check", "typed text is redacted in the log by default (the spoken request is
kept)", "the safety gate tests are unchanged", "the log names who stopped speech" (after WP5 passes). Not allowed:
"speech fixed" (we only log the cause tonight), "verifier accurate", "local or offline", "as fast as Skydive", any pass
rate, anything about Tamil, and "secure" about the local socket.

### 6.6 Needed from the owner

1. Confirm the four CEO decisions.
2. Say whether "Desk" means something other than the menu-bar app plus Terminal (section 2).
3. Confirm he will quit 0.2.0 before step 1 of the story.
4. Later, not tonight: OK to pull `qwen3-vl:8b-instruct` (6.2 GB), per the CEO doc.

### 6.7 Sources

All code facts are file:line on HEAD 87f7be8 in ~/freefall, read 2026-12-16. No external web source was used
in this document. External facts (Skydive, papers, model sizes) are cited in `10-requirements.md` and
`20-ceo-decision.md` and were not re-checked here.
