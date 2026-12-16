# Freefall (owner's fork): reliability run, document index

Date: 2026-12-16. Repo: ~/freefall, branch `local-fixes`, HEAD 87f7be8.
Goal of the run: make Freefall reliable enough for the owner's daily use on his own Mac, by extending what the
repo already has. Start simple, upgrade later.

**Where to start:** read `40-plan.md`. It is the one document the builders follow. Sections 7 (the owner's
15-minute script), 10.1 (the done gate) and 10.2 (what the documents disagreed on) are the short version.

Status: the plan is waiting for the owner's approval. No code has been changed by this run yet.

## Documents on disk

| File | What it is | Author | Status |
|---|---|---|---|
| `input/01-owner-findings.md` | What the owner saw fail, in his words, and his current setup | orchestrator | input |
| `input/02-skydive-notes.md` | How OpenAI Skydive works, from public sources (covers R-DOC-01) | orchestrator | input |
| `input/03-architecture-map.md` | Map of the app, the brain and the protocol | orchestrator | input |
| `research/02-local-models.md` | Local models that can run on this Mac, with what was measured | research | verified once |
| `research/03-repo-capabilities.md` | What the repo already supports and where to extend it (covers R-DOC-03) | research | verified once |
| `research/04-testing.md` | How to test a desktop agent from its logs; the 10-task owner script | research | verified once |
| `10-requirements.md` | Problem, goals, journeys, the requirement catalogue (R-… IDs), open questions | PM | draft |
| `20-ceo-decision.md` | Scope, the demo slice, the done gate, what we may and may not claim | CEO | decided, owner to confirm |
| `30-frappe-feasibility.md` | Feasibility review of the Python brain ("Frappe" is the template's word). Findings F1 to F14, estimates | senior agent dev | draft |
| `31-architecture.md` | Architecture and feasibility for the Swift app and the protocol. Risks S1 to S9 | senior Mac dev | draft |
| `40-plan.md` | **The plan** (version 2, verifier fixes applied). Decisions, data model, wire and function contract, demo data, the owner's script, rules for builders, file ownership, the gate, conflicts resolved, 19 tickets | PM | for approval |
| `tickets.json` | The same 19 tickets, machine-readable (16 core, 2 stretch, 1 gate) | PM | for approval (v2) |
| `41-plan-review.md` | Verifier review of 40 and the tickets: 24 findings fixed (plan v2), 16 rejected, open risks | verifier | done |
| `README.md` | This index | PM | |

## Missing

| File | Why | Fixed by |
|---|---|---|
| `research/01-fundamentals.md` | The research on the papers ran, but the file was not saved. Paper facts quoted in 10 and 20 are UNVERIFIED until it is back. | Ticket T-13 (R-DOC-02) |

## Written during the build (not on disk yet)

| File | What it will hold | Written by |
|---|---|---|
| `qa/baseline.md` | Both test suites on the untouched tree: counts, run times, flaky suites | T-01 |
| `qa/owner-test-script.md` | The owner's 23 steps with exact commands, reset steps, allowed claims | T-15 (T-19 adds step 24) |
| `qa/build-and-quit.md` | `make app-stable`, the Quit check, the FixtureApp run | T-16 |
| `qa/stt-check.md` | On-Mac speech-to-text check (stretch) | T-19 |
| `build-messages.md`, `build-log.md` | Requests between roles, and what each ticket did | all builders |
| `51-gate-results.md` | Pass or fail with evidence for each gate item, and the frozen commit | T-17 |
| `54-fixes.md` | Defects found by QA and how they were fixed | fix round |
| `60-build-report.md` | What was built, verified, cut, and the next actions | PM |
| `61-ceo-signoff.md` | Go, go with caveats, or no-go | CEO |

## Related files outside this folder

| File | What it is |
|---|---|
| `tools/freefall-local.run.json` | The run file: roles, environment rules, the research briefs |
| `scripts/diag/grade.py`, `scripts/diag/preflight.sh` | Log grader and preflight check (created by T-12 and T-15) |
| `tests/fixtures/reliability/demo-session.jsonl` | Invented session log for the grader (created by T-12) |

## Notes

- Check the tickets with:
  `python3 ~/.claude/skills/product-build/scripts/check_tickets.py ~/freefall/tools/freefall-local.run.json`
  (run on 2026-12-16: 19 tickets, no errors).
- Hours in the tickets are engineer-hours taken from `30-frappe-feasibility.md`. How long an agent really needs
  is not measured yet (UNVERIFIED); `40-plan.md` 10.2 C15 says how to check early.
- This folder sits under `docs/`, which also holds the project's public website files. Nothing here is
  committed or pushed in this run (`40-plan.md` D19).
