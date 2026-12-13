# Lilt

Lilt is a look-ahead voice compressor that keeps the rhythm of speech. It levels a voice without flattening it, and it was built for the AES MATLAB Plugin Hackathon 2026, whose theme is dynamic range compression.

The primary m-file, [src/Lilt.m](src/Lilt.m), opens with the block of comments the task asks for: what the plugin is for (spoken voice: podcast, interview, dialogue, voice-over and audiobook tracks; not drums or the mix bus), how it works as a compressor (Target is the threshold, Evenness the ratio) and what is new in it.

It is a MATLAB audio plugin, built as an `audioPlugin` class. The same code runs inside MATLAB, where it is measured against MATLAB's own `compressor`, and compiles to VST3 and AU with `generateAudioPlugin`.

![Raw, best compressor and Lilt on a reading with six takes at different levels](docs/liltDemo.png)

*`liltDemo` output. Raw: six takes at 0, -10, +6, -6, +9 and -3 dB. Middle: the only setting out of 216 that gets the first words as right as Lilt does (20:1, 1 ms attack, 2 s release). Bottom: Lilt. In the envelope spectrum, the 2-8 Hz band is where syllables live, and the compressor sits lowest there.*

![The 1 kHz step test: input blocks at -40, -10, -40, -20, -40 dBFS; Lilt's output and gain at Evenness 100 and 50](docs/liltSteps.png)

*`liltDemo('steps')` output: the step test from the judge's brief, run through the plugin. Every block settles within 4 ms; Evenness 50 gives 2:1.*

**Try it in 30 seconds** (MATLAB R2026b with Audio Toolbox):

```matlab
addpath src
liltDemo                        % raw / best compressor / Lilt, plotted then played
liltDemo('myvoice.wav')         % the same on your own recording
liltDemo('steps')               % the 1 kHz step test: attack, release, ratio
audioTestBench(Lilt)            % play anything through the plugin
generateAudioPlugin -vst3 Lilt  % or -au, then load it in your DAW
```

## Why

Editors even out a voice before mixing: a guest leans in and away from the mic, or takes from different days sit next to each other. A compressor can do this in two ways, and both have a cost:

- Fast settings move the gain at the speed of the syllables. The voice ends up even, but the 2-8 Hz rise and fall that carries its rhythm gets ironed out.
- Slow settings keep that rhythm, but they are late every time the level changes, so the first words after each change come out too loud or too quiet.

That's why so many editors still ride clip gain by hand. Lilt does what they do. It listens one second ahead and works out how loud the next stretch of voice is. It moves the gain in the pause before that stretch, and holds it nearly still while a syllable sounds.

## How it uses MATLAB

| Piece | What it does here | File |
|---|---|---|
| `audioPlugin` class, `audioPluginInterface`, grid layout | the plugin and its five controls | [src/Lilt.m](src/Lilt.m) |
| `setLatencyInSamples` | reports the 1 s lookahead plus the 5 ms peak guard to the DAW | [src/Lilt.m](src/Lilt.m) |
| `validateAudioPlugin`, `generateAudioPlugin -vst3/-au` | code generation, VST3 and AU builds | [check.sh](check.sh) |
| `loadAudioPlugin` | hosts the compiled VST3 inside MATLAB and checks that it matches the class at 44.1, 48 and 96 kHz | [tests/LiltTest.m](tests/LiltTest.m) |
| `compressor` | the baseline: 216 settings of ratio, attack, release and threshold | [src/liltEvaluate.m](src/liltEvaluate.m) |
| `audioTestBench` | try the plugin on any file | |
| `matlab.unittest` | 16 tests (14 in LiltTest, 2 in HarnessTest), run by `./check.sh`; latest run in [evidence/checks.txt](evidence/checks.txt) | [tests/](tests) |

## Check it yourself

Evidence, stated plainly: there are no real users yet, because Lilt was built for this hackathon. What there is instead: a back-test on LibriSpeech test-clean against MATLAB's compressor, and our own break tests. Each one reruns from the repo with one command.

> **Claim:** at the same level accuracy, Lilt keeps more of a voice's syllable rhythm than any setting of a standard compressor.
> **Evidence type:** back-test on public data (LibriSpeech test-clean), not real users.
> **Data:** [LibriSpeech test-clean](https://www.openslr.org/12) (CC BY 4.0), held-out speakers 21-40 by ID, one 60 s programme each, with every utterance (take) moved by a seeded gain of up to ±12 dB, at 48 kHz. **Baseline:** MATLAB Audio Toolbox `compressor`, 216 settings, run here. No published score exists on this split.
> **Result:** the level error of each take's first second drops from 6.5 dB to 1.3 dB. On the 15 speakers where some compressor setting levelled as well as Lilt, Lilt kept more 2-8 Hz rhythm on all 15, by +1.8 dB on average (95% interval 0.8 to 3.3 dB). On the other 5, none of the 216 settings levelled as well as Lilt.
> **Rerun:** `liltEvaluate('test')` (downloads the data if missing), then `python3 evidence/interval.py mean evidence/results-test.csv marginJ --seed 2026` for the interval. Per-speaker numbers: [evidence/results-test.csv](evidence/results-test.csv). The plan was fixed before the first run, and every change since is logged: [evidence/EVAL_PLAN.md](evidence/EVAL_PLAN.md).
> **Limits:** the take changes were made by scaling clean read speech, not recorded with real mic moves; the metrics are ours.

On a second measure, the spread of the 2 s level, the result is weaker: Lilt keeps more rhythm on 11 of 14 speakers, by +0.6 dB on average (95% interval 0.1 to 1.4 dB). A slow compressor gets close on that measure because it is only late at the changes.

Our own break tests, in [tests/LiltTest.m](tests/LiltTest.m):
- the compiled VST3 gives the same audio as the MATLAB class;
- output plus "What changed" nulls back to the input;
- no sample goes above the Ceiling;
- a 10 dB jump comes out under 4 dB;
- a take that opens with a second of room noise still gets its first word right (an earlier build was 8.7 dB off there);
- the plugin matches the reference at other knob settings, Evenness 0 leaves the level alone, and Rhythm 100 keeps more rhythm than Rhythm 0.

## What doesn't work yet

- Lilt has 1 s of latency. The DAW compensates for it, but that rules out live monitoring.
- It hasn't been tested on singing or on real multi-mic interviews, only on read speech with take changes made by scaling.
- The plugin window uses the controls MATLAB generates: no meters or custom drawing.
- The detector runs on the mono sum and both channels get the same gain.
