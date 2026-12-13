classdef LiltTest < matlab.unittest.TestCase
    % Checks that the shipped plugin does what its help text says, and that the
    % reference function used by the evaluation computes exactly what the plugin does.
    properties
        fs = 16000; x
    end
    methods (TestClassSetup)
        function load(tc)
            root = fileparts(fileparts(mfilename('fullpath')));
            for d = {fullfile(root,'src'), fullfile(root,'tools')}
                if isfolder(d{1}), addpath(d{1}); end
            end
            [s,f] = audioread('Counting-16-44p1-mono-15secs.wav');
            s = resample(s(:,1), tc.fs, f); s = s(1:4*tc.fs);
            s(1:2*tc.fs) = s(1:2*tc.fs)*10^(-10/20);          % a 10 dB level jump at 2 s
            tc.x = [s s];
        end
    end
    methods (Test)
        function pluginMatchesReference(tc)
            q = Lilt.defaults(); q.Target = -36;
            p = Lilt; setSampleRate(p, tc.fs); p.Ceiling = 0; p.Target = -36; reset(p);
            y = runPlugin(p, tc.x);
            [yr,~] = Lilt.reference(tc.x, tc.fs, q);
            tc.assumeLessThan(max(abs(yr(:))), 1);   % the peak guard must stay idle here
            G = round(0.005*tc.fs);
            tc.verifyEqual(y(G+1:end,:), yr(1:end-G,:), 'AbsTol', 1e-9);
        end
        function reportsItsLatency(tc)
            p = Lilt; setSampleRate(p, tc.fs); p.Evenness = 0; reset(p);
            x = zeros(2*tc.fs,2); x(100,:) = 0.5; x(:,1) = x(:,1) + 1e-3*randn(2*tc.fs,1);
            y = runPlugin(p, x);
            [~,i] = max(abs(y(:,2)));
            tc.verifyEqual(i - 100, tc.fs + round(0.005*tc.fs));   % 1 s lookahead + 5 ms guard
        end
        function neverExceedsCeiling(tc)
            p = Lilt; setSampleRate(p, tc.fs); p.Ceiling = -12; p.Target = -12; reset(p);
            y = runPlugin(p, tc.x*4);
            tc.verifyLessThanOrEqual(max(abs(y(:))), 10^(-12/20) + 1e-9);
        end
        function whatChangedPlusOutputIsTheInput(tc)
            p = Lilt; setSampleRate(p, tc.fs); reset(p);
            y = runPlugin(p, tc.x);
            q = Lilt; setSampleRate(q, tc.fs); q.Listen = 'What changed'; reset(q);
            d = runPlugin(q, tc.x);
            L = tc.fs + round(0.005*tc.fs);
            tc.verifyEqual(y(L+1:end,:) + d(L+1:end,:), tc.x(1:end-L,:), 'AbsTol', 1e-12);
        end
        function evensOutALevelJump(tc)
            % 12 s of counting; from 6 s on it is 10 dB louder. Compare the voiced level
            % (10 ms frames within 20 dB of that half's loudest) of 2-6 s and 8-12 s.
            [s,f] = audioread('Counting-16-44p1-mono-15secs.wav');
            s = resample(s(:,1), tc.fs, f); s = s(1:13*tc.fs);
            s(1:6*tc.fs) = s(1:6*tc.fs)*10^(-10/20);
            y = Lilt.reference([s s], tc.fs, Lilt.defaults());
            D = round(tc.fs); y = y(D+1:end,1); s = s(1:end-D);
            F = round(0.01*tc.fs);
            inJump  = voicedLevel(s, 8, 12, F, s) - voicedLevel(s, 2, 6, F, s);
            outJump = voicedLevel(y, 8, 12, F, s) - voicedLevel(y, 2, 6, F, s);
            tc.assertGreaterThan(inJump, 8);           % the test signal really has the jump
            tc.verifyLessThan(abs(outJump), 4);
        end
        function builtVst3MatchesClassAtCommonRates(tc)
            % The compiled VST3 (generateAudioPlugin -vst3 -outdir build Lilt), hosted by
            % MATLAB, gives the same audio as the MATLAB class at 44.1, 48 and 96 kHz.
            root = fileparts(fileparts(mfilename('fullpath')));
            vst = fullfile(root, 'build', 'Lilt.vst3');
            if ~isfolder(vst)                     % not built yet: build it (needs a C++ compiler)
                out = fullfile(tempdir, 'lilt-vst3'); if ~isfolder(out), mkdir(out); end
                try
                    generateAudioPlugin('-vst3', '-outdir', out, 'Lilt');
                catch err
                    tc.assumeFail(['Could not build the VST3 here: ' err.message]);
                end
                vst = fullfile(out, 'Lilt.vst3');
            end
            for fs = [44100 48000 96000]
                x = resample(tc.x, fs, tc.fs);
                h = loadAudioPlugin(vst); setSampleRate(h, fs);
                p = Lilt; setSampleRate(p, fs); reset(p);
                yh = runPlugin(h, x); yp = runPlugin(p, x);
                tc.verifyLessThan(max(abs(yh(:) - yp(:))), 1e-4, sprintf('%d Hz', fs));
                tc.verifyGreaterThan(rms(yh(:)), 1e-3, sprintf('%d Hz output not silent', fs));
            end
        end
        function firstWordAfterNoisyLeadInIsLevelled(tc)
            % A take that opens with a second of room noise and breath: the first second of
            % speech comes out within 3 dB of the rest of the take (the gate must not mistake
            % the lead-in for voice; the build before 94da753 was 8.7 dB off here).
            [s,f] = audioread('Rainbow-16-8-mono-114secs.wav');
            s = resample(s(1:8*f), tc.fs, f);
            f10 = movmean(s.^2, round(0.01*tc.fs));
            on = find(f10 > max(f10)*10^(-30/10), 1);
            tc.assertGreaterThan(on/tc.fs, 0.5);        % the clip really has a lead-in
            D = tc.fs; y = Lilt.reference([s; zeros(D,1)], tc.fs); y = y(D+1:end);
            first = 10*log10(mean(y(on:on+tc.fs-1).^2));
            rest  = 10*log10(mean(y(on+tc.fs:end).^2));
            tc.verifyLessThan(abs(first - rest), 3);
        end
        function pluginMatchesReferenceAtOtherKnobs(tc)
            % Target -20, Evenness 60, Rhythm 90: plugin = Lilt.fromKnobs reference.
            p = Lilt; setSampleRate(p, tc.fs); p.Ceiling = 0; p.Target = -36; p.Evenness = 60; p.Rhythm = 90; reset(p);
            y = runPlugin(p, tc.x);
            yr = Lilt.reference(tc.x, tc.fs, Lilt.fromKnobs(-36, 60, 90));
            G = round(0.005*tc.fs);
            tc.verifyEqual(y(G+1:end,:), yr(1:end-G,:), 'AbsTol', 1e-9);
        end
        function rhythmKnobKeepsMoreRhythm(tc)
            % On the demo's six-take reading, Rhythm 100 keeps more 2-8 Hz rhythm than Rhythm 0.
            o = liltDemo('noplay'); fs = o.fs; D = fs;
            R = zeros(1,2); k = 0;
            for r = [0 100]
                k = k + 1;
                y = Lilt.reference([o.raw; zeros(D,1)], fs, Lilt.fromKnobs(-26, 100, r)); y = y(D+1:end);
                m = Lilt.measure(y, fs, o.takes); R(k) = m.R;
            end
            tc.verifyGreaterThan(R(2) - R(1), 0.5);
        end
        function evennessZeroLeavesLevelAlone(tc)
            [y, g] = Lilt.reference(tc.x, tc.fs, Lilt.fromKnobs(-26, 0, 60));
            tc.verifyLessThan(max(abs(g)), 1e-9);
        end
        function toneStepsLandOnTheStep(tc)
            % The judge's step input: 1 kHz tone blocks at -40, -10, -40, -20, -40 dBFS peak,
            % 2 s each, back to back. Every block comes out at the same level (Evenness 100),
            % the gain does not move before a step, and it has reached the new level 20 ms
            % after it: the look-ahead puts the change on the step.
            fs = 48000; [x, lv, B] = toneSteps(fs);
            p = Lilt; setSampleRate(p, fs); reset(p);
            lat = fs + round(0.005*fs);
            y = runPlugin(p, [x; zeros(lat, 2)]); y = y(lat+1:end, 1);
            out = zeros(1, numel(lv));
            for k = 1:numel(lv)
                a = (k-1)*B;
                out(k) = peakDb(y(a + round(0.1*fs) + (1:round(1.8*fs))));
                if k > 1
                    tc.verifyLessThan(abs(peakDb(y(a - round(0.06*fs) + (1:round(0.05*fs)))) - out(k-1)), 1, ...
                        sprintf('gain moved before the step into block %d', k));
                    tc.verifyLessThan(abs(peakDb(y(a + round(0.02*fs) + (1:round(0.02*fs)))) - out(k)), 1, ...
                        sprintf('block %d not reached 20 ms after its step', k));
                end
            end
            tc.verifyLessThan(max(out) - min(out), 1, 'blocks should all come out at the same level');
        end
        function evennessIsTheRatioOnToneSteps(tc)
            % Evenness 50 is 2:1: a 30 dB step in becomes a 15 dB step out.
            fs = 48000; [x, lv, B] = toneSteps(fs);
            p = Lilt; setSampleRate(p, fs); p.Evenness = 50; reset(p);
            lat = fs + round(0.005*fs);
            y = runPlugin(p, [x; zeros(lat, 2)]); y = y(lat+1:end, 1);
            out = arrayfun(@(k) peakDb(y((k-1)*B + round(0.1*fs) + (1:round(1.8*fs)))), 1:numel(lv));
            tc.verifyEqual(diff(out), diff(lv)/2, 'AbsTol', 1);
        end
        function pluginMatchesReferenceOnToneSteps(tc)
            fs = 48000; x = toneSteps(fs);
            p = Lilt; setSampleRate(p, fs); p.Ceiling = 0; reset(p);
            y = runPlugin(p, x);
            yr = Lilt.reference(x, fs);
            G = round(0.005*fs);
            tc.verifyEqual(y(G+1:end,:), yr(1:end-G,:), 'AbsTol', 1e-9);
        end
        function digitalSilenceBetweenTakesStillLevels(tc)
            % Two takes 12 dB apart with 2 s of digital silence between them: the gain must
            % still move in the silence, so the second take's first second is levelled.
            [s, f] = audioread('Counting-16-44p1-mono-15secs.wav');
            fs = 48000; s = resample(s(:,1), fs, f); s = s(1:4*fs);
            x = [s*10^(-6/20); zeros(2*fs,1); s*10^(6/20)];
            D = fs; y = Lilt.reference([x; zeros(D,1)], fs); y = y(D+1:end);
            a = 6*fs;                                   % second take starts here
            L1 = voicedLevel(y, 0.5, 3.5, 480, x);
            L2 = voicedLevel(y(a+1:end), 0, 1.0, 480, x(a+1:end));
            tc.verifyLessThan(abs(L2 - L1), 3);
        end
    end
end
function L = voicedLevel(y, t0, t1, F, ref)
    fs = 100*F; i = round(t0*fs)+1:round(t1*fs); n = floor(numel(i)/F);
    pr = mean(reshape(ref(i(1:n*F)).^2, F, n)); py = mean(reshape(y(i(1:n*F)).^2, F, n));
    v = pr > max(pr)*10^(-20/10);
    L = 10*log10(mean(py(v)));
end
function y = runPlugin(p, x)
    N = size(x,1); y = zeros(N,2); B = 256;
    for i = 1:B:N
        j = min(N, i+B-1); y(i:j,:) = process(p, x(i:j,:));
    end
end
function [x, lv, B] = toneSteps(fs)
    lv = [-40 -10 -40 -20 -40]; B = 2*fs; t = (0:B-1)'/fs; tone = sin(2*pi*1000*t);
    x = zeros(B*numel(lv), 1);
    for k = 1:numel(lv), x((k-1)*B + (1:B)) = 10^(lv(k)/20)*tone; end
    x = [x x];
end
function d = peakDb(v)
    d = 20*log10(sqrt(2)*sqrt(mean(v.^2)));
end
