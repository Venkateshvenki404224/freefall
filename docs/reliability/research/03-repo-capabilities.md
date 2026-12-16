# Freefall capability map (branch local-fixes, checked 2026-12-16)

Paths are relative to ~/freefall. Line numbers are from the working tree on local-fixes (HEAD 7b38ad8, plus an uncommitted 28-line change in src/freefall/cli.py; verifier note: that change is now committed as 87f7be8, so HEAD is 87f7be8). Facts marked UNVERIFIED could not be confirmed from the repo or a source.

## Executive summary
1. Freefall already has every layer the owner needs: capture, instant grammar, planner loop, command language, safety gate, deciders, verifier, 9+ providers, on-Mac STT, Live mode, TTS, executor, telemetry and replay, bench, and a FixtureApp e2e path. Extend these; do not rebuild.
2. Hands-free voice: an energy VAD and a full VoicePipeline already exist in Python (audio/vad.py, audio/voice.py) but only the CLI `--voice` path uses them. The app's talk path is push-to-talk with no "addressed to agent" check (session.py:428-460). The extension point is the Swift mic callback (AppState.swift:884-888) plus a segmenter, with mute-while-speaking gated on the speaker.
3. Local planner via Ollama already works in the code (providers/__init__.py:30 maps `ollama` to the OpenAI-compatible adapter, which sends images and turns thinking off). Gap: coordinate space for Qwen models defaults to pixels (commands.py:714-716). CORRECTED: the official Qwen3-VL README says its grounding uses "relative position coordinates" (https://github.com/QwenLM/Qwen3-VL, checked 2026-12-16), so PIXELS is most likely wrong for a qwen3-vl planner; set `coordinate_space = "norm1000"`. The 0-1000 scale itself comes from secondary sources only (UNVERIFIED in the official cookbook). Also: the installed `qwen3-vl:8b` tag is the Thinking build (see 02-local-models, Verification).
4. Browser focus bug (owner finding 4): after `press cmd+l`, `_plan` clears the focus (loop.py:586-595), so `press return` has no named focus and the gate asks (gate.py ~678-683). The confirm pill times out at 10 s and a timeout means no (BuddyModel.swift:307). Fix point: `_plan` should set a synthetic address-bar focus after cmd+l in a browser. Verifier note: this happens when cmd+l and the later lines are planned in the same turn; `_client_stale` is reset at the start of each turn (loop.py:1025), so a fresh client focus report can name the field in a later turn. `type` text with a space (`type "tamil tech"`) hits the same floor (gate.py:200-205 `presses_focus`).
5. Spoken replies cut off (owner finding 5): cause still unknown, not reproduced. CORRECTED by the verifier: the earlier hypothesis ("Listening" label → halt → setSpeech stops the speaker) is wrong. `halt(nack: nil)` returns before any speech call, and `halt` never calls `setSpeech`; it stops speech only for scope `.escape` (ClientSession.swift:1068-1087, `escapePressed()` at 1074-1077). The only code paths that stop speech are listed in section D.
6. Local decider returns p = 0.5 for step_done (decide/local.py:239-240), and done_threshold is 0.5 (loop.py:90), so every "done" passes. The fork's verifier fix (`verifier = auto`) only helps when a local vision model is running.
7. Bug found: `open report.pdf`, `open notes.txt`, `open keynote.app` are turned into web pages (`https://report.pdf`) by the new site_url grammar (instant.py, probe run 2026-12-16). Medium.
8. Contract change: Background `open` now brings the target app forward (Executor.swift `bringOpenedForward = true`), against README.md:260 ("Another app can stay in front"). Owner decision needed.
9. Privacy: telemetry is now on by default (BrainLaunch.swift env block) and turn_done records the full model text, which includes `type "..."` lines (loop.py:1093-1100, 1215-1222). No redaction, no retention. Medium. Verifier: wider than turn_done. The `turn` event's `context` (task text and earlier actions), each `timing.command`, and `repeat_skipped`/`rejected`/`after_done` raw lines also carry typed text; and FREEFALL_TRACE=1, now also on by default (BrainLaunch.swift:101), writes command lines to brain.log, which is now kept for 5 launches. Upstream 3353e62 set neither variable. The telemetry docstring says typed text is stored by design (telemetry.py:1-6); what changed is that it is now on by default.
10. Tests (re-run by the verifier, 2026-12-16): pytest collected 2,087 tests in 106 files and exited 0 (some skipped). Swift `app/scripts/test.sh`: 419 tests in 48 suites, full run FAILED with 4 issues in 2 tests (AgentAccountsTests `aHangingCLITimesOutAndDoesNotHoldUpTheOthers`, SpeechModelsTests `installReportsProgressAndHandsBackTheReadyModel`). Both suites pass when re-run alone (10 tests), so they look timing-flaky under load. local-fixes changed neither (only InstantClientTests.swift changed under app/Tests). "419 Swift tests pass" is not reliably true.
11. Added by the verifier: instant commands ("open YouTube in Brave") never run `_settle` or step_done, and write no `timing` or `run_done` events. `run_instant` calls `SessionBrain.raw` (session.py:885-887; dispatch.py:439-459), which only dispatches. Instant success means "the client accepted the line", not "the page loaded".

## 1. Layers, config knobs, tests, extension points

### 1.1 Capture (screen frames)
- What: Swift ScreenCapturer → binary frames kind 1 (JPEG). Brain ring buffer. src/freefall/capture/{capturer,ring,gate,backends,displays}.py. Ring: capture/ring.py:13 (size 8), `wait_for` :52, `wait_change_after` :68.
- Knobs (config.py): max_edge 1280, fps 4.0, jpeg_quality 70, change_threshold 1.5, heartbeat_s 2.0, ring_size 8, display 0.
- Tests: tests/test_frame_counts.py, test_frame_wait_budget.py, test_coordinates.py.
- Note: `_small_change` depends on the client's `changed_rect` (loop.py:1301-1318; Protocol.swift:437). Frames without it count as big changes.

### 1.2 Instant commands (no model)
- What: instant.py matches a small English grammar before any model call (Session.start → instant.match → run_instant, session.py:855-865).
- New in local-fixes: SITES and BROWSERS maps (instant.py, the block after `_TASKY`), `site_url()`, `_SITE` regex, and a site branch in `match()` (instant.py ~206-207).
- Bug (see section 3): domain-shaped file names are treated as sites. `_DOMAIN` (instant.py) accepts any `name.ext` with a 2-24 letter extension. Probe results: `open report.pdf` → `https://report.pdf`, `open notes.txt` → `https://notes.txt`, `open keynote.app` → `https://keynote.app`. The app/folder path (`_OPEN_NAME`) is never reached for these.
- Fix point: in `site_url`, reject a domain whose TLD is a known file extension, or require a known site or a `://`-less domain that is not followed by a local file that exists. Simplest: if `open <x>` names an existing app or folder (OpenTarget.resolve, Swift side), prefer it.
- Tests: tests/test_instant.py; the Swift side has InstantClientTests.swift (+43 lines in local-fixes).

### 1.3 Command language and LineParser
- What: commands.py. `parse_line` (~line 400-460) validates verbs and args; `parse_open_url` (commands.py, after MAX_OPEN_CHARS) accepts only http/https, with optional " in <App>" (≤80 chars).
- New: the open-URL check in `parse_line` (~line 441) rejects `\w+://` that is not http(s).
- Verbs: move, click, double, drag, scroll, type, press, hold/release, wait (≤10000 ms), inspect, say, done, task, note, point, focus, open, copy, element verbs (#N), draw verbs. `moves_focus` (loop.py:61-75) decides which lines drop focus knowledge.
- Limits: max_turns 6, max_seconds 120 (config.py).
- Tests: tests/test_commands.py, test_cli_task_input.py, test_draw.py, test_let_go_where_pressed.py.

### 1.4 Planner loop
- What: brain/loop.py. `Brain.run` (1431+) → `_turn` (1014+) streams model output → LineParser → gate → `_dispatch` (704+) → executor (WireSink) → computer.commands with a 30 s ack wait (server/dispatch.py).
- Done path: model writes done → `_verify_done` (loop.py:1394) → `_settle` → `_app_check` (Drive only, 1364) → step_done decider. p < done_threshold (0.5) → continue or "unverified". p None in a non-dry run → "unverified" and break (loop.py ~1532-1535).
- Early done: `_early_done` (1376) runs step_done in parallel with the next planner turn.
- Settle (new): `_settle` loop.py:1320-1343. Waits for first change (≤ app_response_timeout_s 1.5 s), then until the screen is still for settle_quiet_s 0.8 s, capped at settle_max_s 6.0 s. Prints "screen still changing" when the cap hits.
- Decider timeout: 8 s (`_decide`, loop.py:339-357). Owner's warm verifier is 2.8 s; cold ~14 s (owner notes, brief 01).
- Config: settle_quiet_s, settle_max_s, app_response_timeout_s, verify_done, done_threshold, early_done_threshold, replan_min_area 0.02 (loop.py:96), frames_per_turn, max_tokens 600.
- Tests: tests/test_settle_still.py (3 tests: still, max cap, quiet 0), test_planner_repeats.py, test_refused_retry_asks_again.py, test_task_asked.py.
- Extension points: `_verify_done` (replace the step_done call with a local vision verifier chain); `_settle` (add an AX-based "settled" signal, which the brief lists as a design idea, 02-skydive-notes.md "Design ideas" 3 and 6).

### 1.5 Command language to gate: the safety gate and confirm pill
- gate.py: FOCUS_KEYS = {"return","space"} (176); `needs_risk_check` (514-533); `floor` (551-566): risky target names always ask; `fast_allow` (581-594, `press #N` and `type #N` into named text fields); `risk` (596+); `assess` (648-700). The line `if not floor and presses_focus(cmd) and not command_element(cmd) and not targets and not under: floor = "the focused element is unknown"` is at ~678-680. `finalize` (725-745): confirm, and a non-yes becomes deny.
- Brain-side confirm: server/dispatch.py ~120-150 sends `confirm.request` with countdown_s=60 and waits up to 60 s.
- Client cap: ClientSession.swift:720-724 `confirmWait` = min(brain's request, Settings countdown). Settings range 1...10 s (SettingsView.swift:130; AppState.swift:147). Default 10 (ClientSession.swift:18).
- Timeout = no: BuddyModel.swift:307 `if c.remaining(at: t) <= 0 { answerConfirm(false) }`. Hover pauses the timer (BuddyModel.swift:172-178).
- Result: on any browser task after `cmd+l`, `type`, `return`, the model's `press return` is confirmed by a 10 s pill. If the user does not answer in time, the line is denied and dispatch reports "Task stopped: command failed or denied".
- Hard denies: DENY_TEXT in gate.py (rm -rf, sudo, mkfs, dd if=, curl|sh).
- Tests: test_gate_focus_holds.py, test_gate_floor.py, test_gate_fast_path.py, test_gate_bypasses.py, test_gate_round3/4/5.py, test_hold_bypass_probes.py.

### 1.6 Deciders and verifier
- decide/__init__.py: specs `local`, `openai:<model>`, `structured:<provider spec>`, `jev[:model]`. `get_decider` (37-47).
- local (decide/local.py:226-252): offline heuristics. step_done → 0.5 (239-240); needs_replan → 0.1; addressed_to_agent → 0.85 if imperative else 0.3; risk via risk_level.
- structured (decide/structured.py:102-136): JSON answers from any provider. Images passed through (line 129). Works with `structured:ollama:<model>`.
- Verifier (new, config.py "verifier" ~line 165): session.py ~650-662 uses cfg.verifier for step_done/needs_replan only; the risk check stays with `decider`. cli.py `serve_notes` (~1505-1520) sets it to `structured:ollama:<vision model>` only when the decider fell back to `local` for want of a key. Otherwise it stays off, and a notice says "'done' is not verified".
- `local_vision_model` (cli.py ~1404-1420) checks loopback Ollama /api/tags against VISION_MODEL_HINTS.
- `keep_verifier_warm` (cli.py ~1428-1450, uncommitted in the working tree): daemon thread, POST /api/generate with keep_alive 10m every 240 s.
- Tests: tests/conftest.py (autouse fixture `_no_local_ollama`, lines 136-144); test_local_decider.py, test_local_decider_word_forms.py, test_decide_malformed.py, test_safety_decider_fallback.py, test_voice_decision_errors.py.

### 1.7 Providers
- providers/__init__.py VENDORS: openai → openai_responses; anthropic; gemini; gemini-live; gemini-computer-use; openrouter; deepseek; vercel; openai-compatible, ollama, lmstudio, vllm → openai_compatible (line 29-32); chatgpt/codex → chatgpt (33-34); fake.
- Ollama: openai_compatible.py:20 `OLLAMA_THINK_OFF = {"reasoning_effort": "none", "think": False}`; thinking off unless `[ollama] think` says otherwise (config.py ~line 216-220; openai_compatible.py:125). Images: build_payload (23-29) and supports_images (44).
- Coordinates: model_space (commands.py:714-716) returns NORM1000 only if "gemini" is in the model id; everything else, including qwen3-vl, is PIXELS. Qwen3-VL grid convention: the official README says "relative position coordinates" (https://github.com/QwenLM/Qwen3-VL, checked 2026-12-16); the 0-1000 scale is from secondary sources (UNVERIFIED officially). So the PIXELS default is most likely wrong for qwen3-vl. (HF model card checked 2026-12-16: https://huggingface.co/Qwen/Qwen3-VL-8B-Instruct, no convention stated.) Owner can override with `coordinate_space` in config.py.
- ChatGPT plan: providers/chatgpt.py runs the user's Codex CLI (config.py codex_bin, codex_effort "low"). Owner's current planner.
- Tests: test_providers.py, test_providers_plus.py, test_openai_adapters.py, test_chatgpt_provider.py, test_gemini_providers.py, test_provider_sse.py, test_http_client_loops.py, test_doctor_local_servers.py, test_doctor_ping.py.

### 1.8 Speech-to-text (audio/stt.py, audio/local_speech.py)
- stt.py make_stt (362-377): vendors openai, groq, openai-compatible, deepseek, gemini; `whisper-local` (loopback only, LocalWhisper :8178 per brief); local models via is_local (local_speech.py MODELS, line 63+): parakeet:v3 (line 64), canary:180m-flash (87), whisper:small (109), whisper:turbo (135). Default DEFAULT = parakeet:v3 (line 162).
- Config: stt (default `openai:gpt-4o-mini-transcribe`), stt_language, partial_every_s 1.0.
- Server path: session.py:428-460 `listen` — heard_speech gate, clean_transcript, is_stop ("stop" in several languages → stop), then `start(text, user=True)`. No addressed-to-agent check on the push-to-talk path.
- Tests: test_local_speech.py, test_speech_model_storage.py, test_voice_file_stt_errors.py, test_voice_local.py, test_stale_voice.py.

### 1.9 Voice activity and the CLI voice pipeline (the hands-free base)
- audio/vad.py: EnergyVAD (class at line ~31): noise floor adaptive, margin_db 12, min_db -45, start_ms 90, hangover_ms 500, max_utterance_s 20. Events start/speech/end.
- audio/voice.py: VoicePipeline (line 75): VAD → partial STT every partial_every_s → `_addressed` (decider `addressed_to_agent` plus `intent_complete`, act_threshold 0.7) → final STT → on_intent/on_final. Fails closed when the decider gives no answer (voice.py ~205-212).
- audio/sources.py mic_chunks (74+): sounddevice-style mic source, 16 kHz.
- Used only by cli.py `_voice_start` (895-935) and `run --voice`/`--voice-file`. Not used by the app.
- Tests: test_voice_startup.py, test_voice_partial_cancel.py, test_voice_e2e.py, test_voice_decision_errors.py, test_audio_cli.py, test_wav_truncation.py.

### 1.10 Live mode (cloud realtime voice)
- live/: gemini.py, openai.py, qwen.py (experimental), agent.py, resolve.py, fake.py; providers/gemini_live.py, openai_realtime.py.
- Session: live_start (session.py:922+) refuses when `voice_stays_local(cfg)` (session.py:931; stt.py:355-360). Binary kind 2 PCM goes straight to `self.live.feed_audio` (session.py ~368-371).
- Config: live_provider `gemini-live:gemini-4-live`, grounder `gemini-computer-use:gemini-3.5-flash-lite`, live_silence_ms 300 (server-side end-of-speech).
- App: setLive (AppState.swift ~ 900-905 area). The app ends Live when an on-device model is chosen (brief 01).
- Tests: test_live.py, test_live_agent_refs.py, test_bench_live.py.

### 1.11 TTS (spoken replies)
- Swift only. Speech.swift: `enabled = false` default (line 27); SystemSpeech speak/stop (84-89, stop = stopSpeaking(at: .immediate)); OpenAI cloud engine (line ~ 100+). Speech.swift:167-175 combined engine with fallback.
- Client wiring: `say` (ClientSession.swift:750-753) speaks unless Live is talking. `setSpeech` (ClientSession.swift:188-194) stops the old speaker, then rebuilds it; it runs at session init (184) and on every Settings > Voice change (AppState.swift:225-228 didSet → `speechChanged` 239-242). CORRECTED: `halt` (1068-1087) does not call setSpeech; it stops speech only for `.escape`. `startListening` calls `session?.stopSpeaking()` (AppState.swift:878).
- Brain side: `say` verb emits event "say" (server/dispatch.py:191-192); `done` does not speak by itself (done summary goes to task.updated).
- Tests: Swift only (app/Tests/FreefallClientTests). Python has test_mic_feedback.py (not TTS).

### 1.12 Executor (client side)
- Swift: app/Sources/FreefallClient/Executor.swift. `open` → `performOpen` (drive: activate; background: activateOnOpen, see below). New `WebOpen` in app/Sources/FreefallCore/OpenTarget.swift (http/https only, no user:password, host must contain "."). `openWeb` (Executor.swift ~ 600-640). `performOpenURL` via NSWorkspace.open with a 5 s semaphore.
- `bringOpenedForward = true` (Executor.swift ~ 630-640): in Background mode, open now activates the app. This contradicts README.md:260 ("Another app can stay in front") and the README's Background promise. Owner decision needed.
- Background mode routes keys by pid (Executor `postToPid`, brief 03).
- Tests: app/Tests/FreefallClientTests/InstantClientTests.swift, ExecutorTests (Swift), app/scripts/test.sh (needed with Command Line Tools; plain `swift test` runs zero tests).

### 1.13 Logging, telemetry and replay
- Brain stdout/stderr → ~/Library/Logs/Freefall/brain.log (BrainProcess.swift). New `rotate(keep: 5)` (BrainProcess.swift ~line 167-180) and a "=== brain started" header. Note: rotation runs on every brain start, so a crash loop can push out the evidence within 5 launches.
- FREEFALL_TRACE=1 → `trace()` lines (session.py:138-142) through the brain printer (session.py:669). BrainLaunch.swift (env block, +8 lines) sets FREEFALL_TRACE=1 by default unless the user sets it.
- Telemetry JSONL: telemetry.py (Telemetry class, 22-50): one file per session, mode 0600, append, flush per event. Events from loop._log (19 call sites): decision (backend, ms, answers), turn (context, frame_seq), turn_done (full model text), run_done (summary, error), timing (ActionTiming to_dict), done_check, early_done, asked, rejected, provider_error, decision_error, repeat_skipped, interrupt, background_refused, guide_refused, draw_refused, fast_path_fallback, after_done. Session starts: session.py:777/862 `task_start`.
- Enabling: config `log_sessions` (config.py:247), env `FREEFALL_LOG_SESSIONS` and `FREEFALL_RUNS_DIR` via the generic FREEFALL_<FIELD> rule (config.py:426). BrainLaunch.swift sets both by default to ~/Library/Logs/Freefall/runs.
- Replay: cli.py cmd_replay (1021+) prints a run and its timing table.
- Privacy and retention: telemetry.py has no redaction and no size or age limit. turn_done stores the full model output (loop.py:1215-1222), which contains `type "..."` text. Typed text is written to disk in plain text by default now. Treat as medium.
- Tests: test_replay.py, test_replay_bom.py, test_replay_tail.py, test_redact.py, test_privacy.py, test_data_dir.py, test_storage_paths.py.

### 1.14 Bench, FixtureApp, e2e
- bench: cli.py cmd_bench (1085+); bench_live.py (`freefall bench live` vs planner, FixtureApp, background, scripted WAV). Tests: test_bench_client.py, test_bench_live.py.
- FixtureApp: app/Sources/FixtureApp/main.swift (search field, Search button, result label read back via Accessibility).
- e2e scripts: app/scripts/e2e_background.sh, e2e_guide.sh, e2e_update.sh, ui-shots.sh, draw-shots.sh, bench_pointer.py, compare_ui.py, frame_guard.py. Makefile: `make test` (pytest + app/scripts/test.sh), `make test-python`, `make test-swift`, `make ci`, `make doctor`, `make app-stable`.
- Test counts: about 113 Python test files (tests/); 56 Swift test files under app/Tests. Brief says ~2,000 Python tests and 419 Swift tests (UNVERIFIED in this pass).

## 2. Extension points for the five target areas

### A. Hands-free local voice (VAD always-listening, mute while speaking)
- Reuse: audio/vad.py EnergyVAD and audio/voice.py VoicePipeline (logic: VAD → STT → addressed check → on_intent). `is_stop` barge-in exists (utterance.py:135).
- Add (smallest path):
  1. Swift: a new mode flag in AppState next to startListening (AppState.swift:877). Keep mic.onChunk (884-888) and gate it: drop chunks while the speaker is speaking and for a short tail after (needs `isSpeaking` from Speech.swift, `synth.isSpeaking`, AVSpeechSynthesizer). Owner's mic is the built-in one (brief 01).
  2. Segmenter: either Swift-side energy VAD sending `input.audio.end` per utterance (ClientSession.swift:404-409 endAudio), or brain-side: run EnergyVAD on binary kind 2 in session.py:360-380 instead of buffering until end.
  3. Addressed check: reuse VoicePipeline._addressed (voice.py:88-103). Local decider gives 0.85 for imperative and 0.3 otherwise (local.py ~ 232-233), so use a vision or cloud decider for real use.
- Guard: push-to-talk path has no addressed check (session.py:428-460). Keep it as is; hands-free must add one.
- Echo: without mute-while-speaking, the TTS is transcribed as a request. `startListening` already stops speech on talk (AppState.swift:878), so the stop path exists.
- Local STT only (Live refuses it, session.py:931). Use parakeet:v3 or whisper:small.
- Tests to extend: test_voice_partial_cancel.py, test_voice_startup.py, test_issue264_ptt.py.

### B. Local planner via Ollama
- Already wired: `provider = "ollama:qwen3-vl:8b"` (providers/__init__.py:30; config provider field). Images supported; thinking off by default (openai_compatible.py:20, 125).
- Gaps: (1) coordinate space for qwen (commands.py:714-716) is UNVERIFIED; set `coordinate_space` explicitly and test on FixtureApp. (2) Latency: owner measured step_done 2.8 s warm, ~14 s cold (brief 01); keep_verifier_warm covers the verifier only; the planner model needs the same warm-up if used. (3) Structured JSON decider: `structured:ollama:<model>` works (structured.py), but the owner's `structured:chatgpt:default` failed on "Decision reply is not a JSON answers object" (brief 01) — check the JSON contract with the local model.
- Test: tests/test_doctor_local_servers.py, test_doctor_selected_local.py, test_openai_adapters.py.

### C. Browser-task reliability (focus after cmd+l, confirm timeout)
- Root cause (code): `press cmd+l` → `moves_focus` true (loop.py:61-75) → `_plan` sets `_focus = None` and `_client_stale = True` (loop.py:586-595). `press return` then has no focus (`_focused`, loop.py:520-530), so gate.py "the focused element is unknown" asks.
- Fix point 1 (brain, smallest): in `_plan`, after `press` of cmd+l (or any address-bar shortcut in a browser), set `self._focus` to a synthetic element `{"role": "AXTextField", "name": "address bar"}` so targets are non-empty and the floor/risk path runs normally. Only set it when the app is a browser (BROWSERS list in instant.py).
- Fix point 2 (confirm): gate.py:678-680 is only reached on the risk path; the risky-name floor is independent. The timeout (BuddyModel.swift:307) counts silence as no. Options: raise the Settings cap (SettingsView.swift:130 is capped at 10), or pass the countdown from the brain (dispatch.py:133-141 asks 60 s but the client caps it). Simplest: keep the pill, but let the brain resend when the user is idle, or allow hover pause (exists).
- Also: `open` brings the app forward in Background (section 1.12), which helps focus after the open, but cmd+l after it still depends on the focus fix above.
- Tests: test_gate_focus_holds.py, test_gate_floor.py, test_background_recovery.py, test_gate_round5.py. Add a test: cmd+l, type, return on a browser → no confirm.

### D. Spoken replies being cut off
- CORRECTED by the verifier (2026-12-16). The earlier hypothesis was refuted from the code:
  - The brain does emit "Listening" when a task ends (session.py:836, also 919, 971, 1033, 1069), and the client does call `halt(nack: nil)` for it (ClientSession.swift:653-656).
  - But `halt` with a nil scope clears the queue and returns at `guard let scope else { return }` (ClientSession.swift:1085). It never calls `setSpeech`. It calls `escapePressed()` → `stopSpeaking()` only when `scope == .escape` (1074-1077). So the task-end label does not stop speech.
- Every code path that stops speech today (grep of `stopSpeaking`, `speaker?.stop`, `setSpeech` in app/Sources):
  1. Talk shortcut key-down: `startListening` → `session?.stopSpeaking()` (AppState.swift:878). The owner's shortcut is Control+X (brief 01, item 1).
  2. One Esc: `UserInputTap.onEscape` → `escapePressed()` (ClientSession.swift:239-241), only when the input tap is installed (`config.inputTap || mode == .drive`, 232).
  3. Esc twice / Stop button: `.killAll` or `userStop()` → `halt(nack: .escape)` → `escapePressed()` (1055-1066, 1074-1077).
  4. Any Settings > Voice change (on/off, engine, voice, rate): didSet → `speechChanged()` → `setSpeech` → old `speaker?.stop()` (AppState.swift:225-242, ClientSession.swift:188-189).
  5. The session object is replaced: `connect()` builds a new `ClientSession` (AppState.swift:699); the old speaker and its AVSpeechSynthesizer are released. Whether releasing a speaking synthesizer cuts the audio is UNVERIFIED. `startListening` calls `connect()` when the status is not connected (AppState.swift:881).
  - Not a stop path: `.interrupt` on user input (`halt(nack: .userInput)`, 1054) does not stop speech.
- Next step (fast, no fix yet): log each of the five paths (see 04-testing, G1) and reproduce with a 640-character reply. Candidate 5 (reconnect) and candidate 1 (a stray talk-key press) are the ones that need no user intent to look like "it stopped by itself". UNVERIFIED which one the owner hit.
- Fix point: decide only after the log shows which path fired.

### E. Log-driven debugging
- Turn on: already on by default in the app (BrainLaunch.swift env). For CLI: FREEFALL_LOG_SESSIONS=1, FREEFALL_RUNS_DIR=<dir>, FREEFALL_TRACE=1.
- Read: `freefall replay <file>` (cli.py:1021+) for the timing table; brain.log for step lines; JSONL events listed in 1.13.
- Gaps: no redaction of typed text in turn_done (loop.py:1215-1222); no retention for runs/ (telemetry.py); no event for the TTS start/stop or label changes. Add "label" and "speech" events in session.py `label()` (session.py:279-284) and in the client if needed.
- Tests: test_replay.py, test_replay_tail.py, test_redact.py.

## 3. Review of the four local-fixes commits (3353e62..HEAD) and the uncommitted change

### Commit bc12d9a (settle, local Ollama verifier)
- Works: `_settle` (loop.py:1320-1343), serve_notes verifier fallback (cli.py ~1505-1520), `local_vision_model` (cli.py ~1404-1420), session verifier wiring (session.py ~650-662).
- Issue (low): when the screen never settles, `_settle` prints "still changing" but the done path continues to step_done on the newest frame, which is intended. OK.
- Issue (low, latency): frames without `changed_rect` count as big changes (loop.py:1301-1310 returns False when rect is not a list). If a client omits it, every done waits the full 6 s cap. Swift always sends it (Protocol.swift:437), so this is only a risk for other clients (clients/ Windows/Linux, out of scope).
- Issue (medium, owner-facing): the verifier only helps when a local vision model is installed. Without one, the notice says "'done' is not verified" (cli.py ~1515-1520), and the default local decider still answers p=0.5 (local.py:239-240), which passes the 0.5 threshold. The owner's bug 3 can still happen on the offline path. Option: when no verifier is available and the decider is local, treat step_done as unknown (return None) rather than 0.5, so the run ends "unverified" instead of "done".
- Test: test_settle_still.py covers the settle timing; no test covers verifier fallback under local_vision_model (conftest.py stubs it to None).

### Commit c3155be (open web pages directly, instant YouTube, Background open)
- Works: `parse_open_url` (commands.py), `WebOpen.parse` (OpenTarget.swift), `openWeb` (Executor.swift).
- Bug (medium): `site_url` treats `name.ext` as a domain (instant.py `_DOMAIN`). Confirmed by probe: `open report.pdf` → `https://report.pdf`, `open keynote.app` → `https://keynote.app`. The app path is never tried for these, so a real app named "*.app" with a dot cannot open by name. Fix: check TLD against common file extensions (pdf, txt, app, md, zip, doc, xlsx, png, jpg, mp3, mp4, py, json, csv) or prefer an existing local app/folder.
- Contract (owner decision): `bringOpenedForward = true` by default (Executor.swift, `activateOnOpen`) makes Background open bring the app forward. README.md:260 says the opposite. Document it or make it a setting.
- Minor: `parse_open_url` allows "localhost" without a dot (commands.py host check); the Swift side does the same (OpenTarget.swift). Consistent, low risk.

### Commit 7693b65 (settle: a quiet window cut short is not still)
- Works: the `break` on deadline (loop.py ~1337-1341) and test_settle_still.py cover the cap.
- Minor: when `settle_max_s - app_response_timeout_s <= 0` the loop never runs and still prints "still changing". Misleading log, no functional effect.

### Commit 7b38ad8 (diagnostics: 5 logs, JSONL runs, FREEFALL_TRACE)
- Works: rotation (BrainProcess.swift), trace (session.py:138-142), telemetry (telemetry.py).
- Bug (medium, privacy): telemetry now on by default. turn_done records the full planner text including `type "..."` lines (loop.py:1215-1222); telemetry.py does not redact; no retention limit. Owner-only file mode (0600), but the content is plain text. Fix: redact `type`/`el_type` arguments in turn_done (the loop already does this for repeat_blocked, loop.py:728), and add a retention cap (for example keep 30 files).
- Minor: rotation at each brain start means a crash loop can rotate away the crash logs within five launches (BrainProcess.swift rotate). Consider rotating by size instead.

### Uncommitted at survey time, now commit 87f7be8 (src/freefall/cli.py, +28 lines): keep_verifier_warm and the autouse test stub (tests/conftest.py)
- Works: daemon thread, loopback-only check, never raises.
- Issue (low): `keep_verifier_warm` is only called from cmd_serve (cli.py ~1570), so the `run` path does not keep the verifier warm. Fine for the app, which uses serve.
- Issue (low): it posts every 240 s with a 120 s timeout. If Ollama is stopped, the thread stays alive; harmless.

### Test status
- `.venv/bin/python -m pytest -p no:cacheprovider` ran to completion; the output showed no failures. Exact count not captured (UNVERIFIED).
- Swift tests (app/scripts/test.sh) not run in this pass.

## Sources
- Repo files (local, read 2026-12-16): ~/freefall/src/freefall/brain/loop.py, server/session.py, server/dispatch.py, safety/gate.py, decide/local.py, decide/structured.py, decide/__init__.py, providers/__init__.py, providers/openai_compatible.py, audio/vad.py, audio/voice.py, audio/stt.py, audio/local_speech.py, commands.py, instant.py, config.py, cli.py, telemetry.py; app/Sources/FreefallClient/ClientSession.swift, Speech.swift, BuddyModel.swift (app/Sources/FreefallClient/UI/BuddyModel.swift), Executor.swift, BrainProcess.swift; app/Sources/FreefallApp/AppState.swift, SettingsView.swift; app/Sources/FreefallCore/OpenTarget.swift, BrainLaunch.swift, Protocol.swift; README.md (lines 104, 119, 192, 196, 260).
- Owner findings and architecture map (local): ~/freefall/docs/reliability/input/01-owner-findings.md, 03-architecture-map.md.
- OpenAI Skydive research notes (local, from brief 02): https://openai.com/index/meet-skydive/ · https://deploymentsafety.openai.com/gpt-6-1-terra/skydive · https://www.macstories.net/stories/openais-skydive-redefines-computer-use-again/ · https://siliconangle.com/2026/12/14/openai-launches-skydive-a-faster-real-time-way-for-chatgpt-to-operate-a-mac · https://www.macrumors.com/2026/12/14/openai-skydive-real-time-mac-control/ (checked 2026-12-16, via brief 02).
- Qwen3-VL-8B-Instruct model card, checked 2026-12-16: https://huggingface.co/Qwen/Qwen3-VL-8B-Instruct (no coordinate convention stated; UNVERIFIED for grid convention).
- Silero VAD README, checked 2026-12-16: https://github.com/snakers4/silero-vad (licence resolved by the verifier: the LICENSE file is MIT, https://github.com/snakers4/silero-vad/blob/master/LICENSE; the "CC BY-NC 4.0" is stale alt text on a badge whose image says MIT; 8000/16000 Hz supported per README). Not used in the repo; listed only as a possible replacement for EnergyVAD.
- Probe run 2026-12-16 with ~/freefall/.venv: `site_url` and `parse_open_url` outputs listed in section 3.

## Verification

Adversarial check, 2026-12-16, against the working tree at HEAD 87f7be8 (branch local-fixes). Method: read the cited code, probe with `.venv/bin/python -I`, run both test suites.

**Checked and confirmed**
- Local decider: step_done → 0.5 (decide/local.py:237-240, the `else` branch for any predicate but addressed_to_agent/needs_replan); `done_threshold = 0.5` (loop.py:90); the check is `p < done_threshold` (loop.py:1537), so 0.5 passes. Default `decider = "openai:gpt-6-luna"` (config.py:164); with no OpenAI key it falls back to `local` (cli.py:1457-1463), which is the owner's case, and only then does `verifier = auto` pick an Ollama vision model (cli.py:1506-1518).
- Browser focus bug: `moves_focus` is true for `press cmd+l` (loop.py:61-74); `_plan` sets `_client_stale = True` and `_focus = None` (loop.py:579-596); `_focused()` returns [] (loop.py:520-530); the gate floor "the focused element is unknown" is at gate.py:678-679. Client caps the countdown at Settings 1...10 s (SettingsView.swift:130; ClientSession.swift:720-729) though the brain asks 60 s (dispatch.py:138); timeout = no (BuddyModel.swift:307); a deny triggers the killswitch "command failed or denied" (dispatch.py:399), and the run ends with status `stopped` (loop.py:1451-1452, 1511). Not run end to end.
- `open report.pdf` → `https://report.pdf` (also notes.txt, keynote.app, main.py, readme.md) on local-fixes; upstream 3353e62 returned the plain name (`open report.pdf` → `report.pdf`). Probe run 2026-12-16. It is a regression from c3155be.
- `bringOpenedForward = true` (Executor.swift:615, used at 617) against README.md:260. Confirmed.
- Telemetry and trace on by default in the app: BrainLaunch.swift:97-101. Upstream BrainLaunch.swift set neither variable.
- Live refuses on-Mac speech: session.py:931.

**Corrected in this file**
- Spoken-reply cut-off hypothesis (summary item 5, sections 1.11 and D): refuted. `halt` does not call `setSpeech` and stops speech only on `.escape` (ClientSession.swift:1068-1087). Section D now lists the five real stop paths.
- Summary item 3 and section 1.7: Qwen3-VL uses relative coordinates per its official README, so the PIXELS default is most likely wrong.
- Summary item 9: the typed-text exposure covers more events, and brain.log too (FREEFALL_TRACE default on).
- Summary item 10: test counts and the Swift result (419 tests, 2 tests flaky in the full run).
- Added summary item 11: instant commands are never verified and never logged as timing or run_done.
- The Silero VAD licence is MIT (LICENSE file).
- The uncommitted cli.py change is now commit 87f7be8.

**Still uncertain**
- Which stop path cut the owner's speech. Whether releasing a speaking AVSpeechSynthesizer (a session replaced at AppState.swift:699) cuts audio is UNVERIFIED.
- The exact Qwen3-VL coordinate scale (0-1000 vs 0-999) is from secondary sources. Test on FixtureApp before relying on it.
- The focus-fix proposal (a synthetic "address bar" focus) was not prototyped. A wrong synthetic focus would let `press return` through without asking on a page where focus moved to a Send button. Scope it to: browser frontmost + `press cmd+l` + the next lines in the same turn.
- The file-extension fix for `site_url`: `.app`, `.md`, `.py`, `.zip` are also real top-level domains, so a pure extension blocklist will block some real sites. Safer: only treat `name.ext` as a site when it is in SITES, has a scheme, or has `www.`, and otherwise keep the upstream behaviour (open by name).

**What the brief missed for the owner's use case**
- The instant "open YouTube in Brave" path reports done with no settle or step_done check. It hides owner problem 3 on the fastest path.
- The Swift suite is not green on a full run on this Mac (two timing-flaky tests). "Tests pass" in brief 01 needs that caveat.
- The privacy change (typed text in two on-disk logs by default) is a decision for the owner, not just a code note. Upstream kept both off.
