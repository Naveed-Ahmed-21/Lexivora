# Task 13 — Articulation, Speaking & Assignment Requirements Audit

**Deadline target:** January 2, 2027  
**Constraint:** Zero paid APIs, AI remains disabled (`AI_ENABLED=false`), Task 12 multi-user isolation preserved intact.

## Implementation status matrix

| Requirement | Status | Implementation / Honest Notes |
| --- | --- | --- |
| Word pronunciation speaking | **Fully implemented** | Uses 1,000-word curated library, TTS reference playback, STT capture, transcript match feedback, and UID-scoped history. |
| Sentence speaking & clarity comparison | **Fully implemented** | Wagner–Fischer sequence alignment highlighting matched, missing, substituted, and extra words with coverage meter and targeted suggestions. |
| One-minute topic speaking | **Fully implemented** | 33 curated topics (`om_001`–`om_033`, balanced across Beginner, Intermediate, Advanced), 60-second active listening countdown (`_OneMinuteTargetTimerCard`), early stop, permission/error handling, transcript capture, and completion summary. |
| Speaking pace & delivery guidance | **Fully implemented (estimated)** | Computes `WPM = recognizedWordCount / (durationMs / 60000.0)` when `duration >= 1.5s` on multi-word exercises; classifies `Slow / deliberate` (`<90`), `Steady pace` (`90–155`), `Brisk pace` (`156–185`), and `Very fast` (`>185`); shows listening time, word count, and honest caveats. |
| Structured roleplay (Interview, Meeting, Daily Conversation) | **Fully implemented (scripted, offline)** | 72 structured scenarios (24 Daily Conversation, 24 Interview Practice, 24 Meeting Practice) with talking points, sample responses, **speech OR typed response**, and completion summaries. Clearly labeled **not AI roleplay**. |
| Speaking progress & multi-user isolation | **Fully implemented** | `SpeakingStats` aggregates sessions, attempts, words practiced, total speaking duration, and recognized word count; strictly scoped to the active Task 12 identity (`guest:<id>` / `user:<uid>`). |
| Phoneme-level pronunciation scoring | **Not implemented** | Device STT returns text transcripts only. No phoneme accuracy score is fabricated or claimed. |
| Word stress & intonation analysis | **Not implemented** | Requires specialized acoustic/speech-assessment models not available on zero-budget device APIs. Disclosed explicitly in UI feedback cards and documentation. |
| Live interactive AI roleplay | **Not implemented (disabled)** | Cloudflare Workers backend foundation exists with `AI_ENABLED=false`; no paid LLM APIs are enabled. Scripted offline scenarios are used honestly instead. |

## Task 13 targeted additions

- Added `SpeakingPaceBand` (`verySlow`, `steady`, `brisk`, `veryFast`) with learner-friendly delivery guidance in `speaking_feedback.dart`.
- Displayed **Words heard**, pace band label, delivery guidance, and explicit stress/intonation limitation note inside `SpeakingResultView`.
- Added `totalDurationMs`, `formattedTotalDuration`, and `totalRecognizedWordCount` to `SpeakingStats` and displayed **Speaking time** in `SpeakingHomeScreen`.
- Added 6 requested One-Minute Speaking topics (`om_028`–`om_033`, bringing One-Minute topics to **33** and total structured exercises to **105**):
  - Beginner: `Introduce yourself`, `Describe your daily routine`
  - Intermediate: `Describe your favourite book`, `Talk about your career goals`
  - Advanced: `Explain why communication matters`, `Describe a memorable experience`
- Added **typed response support** (`submitTypedResponse` + `_TypedResponsePanel`) for conversation/structured roleplay prompts so learners can respond via keyboard or speech recognition without fabricating duration or WPM.

## Honest limitations

- Estimated WPM reflects recognized words divided by active listening time, not continuous voice-activity duration.
- Very short recordings (`< 1.5s`) and single-word exercises intentionally omit WPM and pace band ratings.
- All structured scenarios are curated offline self-practice prompts, not dynamic AI-generated replies.

