classdef Lilt < audioPlugin
%LILT A look-ahead voice compressor that keeps the rhythm of speech.
%   What it is for: spoken voice. Podcast and interview tracks, dialogue, voice-over and
%   audiobook narration, where takes, guests and edits arrive at different levels. Put it
%   on the voice track or the dialogue bus. It is not meant for drums, mix bus or live
%   monitoring.
%
%   What it does: it is a two-way compressor around a target level. Target sets the
%   level, Evenness sets the ratio (50% = 2:1, 75% = 4:1, 100% = all the way), and it
%   works both ways, turning quiet passages up as well as loud ones down. A fast
%   compressor evens a voice out by moving its gain at the speed of the syllables, which
%   irons out the 2-8 Hz rise and fall that gives speech its lilt. A slow one keeps that
%   rhythm but is late every time the level changes, so the first words after a guest
%   leans in, or after an edit, come out too loud or too quiet.
%
%   What is new: Lilt listens one second ahead. It works out how loud the next stretch
%   of voice will be, makes its gain change in the pause before it, and barely moves
%   while a syllable sounds. The attack and release happen in the gaps between phrases,
%   so the first word is already at the right level and the syllables keep their shape.
%   Steady sound, such as a test tone, has no rhythm to keep: there the
%   look-ahead puts the whole gain change exactly on the level step, with no overshoot
%   and no release tail. On a 1 kHz step test every block comes out at the same level
%   (Evenness 100, within its +-18 dB range) or at the set ratio, each block settles
%   within 4 ms, and nothing moves before a step except a cut, which starts 5 ms early.
%   See it with liltDemo('steps').
%
%   Evidence: a back-test on public data (LibriSpeech test-clean), not real users.
%   Held-out speakers 21-40, each read with its takes moved by up to 12 dB: Lilt cut
%   the level error of each take's first second from 6.5 dB to 1.3 dB. Against 216
%   settings of MATLAB's compressor, on the 15 speakers where some setting levelled as
%   well as Lilt, Lilt kept more of the syllable rhythm on all 15, by 1.8 dB on average
%   (95% interval 0.8 to 3.3 dB). On the other 5, no setting levelled as well.
%   Rerun it with liltEvaluate('test').
%   Our own break tests: runtests('LiltTest'), 14 tests, among them a 1 kHz tone step
%   test and the compiled VST3 against this class at 44.1, 48 and 96 kHz.
%   validateAudioPlugin passes, MEX included.
%
%   Try it in 30 seconds:
%       liltDemo                 % hear raw / best compressor / Lilt and see why
%       liltDemo('steps')        % the 1 kHz step test: attack, release, ratio
%       audioTestBench(Lilt)     % play your own files through it
%       generateAudioPlugin -vst3 Lilt
%
%   Controls
%       Target    loudness of the voice after Lilt, dBFS RMS of voiced audio (the threshold)
%       Evenness  the ratio: share of the gap to Target that is corrected (0-100 %)
%       Rhythm    how strictly gain changes are kept to pauses (higher = more lilt kept)
%       Ceiling   peak guard: no output sample goes above this (dBFS)
%       Listen    Output, or What changed (the audio Lilt removed or added)
%
%   Latency: 1 s plus 5 ms, reported to the host with setLatencyInSamples, so the DAW
%   lines it up. Use it on a voice track or dialogue bus, not for live monitoring.
%
%   Methods it builds on
%       Level: power mean of voiced samples over the window, with an absolute and a
%       relative gate, as ITU-R BS.1770 gates programme loudness.
%       Rhythm: the 2-8 Hz modulation of the speech envelope, the band that carries
%       syllables (Houtgast and Steeneken 1985, JASA; Ding et al. 2017, Neurosci.
%       Biobehav. Rev.), measured on the envelope divided by its mean.
%       Baseline: MATLAB's compressor, a feed-forward design of the kind Giannoulis,
%       Massberg and Reiss analyse (JAES 2012), swept over 216 settings.
%
%   For analysis: Lilt.reference(x, fs) runs the same leveller on a whole signal,
%   Lilt.measure(y, fs, takeStarts) gives the level-error and rhythm numbers above.
%
%   See also liltDemo, liltEvaluate, LiltTest.

    properties
        Target = -26;
        Evenness = 100;
        Rhythm = 60;
        Ceiling = -1;
        Listen = 'Output';
    end

    properties (Constant)
        PluginInterface = audioPluginInterface( ...
            audioPluginParameter('Target','DisplayName','Target','Label','dBFS','Mapping',{'lin',-36,-12},'Style','rotaryknob','Layout',[1 1]), ...
            audioPluginParameter('Evenness','DisplayName','Evenness','Label','%','Mapping',{'lin',0,100},'Style','rotaryknob','Layout',[1 2]), ...
            audioPluginParameter('Rhythm','DisplayName','Rhythm','Label','%','Mapping',{'lin',0,100},'Style','rotaryknob','Layout',[1 3]), ...
            audioPluginParameter('Ceiling','DisplayName','Ceiling','Label','dBFS','Mapping',{'lin',-12,0},'Style','rotaryknob','Layout',[1 4]), ...
            audioPluginParameter('Listen','DisplayName','Listen','Mapping',{'enum','Output','What changed'},'Style','vrocker','Layout',[1 5]), ...
            audioPluginGridLayout('RowHeight',[140 24],'ColumnWidth',[110 110 110 110 110]), ...
            'PluginName','Lilt','VendorName','Lilt','VendorVersion','1.0.0', ...
            'InputChannels',2,'OutputChannels',2);
        MaxLookahead = 192000;      % 1 s at up to 192 kHz
        MaxGuard = 960;             % 5 ms at up to 192 kHz
        Gate = 1e-5;                % -50 dBFS: quieter 10 ms frames count as silence
        ValleyDepth = 0.3981;       % -8 dB below the slow envelope counts as a gap
        FastRate = 400;             % dB/s allowed inside a pause
        Range = 18;                 % dB max boost or cut
        RelGate = 0.01;             % frames 20 dB below the recent loudest voice count as silence
        NoiseMargin = 10;           % power ratio: frames must sit 10 dB above the tracked noise floor
        MinSNR = 100;               % power ratio: voice only once the recent peak is 20 dB over the noise floor
        CatchUp = 3;                % dB of level error per extra multiple of the in-syllable speed
        SteadyTol = 0.5;            % dB: a 10 ms level that stays this close counts as steady (tones, held notes)
        SteadySpan = 0.2;           % s of steady sound ahead before the gain jumps to it
    end

    properties (Access = private)
        D = 48000;  G = 240;
        eBuf; aBuf; xBuf; w = 1; sumE = 0; cnt = 0;
        e10 = 0; pS = 1e-4; ef = 0; g = 0; gs = 0; quiet = 0; started = false; heard = false; pkE = 0;
        bMin; bi = 1; cur = Inf; bc = 0; nIn = 0;
        zBuf; dBuf; gw = 1; pk = 1;
        aE; aS; aFa; aFr; aG; aGs; aPk; pkDecay;
        rBuf; lBuf; refL = -200; chg = 0; runN = 0; settled = false; lastReset = 0;
    end

    methods
        function plugin = Lilt()
            plugin.eBuf = zeros(Lilt.MaxLookahead,1);
            plugin.aBuf = false(Lilt.MaxLookahead,1);
            plugin.xBuf = zeros(Lilt.MaxLookahead,2);
            plugin.zBuf = zeros(Lilt.MaxGuard,2);
            plugin.dBuf = zeros(Lilt.MaxGuard,2);
            plugin.bMin = Inf(8,1);
            plugin.rBuf = Inf(Lilt.MaxLookahead,1);
            plugin.lBuf = zeros(Lilt.MaxLookahead,1);
            setTimeConstants(plugin, 44100);
        end

        function out = process(plugin, in)
            N = size(in,1);
            out = zeros(N,2,'like',in);
            [mpSec, slowDb] = Lilt.rhythmMap(plugin.Rhythm);
            minPause = round(mpSec*getSampleRate(plugin));
            slow = slowDb/getSampleRate(plugin);
            fast = Lilt.FastRate/getSampleRate(plugin);
            ev = plugin.Evenness/100;
            ceilLin = 10^(plugin.Ceiling/20);
            D = plugin.D; G = plugin.G;
            blk = round(0.25*getSampleRate(plugin)); skip = round(0.03*getSampleRate(plugin));
            S = round(Lilt.SteadySpan*getSampleRate(plugin)); settleN = round(0.02*getSampleRate(plugin)); slack = round(0.002*getSampleRate(plugin)); lead = round(0.005*getSampleRate(plugin)); maxTrans = round(0.15*getSampleRate(plugin));
            for n = 1:N
                x1 = double(in(n,1)); x2 = double(in(n,min(2,size(in,2))));
                xmn = 0.5*(x1 + x2); v = xmn*xmn;
                plugin.e10 = plugin.aE*plugin.e10 + (1-plugin.aE)*v;
                plugin.pkE = max(plugin.e10, plugin.pkE*plugin.pkDecay);
                % noise floor: lowest 10 ms energy over the last eight 0.25 s blocks
                plugin.nIn = plugin.nIn + 1;
                if plugin.nIn > skip, plugin.cur = min(plugin.cur, plugin.e10); end
                plugin.bc = plugin.bc + 1;
                if plugin.bc >= blk
                    plugin.bMin(plugin.bi) = plugin.cur; plugin.bi = mod(plugin.bi, 8) + 1;
                    plugin.cur = Inf; plugin.bc = 0;
                end
                nf = min(min(plugin.bMin), plugin.cur); if isinf(nf), nf = 0; end
                act = plugin.e10 > Lilt.Gate && plugin.e10 > Lilt.RelGate*plugin.pkE && plugin.e10 > Lilt.NoiseMargin*nf && plugin.pkE > Lilt.MinSNR*nf;
                % steady sound (a test tone, a held note): when did the current steady stretch start?
                lvl = 10*log10(max(plugin.e10, 1e-20));
                if abs(lvl - plugin.refL) > Lilt.SteadyTol
                    if plugin.settled, plugin.chg = plugin.nIn; plugin.settled = false; end
                    plugin.refL = lvl; plugin.runN = 0; plugin.lastReset = plugin.nIn;
                else
                    plugin.runN = plugin.runN + 1;
                    if plugin.runN >= settleN && ~plugin.settled
                        % a quick transition is a step: date the stretch from where it began;
                        % after a long unsteady stretch (speech), from where it went flat
                        if plugin.lastReset - plugin.chg > maxTrans, plugin.chg = plugin.lastReset; end
                        plugin.settled = true;
                    end
                end
                if plugin.settled, rNew = plugin.chg; else, rNew = Inf; end
                w = plugin.w;
                if plugin.aBuf(w), plugin.sumE = plugin.sumE - plugin.eBuf(w); plugin.cnt = plugin.cnt - 1; end
                xo1 = plugin.xBuf(w,1); xo2 = plugin.xBuf(w,2); voicedOut = plugin.aBuf(w);   % the delayed sample: output now
                rOut = plugin.rBuf(w); lOut = plugin.lBuf(w); outIdx = plugin.nIn - D;
                kA = w + S; if kA > D, kA = kA - D; end
                rAhead = plugin.rBuf(kA); lAhead = plugin.lBuf(kA);
                plugin.eBuf(w) = v; plugin.aBuf(w) = act; plugin.xBuf(w,1) = x1; plugin.xBuf(w,2) = x2;
                plugin.rBuf(w) = rNew; plugin.lBuf(w) = plugin.e10;
                if act, plugin.sumE = plugin.sumE + v; plugin.cnt = plugin.cnt + 1; end
                w = w + 1; if w > D, w = 1; end
                plugin.w = w;
                if plugin.cnt > 0.05*D
                    L = 10*log10(max(plugin.sumE,1e-20)/plugin.cnt);
                    gt = max(-Lilt.Range, min(Lilt.Range, ev*(plugin.Target - L)));
                    if ~plugin.started, plugin.g = gt; plugin.gs = gt; plugin.started = true; end
                else
                    gt = plugin.g;
                end
                xo = 0.5*(xo1 + xo2); a = abs(xo);
                if a > plugin.ef, plugin.ef = plugin.aFa*plugin.ef + (1-plugin.aFa)*a;
                else,             plugin.ef = plugin.aFr*plugin.ef + (1-plugin.aFr)*a; end
                plugin.pS = plugin.aS*plugin.pS + (1-plugin.aS)*xo*xo;
                if ~voicedOut || plugin.ef < Lilt.ValleyDepth*sqrt(plugin.pS)
                    plugin.quiet = plugin.quiet + 1;
                else
                    plugin.quiet = 0;
                end
                plugin.heard = plugin.heard || voicedOut;
                if plugin.quiet >= minPause || ~plugin.heard, step = fast;
                else, step = slow*max(1, abs(gt - plugin.g)/Lilt.CatchUp); end
                aGn = plugin.aG;
                if rAhead <= outIdx + lead && lAhead > Lilt.Gate
                    % a steady stretch starts within 5 ms and lasts: no rhythm to keep, so the
                    % gain jumps. Cuts start 5 ms early (look-ahead attack), boosts wait for the step.
                    gS = max(-Lilt.Range, min(Lilt.Range, ev*(plugin.Target - 10*log10(lAhead))));
                    if ~plugin.started, plugin.g = gS; plugin.gs = gS; plugin.started = true; end
                    if gS < plugin.g - 2*Lilt.SteadyTol || (gS > plugin.g + 2*Lilt.SteadyTol && rAhead <= outIdx + slack)
                        gt = gS; step = Inf;
                    else
                        step = 0;
                    end
                    plugin.heard = true; aGn = plugin.aGs;
                elseif rOut <= outIdx - S && lOut > Lilt.Gate
                    step = 0; aGn = plugin.aGs;       % inside a steady stretch, a change ahead: hold until it arrives
                end
                plugin.g = plugin.g + max(-step, min(step, gt - plugin.g));
                plugin.gs = aGn*plugin.gs + (1-aGn)*plugin.g;
                gl = 10^(plugin.gs/20);
                z1 = xo1*gl; z2 = xo2*gl;
                % peak guard: G-sample lookahead, gain ramps down before an over arrives
                gw = plugin.gw;
                zd1 = plugin.zBuf(gw,1); zd2 = plugin.zBuf(gw,2); d1 = plugin.dBuf(gw,1); d2 = plugin.dBuf(gw,2);
                plugin.zBuf(gw,1) = z1; plugin.zBuf(gw,2) = z2; plugin.dBuf(gw,1) = xo1; plugin.dBuf(gw,2) = xo2;
                gw = gw + 1; if gw > G, gw = 1; end
                plugin.gw = gw;
                need = 1; m0 = max(abs(zd1), abs(zd2));
                if m0 > ceilLin, need = ceilLin/m0; end
                for k = 1:G
                    m = max(abs(plugin.zBuf(k,1)), abs(plugin.zBuf(k,2)));
                    if m*need > ceilLin, need = ceilLin/m; end
                end
                if need < plugin.pk, plugin.pk = need;
                else, plugin.pk = plugin.aPk*plugin.pk + (1-plugin.aPk)*need; end
                y1 = zd1*plugin.pk; y2 = zd2*plugin.pk;
                if strcmp(plugin.Listen, 'What changed')
                    y1 = d1 - y1; y2 = d2 - y2;
                end
                out(n,1) = y1; out(n,2) = y2;
            end
        end

        function reset(plugin)
            fs = getSampleRate(plugin);
            setTimeConstants(plugin, fs);
            plugin.D = min(Lilt.MaxLookahead, round(fs));
            plugin.G = min(Lilt.MaxGuard, round(0.005*fs));
            plugin.eBuf(:) = 0; plugin.aBuf(:) = false; plugin.xBuf(:) = 0;
            plugin.zBuf(:) = 0; plugin.dBuf(:) = 0;
            plugin.w = 1; plugin.gw = 1; plugin.sumE = 0; plugin.cnt = 0;
            plugin.e10 = 0; plugin.pS = 1e-4; plugin.ef = 0; plugin.g = 0; plugin.gs = 0;
            plugin.quiet = 0; plugin.pk = 1; plugin.started = false; plugin.heard = false; plugin.pkE = 0;
            plugin.bMin(:) = Inf; plugin.bi = 1; plugin.cur = Inf; plugin.bc = 0; plugin.nIn = 0;
            plugin.rBuf(:) = Inf; plugin.lBuf(:) = 0; plugin.refL = -200; plugin.chg = 0; plugin.runN = 0; plugin.settled = false; plugin.lastReset = 0;
            setLatencyInSamples(plugin, plugin.D + plugin.G);
        end
    end

    methods (Static)
        function p = defaults()
            %DEFAULTS Lilt's default settings: the knobs at Target -26, Evenness 100, Rhythm 60.
            p = Lilt.fromKnobs(-26, 100, 60);
        end

        function [minPause, slowRate] = rhythmMap(rhythm)
            %RHYTHMMAP Rhythm knob (0-100) to the shortest gap the gain may move fast in (s)
            %   and the gain speed allowed while a syllable sounds (dB/s). 60 is the default
            %   that was measured: 0.12 s and 1.5 dB/s. 0 gives 0.05 s and 3 dB/s (evenest),
            %   100 gives 0.25 s and 0.3 dB/s (most rhythm, takes a little less even).
            if rhythm <= 60
                minPause = 0.05 + 0.07*rhythm/60;
                slowRate = 3 - 1.5*rhythm/60;
            else
                minPause = 0.12 + 0.13*(rhythm - 60)/40;
                slowRate = 1.5 - 1.2*(rhythm - 60)/40;
            end
        end

        function p = fromKnobs(target, evenness, rhythm)
            %FROMKNOBS Settings struct for Lilt.reference from the plugin's knob positions.
            %   Rhythm (0-100) sets how long a gap must last before the gain may move fast
            %   and how fast it may move inside a syllable (Lilt.rhythmMap). Evenness is the
            %   share of the level error corrected.
            p.Target = target;     % dBFS RMS of active speech
            p.Evenness = evenness/100;  % 0 = no levelling, 1 = full correction toward Target
            p.Lookahead = 1.0;     % s
            p.FastRate = 400;       % dB/s gain change allowed in gaps between syllables
            [p.MinPause, p.SlowRate] = Lilt.rhythmMap(rhythm);   % s, dB/s
            p.ValleyDepth = 8;     % dB below the slow envelope that counts as a gap
            p.Gate = -50;          % dBFS: quieter 10 ms frames count as silence
            p.RelGate = 20;        % dB: frames this far below the recent loudest voice count as silence
            p.PeakFall = 10;       % dB/s: how fast that loudest-voice reference falls
            p.NoiseMargin = 10;    % dB: frames must sit this far above the noise floor (lowest 10 ms energy in the last 2 s)
            p.CatchUp = 3;         % dB: inside a syllable, gain speed is SlowRate x (level error / CatchUp), at least SlowRate
            p.Range = 18;          % dB maximum boost or cut
            p.SteadyTol = 0.5;     % dB: steady sound (tones, held notes) is levelled in jumps at its changes
            p.SteadySpan = 0.2;    % s of steady sound ahead needed for a jump
            p.MinSNR = 20;         % dB: nothing counts as voice until the loudest recent sound is this far over the noise floor
        end

        function m = measure(y, fs, takeStarts)
            %MEASURE Level error and rhythm of a voice: m.J, m.T, m.E, m.R (all dB).
            %   m = Lilt.measure(y, fs, takeStarts) for audio y at fs Hz, with the first
            %   sample of each take (clip, sentence or mic position) in takeStarts.
            %   J  jump error: level of each take's first second against the median take
            %      level, RMS over takes. Lower = the level is right from the first word.
            %   T  spread (standard deviation) of the whole-take levels. Lower = the takes
            %      sound equally loud.
            %   E  spread of the 2 s level over active frames (within 40 dB of the loudest).
            %   R  power of the 2-8 Hz band of the normalised 10 ms envelope (the syllable
            %      rhythm). Higher = more of the voice's rise and fall is kept.
            y = y(:,1); hop = round(0.02*fs);
            st = 10*log10(movmean(y.^2, round(2*fs)) + 1e-12); st = st(1:hop:end);
            e = sqrt(movmean(y.^2, round(0.01*fs))); e = e(1:hop:end);
            act = st > max(st) - 40;
            m.E = std(st(act));
            [b, a] = butter(2, [2 8]/(fs/hop/2), 'bandpass');
            env = e(act)/mean(e(act));
            m.R = 10*log10(var(filtfilt(b, a, env)));
            m.J = NaN; m.T = NaN;
            if nargin > 2 && ~isempty(takeStarts)
                t = [takeStarts(:); numel(y) + 1];
                Ls = zeros(numel(takeStarts),1); Lu = Ls;
                for i = 1:numel(takeStarts)
                    a0 = t(i); z = t(i+1) - 1;
                    Ls(i) = 10*log10(mean(y(a0:min(z, a0+fs-1)).^2) + 1e-12);
                    Lu(i) = 10*log10(mean(y(a0:z).^2) + 1e-12);
                end
                m.J = sqrt(mean((Ls - median(Lu)).^2));
                m.T = std(Lu);
            end
        end

        function [y, gDb, tr] = reference(x, fs, p)
            %REFERENCE Whole-signal form of the plugin's leveller, for analysis and evaluation.
            %   [y, gDb] = Lilt.reference(x, fs) levels x (N-by-C) and returns it delayed by
            %   p.Lookahead seconds, with the gain in dB per sample. It computes exactly what
            %   process() does before the peak guard (liltTests checks this).
            %   tr.target (dB) and tr.pause (true where the gain may move fast) show why.
            if nargin < 3, p = Lilt.defaults(); end
            N = size(x,1); D = max(1,round(p.Lookahead*fs));
            xm = mean(x,2);
            aE = exp(-1/(0.010*fs));                          % 10 ms energy for the voiced gate
            aS = exp(-1/(0.3*fs));                            % slow envelope at the output position
            aFa = exp(-1/(0.003*fs)); aFr = exp(-1/(0.030*fs));
            aG = exp(-1/(0.005*fs));                          % de-click smoothing of the gain
            aGs = exp(-1/(0.001*fs));                         % ... on steady-sound steps
            fast = p.FastRate/fs; slow = p.SlowRate/fs; vd = 10^(-p.ValleyDepth/20); gate = 10^(p.Gate/10);
            eBuf = zeros(D,1); aBuf = false(D,1); xBuf = zeros(D,1); w = 1;
            sumE = 0; cnt = 0; e10 = 0; pk = 0; pkDecay = 10^(-p.PeakFall/10/fs); rel = 10^(-p.RelGate/10); nm = 10^(p.NoiseMargin/10); snr = 10^(p.MinSNR/10); B = round(0.25*fs); bMin = inf(8,1); bi = 1; cur = inf; bc = 0; skip = round(0.03*fs); pS = 1e-4; ef = 0; g = 0; gs = 0; quiet = 0; started = false; heard = false; minPause = round(p.MinPause*fs);
            S = round(p.SteadySpan*fs); settleN = round(0.02*fs); slack = round(0.002*fs); lead = round(0.005*fs); maxTrans = round(0.15*fs);
            rBuf = inf(D,1); lBuf = zeros(D,1); refL = -200; chg = 0; runN = 0; settled = false; lastReset = 0;
            gDb = zeros(N,1); keep = nargout > 2;
            if keep, tr.target = zeros(N,1); tr.pause = false(N,1); tr.steady = zeros(N,1); end
            for n = 1:N
                v = xm(n)^2; e10 = aE*e10 + (1-aE)*v; pk = max(e10, pk*pkDecay);
                if n > skip, cur = min(cur, e10); end
                bc = bc + 1; if bc == B, bMin(bi) = cur; bi = mod(bi, 8) + 1; cur = inf; bc = 0; end
                nf = min(min(bMin), cur); if isinf(nf), nf = 0; end
                act = e10 > gate && e10 > rel*pk && e10 > nm*nf && pk > snr*nf;
                lvl = 10*log10(max(e10, 1e-20));             % steady stretches (tones, held notes)
                if abs(lvl - refL) > p.SteadyTol
                    if settled, chg = n; settled = false; end
                    refL = lvl; runN = 0; lastReset = n;
                else
                    runN = runN + 1;
                    if runN >= settleN && ~settled               % quick transition = a step
                        if lastReset - chg > maxTrans, chg = lastReset; end
                        settled = true;
                    end
                end
                if settled, rNew = chg; else, rNew = inf; end
                % slide the lookahead window: drop the oldest sample, add the newest
                if aBuf(w), sumE = sumE - eBuf(w); cnt = cnt - 1; end
                xo = xBuf(w); voicedOut = aBuf(w);            % the sample leaving the window = output now
                rOut = rBuf(w); lOut = lBuf(w); outIdx = n - D;
                kA = w + S; if kA > D, kA = kA - D; end
                rAhead = rBuf(kA); lAhead = lBuf(kA);
                eBuf(w) = v; aBuf(w) = act; xBuf(w) = xm(n); rBuf(w) = rNew; lBuf(w) = e10;
                if act, sumE = sumE + v; cnt = cnt + 1; end
                w = w + 1; if w > D, w = 1; end
                if cnt > 0.05*D
                    L = 10*log10(max(sumE,1e-20)/cnt);
                    gt = max(-p.Range, min(p.Range, p.Evenness*(p.Target - L)));
                    if ~started, g = gt; gs = gt; started = true; end
                else
                    gt = g;                                   % nothing voiced ahead: hold
                end
                a = abs(xo); if a > ef, ef = aFa*ef + (1-aFa)*a; else, ef = aFr*ef + (1-aFr)*a; end
                pS = aS*pS + (1-aS)*xo^2;
                if ~voicedOut || ef < vd*sqrt(pS), quiet = quiet + 1; else, quiet = 0; end
                heard = heard || voicedOut;               % until the first word plays, the gain is free
                if quiet >= minPause || ~heard, step = fast; else, step = slow*max(1, abs(gt - g)/p.CatchUp); end
                aGn = aG;
                if rAhead <= outIdx + lead && lAhead > gate   % steady stretch ahead: jump to it
                    gS = max(-p.Range, min(p.Range, p.Evenness*(p.Target - 10*log10(lAhead))));
                    if ~started, g = gS; gs = gS; started = true; end
                    if gS < g - 2*p.SteadyTol || (gS > g + 2*p.SteadyTol && rAhead <= outIdx + slack)
                        gt = gS; step = inf;
                    else
                        step = 0;
                    end
                    heard = true; aGn = aGs; if keep, tr.steady(n) = 1; end
                elseif rOut <= outIdx - S && lOut > gate      % steady sound now, change ahead: hold
                    step = 0; aGn = aGs; if keep, tr.steady(n) = 2; end
                end
                g = g + max(-step, min(step, gt - g));
                if keep, tr.target(n) = gt; tr.pause(n) = quiet >= minPause || ~heard; end
                gs = aGn*gs + (1-aGn)*g;
                gDb(n) = gs;
            end
            xd = [zeros(D,size(x,2)); x(1:N-D,:)];
            y = xd .* 10.^(gDb/20);
        end
    end

    methods (Access = private)
        function setTimeConstants(plugin, fs)
            plugin.aE  = exp(-1/(0.010*fs));
            plugin.aS  = exp(-1/(0.300*fs));
            plugin.aFa = exp(-1/(0.003*fs));
            plugin.aFr = exp(-1/(0.030*fs));
            plugin.aG  = exp(-1/(0.005*fs));
            plugin.aGs = exp(-1/(0.001*fs));    % gain smoothing on steady-sound steps
            plugin.aPk = exp(-1/(0.050*fs));
            plugin.pkDecay = 10^(-1/fs);        % loudest-voice reference falls 10 dB/s
        end
    end
end
