% Lilt: levels a voice without flattening its rhythm.
%
% An audio plugin for podcast, voice-over and dialogue editors who even out a voice by
% hand. It listens one second ahead, sets its gain in the pause before each phrase, and
% barely moves while a syllable sounds. A compressor can level as hard, but only by
% moving its gain fast, which flattens the 2-8 Hz syllable rhythm, or by moving it
% slowly, which gets the first words after every level change wrong.
%
% Files
%   Lilt         - the plugin (audioPlugin): Target, Evenness, Rhythm, Ceiling, Listen.
%                  Also Lilt.reference (whole-signal leveller) and Lilt.measure.
%   liltDemo     - hear raw / best compressor / Lilt on a reading with level jumps,
%                  and see the level and the envelope spectrum. liltDemo('file.wav')
%                  does it on your own recording. liltDemo('steps') runs the
%                  1 kHz tone step test (attack, release, ratio).
%   liltEvaluate - the test: Lilt against 216 compressor settings on held-out
%                  LibriSpeech speakers (downloads the 346 MB set if it is missing).
%   LiltTest     - unit tests: plugin = reference, latency, ceiling, null test,
%                  level jumps, noisy lead-ins, knobs, 1 kHz tone steps,
%                  compiled VST3 = MATLAB class.
%
% Try it in 30 seconds
%   liltDemo                         % about 30 s, then it plays all three
%   liltDemo('steps')                % the 1 kHz step test, plotted
%   audioTestBench(Lilt)             % your own audio through the plugin
%   generateAudioPlugin -vst3 Lilt   % or -au, for your DAW
%   runtests('LiltTest')
%
% Result (back-test on public data, LibriSpeech test-clean, CC BY 4.0; held-out
% speakers 21-40, each read with takes moved by up to 12 dB; no real users)
%   Level error of each take's first second: 6.5 dB raw, 1.3 dB with Lilt.
%   On the 15 speakers where some compressor setting levelled as well as Lilt, Lilt
%   kept more syllable rhythm on all 15, by 1.8 dB on average (95% interval 0.8 to
%   3.3 dB). On the other 5, none of the 216 settings levelled as well as Lilt.
%   Rerun: liltEvaluate('test').
%
% Limits
%   1 s of latency (reported to the DAW), so not for live monitoring. Tested on read
%   speech with take changes we made by scaling; not yet on singing or on real
%   multi-mic interviews. The plugin window uses MATLAB's generated controls.
%
% Requires MATLAB R2026b with Audio Toolbox, Signal Processing Toolbox and
% DSP System Toolbox; MATLAB Coder and a C++ compiler to build VST3/AU.
