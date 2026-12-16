# OpenAI Skydive: research notes (checked 2026-12-16)

Sources: [OAI] https://openai.com/index/meet-skydive/ · [SC] https://deploymentsafety.openai.com/gpt-6-1-terra/skydive ·
[MS] https://www.macstories.net/stories/openais-skydive-redefines-computer-use-again/ ·
[SA] https://siliconangle.com/2026/12/14/openai-launches-skydive-a-faster-real-time-way-for-chatgpt-to-operate-a-mac ·
[MR] https://www.macrumors.com/2026/12/14/openai-skydive-real-time-mac-control/ · [FF] https://github.com/walidboulanouar/freefall

## What it is
- Voice or text in the ChatGPT macOS app; sees the screen and clicks, types, moves between apps while you watch. Announced 2026-12-14. [OAI]
- ChatGPT Pro (outside EEA/UK/CH) and Business Premium; Windows "soon". [OAI] Not on Free/Go/Plus. [MR]
- Uses ChatGPT/Codex limits; listening time counts (about 5 h/week on Pro 100 … 2.7 h on Pro 500 Fastest). [OAI]

## How it works (published)
- Audio goes straight to the model as audio tokens; it can start the first step while you are still talking. [OAI]
- One GPT-6-family model (GPT-6.1 Terra per [SC][SA]) streams "live video and audio … see, listen, think, and act in parallel". [MS]
- The screen is a **live video feed of the whole desktop**, not screenshots, and keeps running while actions run. [OAI]
  Whether it reads the accessibility tree is not published.
- Acts: clicks, types, navigates; draws on an overlay; adjustable mouse speed; Screen Recording + Accessibility. [OAI][MS]
- Verification: no published step; the continuous video replaces "screenshot, act, screenshot". [OAI][SA]
- Speed: reaction 17× faster (Default) / 26× (Fastest) than old computer use; OSWorld 2.1 tasks ~11 min → ~2 min. [OAI]
- Limit: slow apps and sites still slow it down. [OAI]

## Safety
- Fast probes check what it is about to say/do; flags go to a second reasoning model; synchronous, can stop an action. [SC][OAI]
- Pauses a few seconds before sending a message or permanently deleting files. [OAI]
- Moving the mouse takes control back; Esc twice; on-screen stop; start shortcut. [OAI]
- Screen images, video and audio are not saved unless a safety check flags something. [OAI]

## Complaints and limits
- Stops at macOS permission prompts; not while locked; heavy battery. [MS] Usage runs out fast. [OAI]

## Design ideas for an open clone (inferred, not confirmed for Skydive)
1. Stream change-gated, downscaled, timestamped frames (ScreenCaptureKit).
2. Realtime voice; start on partial transcripts.
3. Accessibility tree first, pixel grounding as fallback; re-check the element before acting.
4. Small fast decision model beside the planner (done? stale plan? risky?).
5. One command per line, executed as soon as complete (pipelined).
6. Wait for idle (screen still / AX settled), not fixed sleeps.
7. Mouse movement takes over; Esc twice stops; confirm send/delete/buy with a short pause.
8. A guide mode that only draws and never acts.
