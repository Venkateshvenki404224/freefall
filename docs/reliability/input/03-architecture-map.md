# Freefall 0.2.0 architecture map (from a read-only code survey, 2026-12-16)

Paths relative to ~/freefall. Line numbers are from upstream 3353e62 and may have shifted on local-fixes.

## Components and wire
- Brain WebSocket server: `Hub.websocket` (src/freefall/server/__init__.py:47-60), path `/v1/session`, first message
  `session.create`. Schema: protocol/freefall-protocol.v1.json.
- Binary frames: 13-byte header `>BdI`; kind 1 = JPEG screen frame, kind 2 = 24 kHz PCM16 mic audio (client→brain),
  kind 3 = Live voice (brain→client).
- Events client→brain: session.create, input.text.append, input.audio.end, client.state, computer.command.results,
  confirm.reply, computer.input.nack, live.start/stop, ax.result, ax.elements, memory.set, draw.event, task.*.
  Brain→client: computer.commands, computer.safety.started/finished, confirm.request, say, task.updated,
  computer.label.updated, clock.report, error, live.*, ax.query.
- Screen capture: Swift `ScreenCapturer` (SCStream), app/Sources/FreefallClient/Capture.swift.
- Acting: Swift `Executor` (FreefallClient/Executor.swift) via `CGEventPoster`; Drive posts to `.cghidEventTap`,
  Background uses `postToPid`; `open` via NSWorkspace. The client re-parses each command line (FreefallCore/Commands.swift).
- Mic: AVAudioEngine tap → 24 kHz PCM16 (Audio.swift). Push-to-talk default ⌃Space (`AppState.startListening`).
- TTS: Swift app (`ClientSession.say` → `SpeechEngine`: `SystemSpeech` AVSpeechSynthesizer, or `OpenAISpeech`).

## Agent loop
- `Session.start` (server/session.py): `instant.match()` → `run_instant` (no model); otherwise `Session.plan` → `Brain.run`.
- Instant grammar (instant.py): open, scroll, page up/down, tabs, zoom, press, click, type, again. `_TASKY` rejects "in", "and"…
- Per turn (`Brain._turn`, brain/loop.py): stream model output → `LineParser` → `gate.assess` → `_dispatch` →
  `WireSink.execute` → `computer.commands`, 30 s ack wait (server/dispatch.py).
- Verbs (commands.py): move, click, double, drag, scroll, type, press, hold/release, wait (≤10000 ms), inspect, say,
  done, task, note, point, focus, open, copy, #N element verbs, draw verbs. Limits: max_turns 6, max_seconds 120.
- Done: model writes `done "…"` → `_verify_done` → `_settle` → `_app_check` (Drive only) → decider `step_done`
  → `p < done_threshold (0.5)` means keep going.

## Safety gate
- "Task stopped: command failed or denied": `SessionBrain._dispatch` (server/dispatch.py ~385-399) on any client
  error or deny verdict. `stale_target` waits 5 s; RECOVERY_HINTS errors get up to 2 retries in background/dry-run only.
- Browser path: cmd+l → type → return; `_plan` marks focus stale (loop.py ~573-590); gate floor "the focused element is
  unknown" (safety/gate.py ~678) → confirm → pill times out after 10 s = no (BuddyModel.swift:307; confirmCountdown=10).
- Hard denies: DENY_TEXT (rm -rf, sudo, mkfs, dd if=, curl|sh…). Local decider scores RISKY words 1.0 (send, delete,
  pay, password, login, post…) ≥ risk_threshold 0.6 → ask; MILD words 0.5 → run. Pixel clicks/Return include the task text.

## Providers (src/freefall/providers)
- ollama, lmstudio, vllm, openai-compatible → `OpenAICompatibleProvider` (/chat/completions SSE).
- chatgpt/codex → the user's Codex CLI app-server (JSON-RPC, one tool `freefall_commands`).
- gemini (0-1000 coords), anthropic (Messages SSE), openrouter, vercel, deepseek.
- Local planner: `provider = "ollama:qwen3-vl:8b"`; may need `coordinate_space = "norm1000"` for Qwen3-VL (untested).
- Decider timeouts: decisions 8 s (loop.py `_decide`), risk check `risk_timeout_s` 2.5 s then local fallback.

## Voice
- STT (audio/stt.py): openai, groq, gemini, whisper-local (:8178 loopback), openai-compatible, deepseek:asr; on-device
  parakeet:v3, canary:180m-flash, whisper:small, whisper:turbo via onnx-asr (local_speech.py, Python 3.12–3.13).
- Live (live/): gemini-live (default), openai-realtime, qwen (DashScope, experimental). `live_start` refuses when
  `voice_stays_local(cfg)` (session.py ~916-925); the app ends Live when an on-device model is chosen (AppState.swift ~302).
- Spoken replies off by default (Speech.swift:27). `stop()` = `stopSpeaking(at: .immediate)` (Speech.swift:89), called by
  the talk shortcut (AppState.swift ~878), one Esc (ClientSession.swift ~201), halt(.escape), voice-setting changes.

## Logging
- brain stdout/stderr → ~/Library/Logs/Freefall/brain.log (BrainProcess.swift). App: NSLog("Freefall: …") (log stream).
- history.json in ~/Library/Application Support/Freefall (≤200 records).
- Telemetry JSONL (telemetry.py) with `--runs-dir` or FREEFALL_LOG_SESSIONS=1 + FREEFALL_RUNS_DIR; `freefall replay`.

## Build and test
- `make app` / `make app-debug` / `make app-stable` (FREEFALL_LOCAL_SIGN=1, stable self-signed identity in its own keychain).
- `make dmg`, `make dmg-check`, `make doctor`, `make test` (pytest + app/scripts/test.sh), `make ci`.
- Swift tests need app/scripts/test.sh with Command Line Tools (plain `swift test` runs zero tests).
- The built app prefers a bundled brain; a dev build without one uses ~/Library/Application Support/Freefall/brain.json → .venv.
