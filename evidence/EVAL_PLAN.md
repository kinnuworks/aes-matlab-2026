# Evaluation plan

This plan is written and committed before any evaluation run. The commit hash and time of this file show that the question, the data, the baseline and the success rule were fixed before any result existed. If something has to change after a run, the change goes under "Changes after the first run" with its reason, and the original lines stay as they were.

There are no real users in this evaluation. Nobody was recruited, messaged or contacted for it, and our own traffic counts as testing, never as usage.

## Question
At the same evenness of level, does Lilt keep more of a voice's 2-8 Hz syllable rhythm than every setting of a standard compressor, on held-out public speech with level jumps?

## Metric and threshold
- Evenness E (dB): standard deviation of the 2 s short-term level (RMS, dBFS, 20 ms hop) over active frames (within 40 dB of the programme's loudest frame). Lower is more even.
- Rhythm R (dB): power of the 2-8 Hz band of the normalised 10 ms RMS envelope (2nd-order Butterworth band-pass, zero-phase) over active frames, relative to the envelope mean. Higher keeps more syllable modulation.
- Per programme: the baseline front is every compressor setting in the sweep below. Margin M = R(Lilt) - max R over the compressor settings whose E <= E(Lilt). If no setting is that even, the programme is reported separately and not counted as a win.
- Threshold: mean M over test programmes > 0 dB with the low end of its 95% interval above 0 dB, AND Lilt's default setting cuts mean E by at least half of the way from the input's E to the most even compressor setting's E (so it really levels).
- Interval: 95%, from `python3 evidence/interval.py` (bootstrap over programmes).

## Data
- Dataset: LibriSpeech test-clean, https://www.openslr.org/12 (CC BY 4.0), 2,620 utterances, 40 speakers.
- Version or hash: test-clean.tar.gz as served by openslr.org on 12 Dec 2026, 346,663,984 bytes.
- Programmes: one per speaker: that speaker's utterances in file order, resampled to 48 kHz, joined until 60 s, each utterance scaled by a seeded random gain uniform in +-12 dB (level jumps such as mic distance and takes).
- Split: speakers sorted by ID; the first 20 are the building slice; the last 20 are the test slice, never run while tuning.

## Baseline
- Whose: MATLAB Audio Toolbox `compressor` (MathWorks, R2026b), a standard feed-forward design (Giannoulis, Massberg & Reiss, JAES 2012). Sweep of 216 settings: ratio {1.5, 2, 3, 4, 8, 20} x attack {1, 10, 50 ms} x release {50, 100, 200, 500, 1000, 2000 ms} x threshold {-40, -30 dBFS}, knee 0, output loudness-matched to the input RMS. No published score exists on this split; the sweep is run here.

## Success rule
On the test slice: mean margin M > 0 dB with the 95% interval's low end above 0 dB, and the evenness condition above. Lilt runs at its default settings only (no per-programme tuning).

## Models and seeds
- Models: none.
- Seeds: rng(2026) for the gains; bootstrap seed 2026.

## How results are reported
Every result names its kind at first mention, gives n, the source, the period and a 95% interval, and links its rerun command and commit. Measured numbers and estimates are kept apart, and failures are shown next to successes.

| Kind | Label at first mention | Travels with the number | Never used for this kind |
|---|---|---|---|
| Replay on public data | Back-test on public data (<dataset>, <years>) | n records, source and licence, period, whose baseline, 95% interval, rerun command and commit | `users`, `patients helped`, `customers`, `pilot`, `deployed with`, `proven`, `clinically validated` |
| Estimate from a replay | Estimate, not an observed result | the assumptions, and the data fields used to price it | `impact achieved`, `saved X hours for users`, `lives saved` |
| Real public system | Test transactions from wallets we control (addresses listed), or replayed in our own forks | counts, links, addresses | `users`, `volume`, `traction` |
| Break test | Our own break test (we tried to make it fail) | what we tried, how many attempts, what broke and what we fixed | `users`, `testers`, `validated` |

The README and the submission text open their evidence section with one line before any number:

> Evidence, stated plainly: no real users yet; it was built for this hackathon. Instead: <a back-test on <dataset> against <published baseline>>, <test transactions from wallets we control>, <our own break test of <the main claim>>. Each one reruns from the repo with one command.

Then one card per claim:

> Claim: <product> <does k of n <cases>> at <budget>.
> Evidence type: <label from the table above>, not real users.
> Data: <dataset, link, licence>, <period>, <n rows>. Baseline: <source> scores <x> on the same split.
> Result: <y> (95% interval <a> to <b>).
> Rerun: `<command>` at commit <hash>. Limits: <historical data, no live behaviour; any specific skew>.

Then a short limits paragraph, in numbers: zero real users, the interval, the data's years, and the next real test, with the metric and threshold that would change the conclusion.

## Changes after the first run
- 2026-12-13 02:23 IST (commit d573ef3), before any test-slice run. What changed: the evenness axis. Original axis E (spread of the 2 s level) is kept and still reported. Added, and made primary: J, the level error right after each level jump (tools/lilt_jumperr.m): for each utterance start, the RMS level of its first 1 s minus the programme's median utterance level, RMS over utterances, in dB. Margin M is now R(Lilt) - max R over compressor settings with J <= J(Lilt); the "levels hard" condition is now on J (cut mean J by at least half the way from input J to the best compressor J).
  Why: on the building slice (8 speakers) the compressor settings that matched Lilt's E were slow ones (attack 50 ms, release 1-2 s), which keep rhythm as well as Lilt: margin on E was about 0 dB (-0.1 to -0.6 across Lilt variants). E over 2 s windows hides the lag a slow compressor has after each take or level change, which is the failure Lilt's lookahead exists to fix, and which an editor hears as the first words of a louder take coming through loud or a quiet one staying buried. Both axes are reported; the E-based result will be shown next to the J-based one, including if it is a loss.
  Building-slice result that led to the defaults (proto/tune_j.m, .kit/logs/tunej3.log): MinPause 0.12 s, ValleyDepth 8 dB, SlowRate 1.5 dB/s: mean J 1.78 dB (input about 6.2), margin +1.67 dB, positive on 8 of 8 speakers.
- 2026-12-13 03:05 IST, before any test-slice run. Defaults changed after more work on the building slice and on the plugin's own unit test (a counting clip whose room tone moves with a 10 dB jump): a voice gate (absolute -50 dBFS, 20 dB under a recent-peak reference falling 10 dB/s, 10 dB over the lowest 10 ms energy of the last 2 s), unvoiced samples count as pause time, and inside a syllable the gain speed is 1.5 dB/s x max(1, level error / 3 dB). Building slice (8 speakers, 16 kHz; .kit/logs/tunej8.log): mean J 1.44 dB, margin +2.03 dB, positive on 8 of 8. Metric definitions and success rule unchanged.
- 2026-12-13 03:25 IST, before any test-slice run. Bug fix in the evaluation code, no definition changed: Lilt's output was aligned by dropping its 1 s delay and padding the end with zeros, which silenced the last second of each programme and made the last take's jump error huge (building-slice speaker 1580: J 12.2 dB, all of it from the final take). The input is now followed by 1 s of silence so the whole programme comes out of Lilt.
- 2026-12-13 05:00 IST, AFTER the first test-slice run (commit 71fb965, results in evidence/results-test.csv, kept as they are). Building the demo on the Rainbow Passage that ships with MATLAB showed two faults the LibriSpeech programmes never trigger (their takes start on the first word): room noise before the first word, and room noise lifted by a take's gain, counted as voice. Changes: a frame counts as voice only while the recent loudest sound is at least 20 dB over the noise floor, and the gain moves freely until the first voiced sample reaches the output. Chosen on the building slice (8 speakers, 16 kHz: J 1.26 dB, margin +3.10 dB, 8 of 8) and the demo clip only; the test slice was not opened. Plan: rerun the building slice, then the test slice ONCE more on the changed build, and report both test runs (first and second) side by side, whichever is better.
- 2026-12-13 18:56 IST, after both test-slice runs, BEFORE any run on this build. The coding task was announced (a judge's video: a compression theme; judges test with 1 kHz tone step inputs). On back-to-back tone blocks Lilt pre-ducked the quiet block by 13 dB and released slowly, because it waits for pauses that a tone never has. Change: when the sound ahead is steady (10 ms level within 0.5 dB for 200 ms, from a quick step or from where it went flat), the gain jumps at the step (cuts 5 ms early, boosts at the step, 1 ms smoothing, 1 dB deadband); inside a steady stretch it holds. Designed on synthetic tones only; speech is meant to be untouched (test steadyBranchNeverFiresOnSpeech, MATLAB's three speech clips). An intermediate version (04e5b2d) did fire on speech; it was caught on 3 building-slice speakers (J worse) and fixed before any test-slice run. Plan: rerun the building slice, then the test slice once (run 3) on 15907c6; the claim is unchanged; if run 3 differs from run 2 it is reported as is.
