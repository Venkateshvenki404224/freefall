# 02. Local models for Freefall on a 32 GB Apple Silicon Mac

Date: 2026-12-16. Machine: Apple M1 Max, 32 GB RAM, macOS 26 (Darwin 25.4.0), 34 GB free disk.
Measured numbers are marked MEASURED. Everything else cites a source URL. Anything not confirmed is marked UNVERIFIED.

## Executive summary

1. The local verifier that already exists (qwen3-vl:8b in Ollama) works, but on this Ollama (server 0.40.22) it still emits reasoning tokens even with `think:false` or `reasoning_effort:none`. Its answer only arrives after 350+ tokens, so a 40-token cap returns an empty answer. MEASURED. Verifier: the reason is that the `qwen3-vl:8b` tag is the Thinking build (`ollama show`: renderer and parser `qwen3-vl-thinking`, thinking default true). Ollama also publishes `qwen3-vl:8b-instruct` (6.2 GB, https://ollama.com/library/qwen3-vl/tags, checked 2026-12-16), which is the simple fix to test.
2. With a 800-token budget, one screen check took 9.0 s total (warm). A short 40-token call took 1.1 s but returned no answer. MEASURED. Verifier re-measure through the repo's own path (`structured:ollama:qwen3-vl:8b` decider, step_done question, a 1024 px JPEG of assets/freefall-app-popover-light.png): 10.7 s cold, then 3.5 s and 3.6 s warm, p = 1.0 each time (n=3, one image). So the owner's 2.8 s is plausible for the real prompt; the 9.0 s was a free-form prompt. Thinking length varies by screen, and the decision limit is 8 s (loop.py:344), so slow checks end as `decision_error` → "unverified".
3. The screen check gave `{"done": true}` on a screenshot whose visible text read "Noodling… 47m 53s" (a still-working indicator). The verifier is not reliable yet. Treat it as a second opinion, not a gate. MEASURED (one screenshot; accuracy not benchmarked).
4. Speech-to-text: parakeet-tdt-0.6b-v3 (int8, ONNX, CPU) runs at RTF 0.030 (9.9 s of audio in 0.30 s). whisper-small runs at RTF 0.112. Both are fast enough for push-to-talk. MEASURED.
5. Parakeet heard "Freefall" as "free fall" and whisper-small got it right. Use whisper-small for names until a hotword or keyterm fix is tested. MEASURED (one clip, n=1).
6. Tamil: parakeet v3's published language list has no Tamil (it lists 25 European languages). Whisper is multilingual; the verifier confirmed `"ta": "tamil"` in whisper/tokenizer.py line 39 (https://github.com/openai/whisper/blob/main/whisper/tokenizer.py, checked 2026-12-16). Tamil quality on this Mac still needs a test with real Tamil audio. UNVERIFIED for quality.
7. Hands-free end-of-turn: Smart Turn v3 (about 8 MB int8, CPU, published 12 ms to 57 ms per decision on AWS CPUs) is the simplest fit. Silero VAD (about 2 MB) detects speech. Both are small and can run on CPU.
8. Planner/grounder: the best open GUI-agent candidates with clear licences are Holo1.5-7B (Apache 2.0) and UI-TARS-1.5-7B (Apache 2.0, confirmed by the verifier on the official HF card metadata). Neither was run here. The 8B-class VLM already in Ollama is good enough for the verifier. Planner choice is UNVERIFIED for speed on this Mac.
9. Local TTS: Kokoro-82M is Apache 2.0 for the weights (the espeak-ng dependency is GPLv3). macOS `say` has no Tamil voice on this Mac (0 Tamil voices listed). MEASURED for the voice list; Kokoro speed not measured.
10. Full-duplex local speech (Moshi, Qwen3-Omni) is not realistic for Freefall yet. Moshi is about 200 ms latency on an L4 GPU and is English-focused. Qwen3-Omni is Apache 2.0 but is a 30B MoE model (about 3B active), too heavy to run alongside a VLM on 32 GB with comfort. Use the existing decider and STT pipeline, and treat realtime voice as a later step.

**Recommended simplest local stack (suggestion, not yet tested end to end):**
- Verifier: qwen3-vl:8b in Ollama, with the thinking problem fixed (see section 1.3). Expected: 1 to 2 s if reasoning is off; 9 s with reasoning on.
- Planner: keep the current cloud planner (ChatGPT plan) for now. Local planner is a later test with Holo1.5-7B or qwen3-vl:8b on a fixture set.
- Hands-free voice: Silero VAD (speech start/stop) plus Smart Turn v3 (end-of-turn), then whisper-small for English and names, parakeet v3 for English speed. Tamil stays on a cloud STT until tested.

---

## 1. Planner and verifier VLMs (part a)

### 1.1 What the code uses today (file:line)
- `src/freefall/config.py:169` `verifier: str = "auto"`; `src/freefall/cli.py:1505-1516` picks `structured:ollama:<model>` when Ollama has a vision model and tells the user to run `ollama pull qwen3-vl:8b`.
- `src/freefall/cli.py:1428-1452` `keep_verifier_warm()`: loads the Ollama verifier at start and re-warms every 240 s, because a cold load is about 15 s (comment at `cli.py:1429`).
- `src/freefall/server/session.py:653-657` uses the verifier only when `cfg.verifier` is set, is not "auto", and the caller passed no decider override (`not decider`). CORRECTED: it does not check whether the decider is structured.
- `src/freefall/providers/openai_compatible.py:15-20, 74` sends `reasoning_effort: "none"` and `think: false` to Ollama. Comment says Ollama "reads" one of them.
- `src/freefall/config.py:240-243` `[ollama] think` = `false` (default) | `true` | list of models.
- `src/freefall/config.py:230` default `grounder = "gemini-computer-use:gemini-3.5-flash-lite"` (cloud).

### 1.2 Ollama on this Mac (MEASURED)
- `curl http://127.0.0.1:11434/api/version` → `{"version":"0.40.22"}`.
- `ollama` CLI reports 0.40.22. The server is `/Applications/Ollama.app/Contents/Resources/ollama serve`.
- Installed models: `qwen3-vl:8b` (6.14 GB file, Q4_K_M, 8.8B params, capabilities: completion, vision, tools, thinking; context 262144). Also `x/z-image-turbo:latest` (12.8 GB, MLX runner). Source: `/api/tags`.

### 1.3 The thinking problem (MEASURED, important)
Test image: a full-screen PNG from `screencapture` resized to 1024 px (271 KB). Prompt: "Is the screen still loading? Answer only JSON {done, why}."

| Call | Options | Result | Wall time |
|---|---|---|---|
| `/api/chat`, first call (cold) | think:false, num_predict 40 | empty content, reasoning in `thinking`, load 7.6 s | 14.5 s |
| `/api/chat`, second call (warm) | same | empty content (40 tokens spent on thinking) | 1.13 s |
| `/v1/chat/completions` | reasoning_effort:none, think:false, max_tokens 60 | empty `content`; field `reasoning` filled | 1.5–1.6 s (warm) |
| `/api/generate` | think:false, num_predict 80 | empty `response`, thinking text present | 2.3 s |
| `/v1/chat/completions` | reasoning_effort:none, max_tokens 800 | content `{"done": true, "why": "Screen fully rendered, no loading indicators"}`, 354 tokens | 9.0 s |
| `/api/chat` text only | think:false, num_predict 20 | empty content, thinking "Okay, the user just said…" | 0.6 s |

Conclusion: on Ollama 0.40.22 the `think:false` and `reasoning_effort:none` switches are ignored for qwen3-vl:8b. Verifier re-ran two rows (text only, warm): `/api/chat` think:false num_predict 40 → empty content, 40 thinking tokens (8.0 s incl. load); `/v1/chat/completions` reasoning_effort none max_tokens 40 → empty content, `reasoning` filled, 1.1 s. Confirmed. Cause: the installed tag is the Thinking build (`ollama show qwen3-vl:8b`: renderer `qwen3-vl-thinking`). CORRECTED: the owner's 2.8 s note is plausible; through the repo's own decider the verifier measured 3.5 s warm (see summary item 2).

Fix options to test (suggestions):
- Put a hard `num_predict` above 400 and accept about 6 to 9 s per verdict, or
- Upgrade Ollama and re-run the table above, or
- Use a Qwen3-VL Instruct (non-thinking) build (`Qwen/Qwen3-VL-8B-Instruct`, Apache 2.0, see Sources). CORRECTED: it is on Ollama as `qwen3-vl:8b-instruct` (also `-q4_K_M`, `-q8_0`, `-bf16`), https://ollama.com/library/qwen3-vl/tags, checked 2026-12-16. Note `local_vision_model` picks the first installed name starting with `qwen3-vl` (cli.py:1404-1425), so remove the thinking tag or set `verifier` explicitly.

Also note the accuracy problem: the screenshot had a visible "Noodling… 47m 53s" status line and the model still said "done: true". One sample only.

### 1.4 Candidate VLMs (licence and size from sources; latency only where MEASURED)

| Model | Size | Licence | Use for | Status |
|---|---|---|---|---|
| Qwen3-VL-8B-Instruct / Thinking (qwen3-vl:8b in Ollama) | 8B, Q4_K_M 6.1 GB on disk | Apache 2.0 per Hugging Face metadata | verifier, planner | installed; MEASURED above |
| Qwen3-VL-4B | 4B | Not checked | faster verifier | UNVERIFIED (not pulled, not measured) |
| Holo1.5-7B (Qwen2.5-VL base) | 7B | Apache 2.0 (CONFIRMED on the HF card, fine-tuned from Qwen/Qwen2.5-VL-7B-Instruct) | GUI grounding | not run; UNVERIFIED speed |
| Holo1-3B | 3B | HF card says "other" with a LICENSE file; Qwen Research terms per search, UNVERIFIED (file not read) | GUI grounding | treat as research-only |
| Holo2-4B (Qwen3-VL-4B-Thinking base) | 4B | Apache 2.0 on model card | navigation and computer use | not run |
| Holo3.1 family (0.8B, 4B, 9B, 35B-A3B; Qwen 3.5 base) | 0.8B–35B | licence not found | smaller local GUI agents | UNVERIFIED |
| UI-TARS-1.5-7B | 7B | Apache 2.0 (CONFIRMED in the official HF card metadata) | GUI grounding and planning (card: ScreenSpot-Pro 49.6, OSWorld 27.5 for the 7B; step budget not stated for the 7B) | not run; UNVERIFIED speed |
| UI-TARS-1.5-7B-8bit (MLX) | 7B 8-bit | community MLX conversion | Apple Silicon | UNVERIFIED speed |
| ShowUI-2B, OS-Atlas | — | not found in search | — | UNVERIFIED; not researched |
| GUI-Actor | — | not researched | — | UNVERIFIED |

Latency for the 7B to 9B class on this Mac: not measured beyond qwen3-vl:8b. Published numbers for these models were not found in the sources read.

### 1.5 Recommendation for (1) the local verifier and (2) the local planner
- (1) Verifier: qwen3-vl:8b already in Ollama. Keep it. Fix the reasoning issue first (1.3). Expected: 1 to 2 s per check only if reasoning is off (UNVERIFIED, the instruct tag was not pulled); 3.5 s measured warm with reasoning on through the repo path, up to about 9 s on other prompts. CORRECTED cite: the 8 s decision limit is `asyncio.wait_for(..., 8.0)` in `_decide` (loop.py:344); `cli.py:1429` is only a docstring that mentions it.
- (2) Planner: do not switch yet. Test Holo1.5-7B (Apache 2.0) and qwen3-vl:8b on a 20-task fixture set (the `FixtureApp` e2e scripts in the repo). Measure pass rate and s/step on this Mac before switching.

---

## 2. Speech-to-text (part b)

### 2.1 What the code uses today (file:line)
- `src/freefall/audio/local_speech.py:64-160` catalog: `parakeet:v3`, `canary:180m-flash`, `whisper:small`, `whisper:turbo`. CORRECTED: only canary has a `languages` tuple, ("en", "de", "es", "fr") (local_speech.py:107). parakeet v3, whisper:small and whisper:turbo have none, which means auto-detect (field comment at local_speech.py:60). `stt_language` in config can pin a language.
- `local_speech.py:321-332` loads models with onnx-asr on `CPUExecutionProvider`, 4 threads (`THREADS = 4`, line 22).
- The installed model folders: `~/Library/Application Support/Freefall/models/parakeet-tdt-0.6b-v3-int8` (encoder 652 MB int8, decoder 18 MB) and `whisper-small-quantized` (encoder 92 MB, decoder 157 MB).

### 2.2 Measured (MEASURED)
Input: a 9.9 s English clip made with macOS `say -v Samantha`, resampled to 16 kHz mono WAV. Script: `stt_bench.py` in the scratchpad (uses the repo's own `local_speech.Model`, one warm-up, one timed call). Python: `.venv/bin/python -I`, onnx-asr 0.13.0, onnxruntime 1.23.2.

| Model | Load | 9.9 s audio transcribed | RTF | Transcript quality |
|---|---|---|---|---|
| parakeet:v3 (int8) | 1.54 s | 0.30 s | 0.030 | "free fall" for "Freefall" (wrong) |
| whisper:small (quantized) | 0.95 s | 1.11 s | 0.112 | "Freefall" correct |

One clip, one speaker, one run. Not a WER test.

### 2.3 Published facts
- parakeet-tdt-0.6b-v3: NVIDIA model, released on Hugging Face 2025-08-14, auto language detection, no language prompt. Languages per the NVIDIA NIM/NGC catalog: 25 European languages (Bulgarian, Croatian, Czech, Danish, Dutch, English, Estonian, Finnish, French, German, Greek, Hungarian, Italian, Latvian, Lithuanian, Maltese, Polish, Portuguese, Romanian, Slovak, Slovenian, Spanish, Swedish, Russian, Ukrainian). Tamil is not in that list. CONFIRMED by the verifier on the Hugging Face card (https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3, fetched 2026-12-16): licence CC-BY-4.0; the same 25 languages; no Tamil. Sources: build.nvidia.com and NGC catalog (below). Note the NGC list is attached to a page that also covers the English-only model, so this is a best match, not a direct quote.
- Whisper: OpenAI says the full language list is in `whisper/tokenizer.py`, performance varies by language, and translation goes only into English. A docs site says 99 languages. CONFIRMED by the verifier: `"ta": "tamil"` is at line 39 of whisper/tokenizer.py on main (raw file fetched 2026-12-16).
- Apple SpeechAnalyzer (macOS 26, WWDC25 session 277): on-device, system-managed model download. A secondary blog lists launch languages as Cantonese, Chinese, English, French, German, Italian, Japanese, Korean, Portuguese, Spanish. Tamil is not on that list. UNVERIFIED against Apple's own table. Not tested here (needs an app, not a script).
- Moonshine, Canary: not measured. Canary-180m-flash is already in the catalog (`local_speech.py:87`).

### 2.4 Tamil plus English
- parakeet v3: not suitable for Tamil (not in the language list).
- whisper:small / turbo: multilingual, Tamil expected. Quality for Tamil is UNVERIFIED on this Mac; we have no Tamil audio here (macOS `say` lists 0 Tamil voices, MEASURED). Test with the owner's own Tamil recording (note: `media/` is git-ignored; do not commit).
- Cloud fallback for Tamil remains the current Gemini STT (`config.py`, `stt = "gemini:..."`).

### 2.5 Recommendation (3)
- English and names: whisper:small (correct on "Freefall"), with parakeet v3 as the speed option if names are added as a hotword list. Test a keyterm or prompt fix before choosing parakeet.
- Tamil: keep cloud STT until a local Tamil test passes.

---

## 3. Voice activity detection and end-of-turn (part c)

- Smart Turn v3 (Pipecat): CPU build about 8 MB quantized int8; GPU build 32 MB. CORRECTED from the Daily post (fetched 2026-12-16): about 12 ms on modern CPUs; table values 12.6 ms (c7a.2xlarge) to 94.8 ms (t3.medium), about 60 ms on c8g.medium. About 8M parameters; the 39M figure is the Whisper Tiny encoder it builds on, so there is no conflict. Languages (23): Arabic, Bengali, Chinese, Danish, Dutch, German, English, Finnish, French, Hindi, Indonesian, Italian, Japanese, Korean, Marathi, Norwegian, Polish, Portuguese, Russian, Spanish, Turkish, Ukrainian, Vietnamese. **Tamil is not listed**, so end-of-turn on Tamil or Tanglish speech is UNVERIFIED. Not measured here.
- Silero VAD v5: about 2.1 MB (MLX port note, which includes both 16 kHz and 8 kHz branches). Chunk size 32 ms (512 samples at 16 kHz). Published ONNX per-chunk latency "sub-millisecond" from a third-party guide. v6 on M1 Max: p50 0.75 ms per chunk (MLX port, v6 not v5). Not measured here.
- WebRTC VAD: not researched. UNVERIFIED.
- Simplest stack suggestion: Silero VAD for speech start/stop, Smart Turn v3 as the end-of-turn decision after a silence, then the STT in (2.5). Both run on CPU. Expected added latency: tens of ms per chunk, plus the silence window you choose.

---

## 4. Local TTS (part d)

- Kokoro-82M (hexgrad): weights Apache 2.0 per the model card. Inference code MIT per the card. espeak-ng dependency is GPLv3 (flagged on the card). Training data includes CC BY sources. Not measured here.
- Piper: not researched. UNVERIFIED.
- AVSpeechSynthesizer (what the app uses today, see `brief 01` item 5): on-device, Apple voices. Premium voice list not checked here. On this Mac, `say -v '?'` lists 72 voice names and no Tamil voice (MEASURED).
- Recommendation: keep AVSpeechSynthesizer for the first version (already in the app, no extra model). Kokoro is the upgrade path for quality, to test later.

---

## 5. Local full-duplex and realtime voice (part e)

- Moshi (Kyutai): theoretical latency 160 ms, practical 200 ms on an L4 GPU (paper and repo). Model licence CC-BY 4.0 (repo and HF card). The arXiv paper is CC BY-NC-SA 4.0 (the paper, not the weights). English-focused. Not run on this Mac. Not realistic for a Tamil+English assistant today.
- Qwen3-Omni (Alibaba): Apache 2.0 for Qwen3-Omni-30B-A3B (Instruct, Thinking, Captioner). Thinker-Talker architecture with streaming speech output. 30B total, about 3B active per token. Heavy for 32 GB alongside a VLM. Not run here.
- Qwen2.5-Omni-3B: Qwen Research License (non-commercial). Do not use it for a product.
- Freefall's Live mode today uses Gemini Live or OpenAI Realtime (`brief 01` item 8). Local realtime is a later stage.

---

## 6. Suggested simple build order (suggestions)

1. Fix the verifier latency (1.3): test `num_predict` 400, and test an Ollama upgrade or a Qwen3-VL Instruct build. Record s/check on 20 screenshots.
2. Add a Tamil test clip set from the owner's own voice (not committed). Score whisper:small vs cloud STT.
3. Add Silero VAD and Smart Turn v3 as an optional hands-free gate for push-to-talk turns, after the verifier and STT are measured.
4. Planner: fixture-based comparison of Holo1.5-7B vs the cloud planner. Only switch if it passes.

## Sources

- Ollama version and models: local measurement (`curl http://127.0.0.1:11434/api/version`, `/api/tags`), 2026-12-16.
- Freefall code: `src/freefall/config.py:47, 169, 230, 240-243`; `src/freefall/cli.py:1428-1452, 1505-1519`; `src/freefall/server/session.py:653-657`; `src/freefall/providers/openai_compatible.py:15-20, 74, 111-125`; `src/freefall/audio/local_speech.py:22, 64-140, 321-332` (in repo `~/freefall`).
- Owner findings: `~/freefall/docs/reliability/input/01-owner-findings.md`.
- Qwen3-VL-8B-Instruct model card, Apache 2.0: https://huggingface.co/Qwen/Qwen3-VL-8B-Instruct (search result; checked 2026-12-16 via search, card not fetched).
- Voxel51 model zoo, Qwen3-VL 8B licence Apache-2.0: https://docs.voxel51.com/model_zoo/models/Qwen_Qwen3_VL_8B_Instruct.html
- Holo1 / Holo1.5 / Holo2 licences: https://huggingface.co/Hcompany/Holo1-3B ; https://huggingface.co/Hcompany/Holo1.5-3B ; https://huggingface.co/Hcompany/Holo2-4B ; https://hub.hcompany.ai/models/Holo1.5/aboutholo1.5 (search results, not fetched).
- UI-TARS-1.5-7B: https://huggingface.co/ByteDance-Seed/UI-TARS-1.5-7B ; licence per https://docs.voxel51.com/model_zoo/models/ByteDance_Seed_UI_TARS_1_5_7B.html (search result; the official licence field was not seen).
- NVIDIA parakeet-tdt-0.6b (v3 language list via NGC, release date): https://build.nvidia.com/nvidia/parakeet-tdt-0_6b.md ; https://catalog.ngc.nvidia.com/orgs/nim/nvidia/containers/parakeet-0.6b-tdt/- ; https://blogs.nvidia.com/blog/speech-ai-dataset-models
- OpenAI Whisper languages: https://github.com/openai/whisper (tokenizer.py is the list) ; https://www.mintlify.com/openai/whisper/concepts/languages (search result).
- Apple SpeechAnalyzer: WWDC25 session 277 https://developer.apple.com/videos/play/wwdc2025/277/ ; secondary language list https://blog.addpipe.com/apple-speechanalyzer-api/
- Smart Turn v3: https://www.daily.co/blog/announcing-smart-turn-v3-with-cpu-inference-in-just-12ms/ ; https://github.com/pipecat-ai/smart-turn
- Silero VAD: https://huggingface.co/soniqo/Silero-VAD-v5-LiteRT ; https://huggingface.co/mlx-community/silero-vad-v6 ; https://soniqo.audio/guides/vad/android (search results)
- Kokoro-82M: https://huggingface.co/hexgrad/Kokoro-82M
- Moshi: https://arxiv.org/abs/2410.00037 ; https://github.com/kyutai-labs/moshi (repo README, search result)
- Qwen3-Omni (Apache 2.0): https://huggingface.co/Qwen/Qwen3-Omni-30B-A3B-Instruct ; https://github.com/QwenLM/Qwen3-Omni
- Qwen2.5-Omni-3B research licence: search result summary only, UNVERIFIED on the card.

All web facts were checked on 2026-12-16 through search snippets, not full page fetches, unless noted. Treat the licence lines as needing a final check on each Hugging Face card before any shipping decision.

## Verification

Adversarial check, 2026-12-16. Method: re-ran Ollama calls on this Mac, ran the repo's own verifier path, read the cited code, fetched the model cards that decisions rest on.

**Checked and confirmed**
- Ollama server 0.40.22 (`/api/version`). `think:false` and `reasoning_effort:none` do not stop reasoning for the installed `qwen3-vl:8b` (two calls re-run, see 1.3).
- The installed tag is the Thinking build: `ollama show qwen3-vl:8b` → renderer/parser `qwen3-vl-thinking`, thinking default true, Q4_K_M, 8.8B, licence Apache.
- Licences on the official cards: UI-TARS-1.5-7B apache-2.0 (https://huggingface.co/ByteDance-Seed/UI-TARS-1.5-7B), Holo1.5-7B apache-2.0 (https://huggingface.co/Hcompany/Holo1.5-7B), parakeet-tdt-0.6b-v3 CC-BY-4.0 with 25 European languages and no Tamil (https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3). All fetched 2026-12-16.
- Whisper has Tamil (`ta`), tokenizer.py line 39.
- Silero VAD is MIT (LICENSE file, https://github.com/snakers4/silero-vad/blob/master/LICENSE).

**Corrected in this file**
- Summary items 1, 2, 6, 8; sections 1.1, 1.3, 1.4, 1.5, 2.1, 2.3, 3 (see the CORRECTED/CONFIRMED notes inline).
- The owner's 2.8 s warm verifier note is plausible: the repo path measured 3.5-3.6 s warm, 10.7 s cold (n=3, one image). The 9.0 s figure was a different, free-form prompt.
- `qwen3-vl:8b-instruct` exists on Ollama; that replaces the "availability UNVERIFIED" note.
- Only canary has a fixed language list in the repo catalog; whisper and parakeet auto-detect.
- Smart Turn v3 timings and parameter count, and its language list has no Tamil.

**Still uncertain**
- Latency and accuracy of `qwen3-vl:8b-instruct` as the verifier (not pulled: 6.2 GB download, left to the owner).
- The verifier's accuracy. My 3 calls returned p = 1.0 on a screenshot that does match the text, which says nothing about false "done". The researcher's "Noodling…" false positive is still n=1. Both need the 20-screenshot set in section 6.
- Whisper Tamil and Tanglish quality, and auto-detect on mixed speech: not tested. Pin `stt_language` if auto-detect picks the wrong language.
- Apple SpeechAnalyzer Tamil support: UNVERIFIED (no Apple table read).
- Moshi, Qwen3-Omni, Kokoro, Holo1-3B licence terms: from search, not re-checked.

**What the brief missed for the owner's use case**
- Hands-free for a Tamil + English speaker: Smart Turn v3 does not list Tamil, and parakeet v3 has no Tamil. The "simplest stack" in the summary (Silero + Smart Turn + whisper-small) has an untested end-of-turn step for Tamil. Start with Silero VAD + a fixed silence window (the repo's EnergyVAD already does this, audio/vad.py) and test Smart Turn on the owner's own Tanglish clips before relying on it.
- The verifier choice is automatic: `local_vision_model` (cli.py:1404-1425) takes the first installed model whose name starts with a hint, so having both qwen3-vl tags installed makes the choice depend on `/api/tags` order. Set `verifier = "structured:ollama:qwen3-vl:8b-instruct"` explicitly after the test.
- The warm-up thread (cli.py, `keep_verifier_warm`) keeps about 6 GB loaded all day. On 32 GB with a local planner as well, that is a real memory cost to measure.

