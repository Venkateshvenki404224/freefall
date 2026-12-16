# What the owner saw, and what was found (2026-12-16)

Observed on the owner's Mac (M-series, 32 GB, macOS 26), Freefall 0.2.0 from the DMG in /Applications,
then the fork at ~/freefall (branch `local-fixes`).

## Problems the owner hit
1. **Voice did nothing at first.** The talk shortcut had been changed to Control+X (`companion.talk.keyCode = 7`), not
   the documented Control+Space. Once found, push-to-talk worked.
2. **The default mic was a Bluetooth headset** (boAt Rockerz 480, HFP start-up lag). Freefall now uses the built-in mic
   (`microphoneUID = BuiltInMicrophoneDevice`).
3. **"Open YouTube in Brave" said done while the page was still loading.** Root causes found in code:
   the offline `local` decider answers `step_done` with p = 0.5 and `done_threshold` is 0.5, so every `done` passes;
   `_settle` returned on the first changed frame (≤ 1.5 s); `open` only opened apps, so the model clicked the
   address bar and typed the URL.
4. **"Task stopped: command failed or denied"** on most browser tasks. After `press cmd+l` → `type` → `press return`,
   the gate sees "the focused element is unknown" → confirm pill → 10 s timeout counts as "no" → killswitch.
   Even "Hello" became a task on the Gemini planner (opened Brave, clicked).
5. **Spoken replies stop halfway.** The reply text is complete in history.json (up to 640 chars). Speech is
   `AVSpeechSynthesizer` in the app; `stop()` runs on the talk shortcut, one Esc, `halt(.escape)` and voice-setting
   changes. Not yet reproduced; cause unknown.
6. **brain.log was overwritten on every launch**, 3 lines long, no debug flag.
7. **Planner quality:** Gemini `gemini-3.1-flash-lite` behaved oddly; ChatGPT plan (Codex CLI, `chatgpt:default`) worked
   better and costs nothing extra. Current planner: ChatGPT plan.
8. **Owner wants:** a local option (Ollama `qwen3-vl:8b` installed and tested: step_done answers in 2.8 s warm, ~14 s
   cold), on-Mac speech (parakeet:v3 and whisper:small downloaded), and a hands-free ("live") local voice mode.
   Live mode today needs Gemini Live or OpenAI Realtime and refuses on-Mac speech.

## Current owner setup
- Speech: `~/.config/freefall/config.toml` sets `stt = "gemini:gemini-3.5-flash-lite"`, `live_provider = "gemini-live:gemini-4-live"`.
- Keys: Gemini key in Freefall's Keychain item; no OpenAI or Anthropic key. Claude subscription may NOT be used inside
  Freefall (Anthropic's terms, code.claude.com/docs/en/legal-and-compliance, checked 2026-12-16).
- The TypeSafe Jev decider returned HTTP 400 with the key in the environment; `structured:chatgpt:default` fails
  ("Decision reply is not a JSON answers object").

## Already done on branch local-fixes (tests pass: pytest + 419 Swift tests)
- `bc12d9a` settle until the screen is still (settle_quiet_s 0.8, settle_max_s 6); `verifier` config (default auto):
  local Ollama vision model checks step_done/needs_replan when the decider fell back to local; risk check stays offline.
- `c3155be` `open "https://site in Browser"` (Python parse_open_url + Swift WebOpen, http/https only); instant
  "open YouTube in Brave" (SITES + BROWSERS maps); prompt tells the model to use it; `open` brings the app forward in
  Background mode (`Executor.bringOpenedForward`).
- `7693b65` settle: a quiet window cut short by the deadline is not "still".
- `7b38ad8` last 5 brain logs kept; JSONL session records in ~/Library/Logs/Freefall/runs; FREEFALL_TRACE step lines.
- Uncommitted: `keep_verifier_warm` in cli.py (loads the Ollama verifier at start, re-warms every 4 min).
- Built: `make app-stable` → app/build/Freefall.app (stable local signing identity). Not yet run by the owner.
