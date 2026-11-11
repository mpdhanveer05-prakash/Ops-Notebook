# Session Handoff

> For whichever Claude session (desktop chat or terminal) picks up this work next. Read this, then `Progress_Tracker.md`.
> Rule: only ONE session writes to `02_Courses/` at a time. Before starting, check the "Active session" line below and the newest file times.

**Active session:** desktop chat, started 2026-11-12 01:05 IST, writing C01 lessons (assignment below).
**Terminal session:** paused on usage limit (auto-resumes 03:40 IST). Per the owner's instruction it must **wait** for the chat to hand over before writing course content.

## Current assignment (C01 lesson writing, Phase 5)

Reference standard: `01_Master_Curriculum/Lesson_Writing_Guide.md`; exemplar C01-L01 (complete).

| Lessons | Owner | State |
|---|---|---|
| L01 | terminal (earlier) | complete |
| L16, L17 | terminal (earlier) | lesson text done; exercises being added by the chat |
| L02, L03, L04 | chat, author A | in progress |
| L05, L06, L07 | chat, author B | in progress |
| L08, L09, L10 | chat, author C | in progress |
| L11, L12, L18 (+ `brewbase-mini` server/client) | chat, author D | in progress |
| L13, L14, L15 | chat, author E | in progress |

How to see what is really finished: `python 28_Curriculum_Development/_tools/check_lessons.py --course C01` (a lesson with no errors and its lab folder present is complete).

## If you are taking over

1. Run the checker above; finish only lessons that fail it, or that have no file.
2. Then: C01 course-level review (consistency between lessons, brewbase-mini reuse), update `Progress_Tracker.md`, and commit.
3. Next course in order: C02 (see Progress_Tracker "Next steps").
4. Update the "Active session" line when you start, and again when you stop.
