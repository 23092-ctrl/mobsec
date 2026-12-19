# MOBSEC learning path and placement

## Learning path (implemented, laptop-tested, emulator-tested)
- `app/assets/mobsec/curriculum.json`: 23 units in 5 stages (beginner → expert), each with domain,
  prerequisites, lessons and labs; every one of the 58 labs is in exactly one unit.
- `learning_path.dart` computes mastery per unit from existing progress (solve times, hints, wrong
  flags, lessons): not started, exposed (lessons only), practising, assisted (solved with hints),
  independent, mastered, review due (21 days). Lessons alone never count as mastery; more than 3 wrong
  flags in a lab is treated as guessing, not evidence. No data migration: earlier progress maps directly.
- `next()` recommends, with a reason (EN/FR): remedial first (lesson, or an easier lab), then review,
  then the next ready unit. Shown on Home ("NEXT FOR YOU"), the path screen and the coach ("what next").
- Tests: `app/test/mobsec_learning_path_test.dart` (18): curriculum consistency, mastery rules, five
  learner scenarios, placement by evidence, review, reasons, old progress files.

## Placement test (new; implemented, laptop-tested, emulator-tested)
- `app/lib/mobsec/placement.dart`, screen in `path_ui.dart`. Six core domains (linux, networking,
  crypto, web, logs, forensics) × 3 tiers; 18 questions with documented answers and explanations, EN/FR.
- **Adaptive:** each domain starts at the basic question; a right answer leads to the next tier; the
  first miss or "I don't know" ends the domain. A beginner answers 6 questions, an expert 18.
- **Guessing:** a level is the count of right answers in a row from the basic tier, so one lucky guess
  cannot skip a tier, and "I don't know" is always offered. One guess per domain can still raise the
  level by one; that only unlocks units, it never awards mastery.
- **Result:** level per domain, strengths and gaps, entry stage (beginner if the Linux basics are
  missed, else by total score), and the first lesson of each gap domain.
- **Separate from mastery:** stored as an optional `placement` field; units up to the matching stage
  are *assessed*: prerequisites satisfied and skipped by recommendations, shown as "Assessed by
  placement (not mastered)". Mastery still needs solved labs. Expert units are never placed.
- **Retake:** replaces only the placement; solved labs, hints and mastery are untouched.
- **Offline:** pure Dart, no network.
- Tests: `app/test/mobsec_placement_test.dart` (8): bank shape, simulated beginner (6 questions,
  beginner entry, nothing assessed), intermediate (units skipped, mobile unlocked, privesc not),
  advanced (advanced units unlocked, expert not), no tier jump after a miss, never mastery, retake.

## Emulator (1.1.0, upgrade over 1.0.1 data)
- Home offers the placement to a new learner; existing progress loaded after upgrade.
- Placement taken through the UI as a simulated intermediate learner: 13 questions, levels linux 2,
  others 1, entry "Foundations"; saved in progress.json.
- Path screen afterwards: 7 units "Assessed by placement (not mastered)", 0 of 23 mastered.
- After solving mob-01 with coach hints and mal-01 offline, then force-stop and cold start: progress,
  hints and placement persisted; Home recommends "Encoded is not encrypted" with the reason "You solved
  'Android app security' with help: solve … without hints to show it".
- Known wording gap: when no domain is at level 0 the summary prints "To learn first: —".
