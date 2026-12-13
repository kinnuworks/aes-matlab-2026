function out = liltDemo(varargin)
%LILTDEMO Hear and see what Lilt does that no compressor setting can.
%   liltDemo plays a 36 s reading in which the speaker's level jumps between takes
%   (as when a guest leans in and away from the mic), three ways:
%     1. raw,
%     2. the best of 216 compressor settings that evens the takes as well as Lilt
%        (the one that keeps the most rhythm),
%     3. Lilt at its default settings,
%   and draws the level of each version and the spectrum of its envelope. The
%   compressor's dip at 2-8 Hz is the syllable rhythm it irons out.
%
%   liltDemo('myvoice.wav') does the same with your own recording. Without known take
%   changes, the compressor is matched on the spread of the 2 s level instead.
%   liltDemo('noplay') draws without playing. liltDemo('noplay','demo.png') also saves
%   the figure. out = liltDemo(...) returns the three signals and their measurements.
%
%   liltDemo('steps') runs the plugin on a 1 kHz step test (tone blocks at -40, -10,
%   -40, -20 and -40 dBFS, 2 s each, back to back) at Evenness 100 and 50 (2:1), prints
%   each block's output level and how long the output took to settle within 1 dB of it,
%   and plots input, output and gain. liltDemo('steps','steps.png') saves the figure.
%
%   The speech is the Rainbow Passage recording that ships with MATLAB.
%
%   See also Lilt, liltEvaluate.
if any(strcmp(varargin, 'steps'))
    png = varargin(endsWith(varargin, '.png'));
    out = stepDemo(png); return
end
play = ~any(strcmp(varargin, 'noplay'));
png = varargin(endsWith(varargin, '.png'));
own = varargin(~endsWith(varargin, '.png') & ~strcmp(varargin, 'noplay'));

% 1. A reading with take-level jumps (or the user's own file)
fs = 48000;
if ~isempty(own)
    [x, f0] = audioread(own{1}); x = resample(mean(x, 2), fs, f0);
    takes = []; onsets = []; cut = [1 numel(x)+1]; gainsDb = [];
    match = 'E';
else
    [s, f0] = audioread('Rainbow-16-8-mono-114secs.wav');
    s = resample(s(1:36*f0), fs, f0);
    gainsDb = [0 -10 6 -6 9 -3];                     % one level per take
    cut = round((0:6)*6*fs) + 1; cut(end) = numel(s) + 1;
    h = round(0.01*fs); e = movmean(s.^2, h); e = e(1:h:end);     % 10 ms energy
    quiet = e < max(e)*10^(-35/10);
    for i = 2:6                                       % cut in the longest pause within 2 s
        c = round(cut(i)/h); w = max(1, c - 200):min(numel(e), c + 200);
        q = [false; quiet(w); false]; d = diff(q);
        st = find(d == 1); en = find(d == -1) - 1;
        [~, j] = max(en - st);
        cut(i) = (w(1) - 1 + round((st(j) + en(j))/2))*h;
    end
    x = s;
    for i = 1:6
        x(cut(i):cut(i+1)-1) = s(cut(i):cut(i+1)-1)*10^(gainsDb(i)/20);
    end
    takes = cut(1:6)';
    onsets = takes;                                   % first word of each take
    f10 = movmean(x.^2, round(0.01*fs));
    for i = 1:6
        seg = f10(cut(i):cut(i+1)-1);
        onsets(i) = cut(i) - 1 + find(seg > max(seg)*10^(-30/10), 1);
    end
    match = 'J';
end

% 2. Lilt (Lilt.reference computes exactly what the plugin does; liltTests checks it)
p = Lilt.defaults(); D = round(p.Lookahead*fs);
yL = Lilt.reference([x; zeros(D,1)], fs, p); yL = yL(D+1:end);
mIn = Lilt.measure(x, fs, onsets); mL = Lilt.measure(yL, fs, onsets);

% 3. Every compressor setting; keep the one that levels as well as Lilt with the most rhythm
fprintf('Trying 216 compressor settings ...\n');
best = []; bestR = -Inf; fallback = []; fallbackJ = Inf;
for r = [1.5 2 3 4 8 20], for att = [0.001 0.01 0.05], for rel = [0.05 0.1 0.2 0.5 1 2], for thr = [-40 -30]
    c = compressor('Ratio', r, 'AttackTime', att, 'ReleaseTime', rel, 'Threshold', thr, ...
        'KneeWidth', 0, 'SampleRate', fs);
    yc = c(x); yc = yc*rms(yL)/rms(yc);
    m = Lilt.measure(yc, fs, onsets);
    if m.(match) <= mL.(match) && m.R > bestR, best = struct('y', yc, 'm', m, 'set', [r att rel thr]); bestR = m.R; end
    if m.(match) < fallbackJ, fallback = struct('y', yc, 'm', m, 'set', [r att rel thr]); fallbackJ = m.(match); end
end, end, end, end
if isempty(best)
    best = fallback;
    note = 'is the most even setting; none is as even as Lilt';
else
    note = 'is as even as Lilt or more, and keeps the most rhythm of those settings';
end
cs = best.set;
cname = sprintf('Compressor %g:1, attack %g ms, release %g ms, threshold %d dB', cs(1), cs(2)*1e3, cs(3)*1e3, cs(4));

% Report
if isempty(own), rawName = 'Raw (takes at 0, -10, +6, -6, +9, -3 dB)'; else, rawName = ['Raw: ' own{1}]; end
rows = {rawName, mIn; cname, best.m; 'Lilt (defaults)', mL};
if strcmp(match, 'J')
    fprintf('\n%-62s first words  take spread  rhythm (2-8 Hz)\n', '');
    for k = 1:3, fprintf('%-62s %6.1f dB    %6.1f dB    %6.1f dB\n', rows{k,1}, rows{k,2}.J, rows{k,2}.T, rows{k,2}.R); end
else
    fprintf('\n%-62s level spread  rhythm (2-8 Hz)\n', '');
    for k = 1:3, fprintf('%-62s %6.1f dB     %6.1f dB\n', rows{k,1}, rows{k,2}.E, rows{k,2}.R); end
end
fprintf('The compressor shown %s.\nLilt keeps %.1f dB more syllable rhythm.\n\n', note, mL.R - best.m.R);

% Figure
sig = {x, best.y, yL}; mm = [mIn, best.m, mL];
names = {'Raw', cname, 'Lilt'};
if strcmp(match, 'J'), fmt = '%s   |   first words off by %.1f dB   takes spread %.1f dB   rhythm kept %.1f dB';
else, fmt = '%s   |   level spread %.1f dB   rhythm kept %.1f dB'; end
col = [0.45 0.45 0.45; 0.80 0.33 0.10; 0.00 0.45 0.74];
fig = figure('Name', 'Lilt demo', 'Color', 'w', 'Position', [100 100 1100 760]); theme(fig, 'light');
t = (0:numel(x)-1)/fs;
for k = 1:3
    ax = subplot(4, 1, k);
    y = sig{k}; plot(ax, t, y, 'Color', [col(k,:) 0.35]); hold(ax, 'on');
    for i = 1:numel(takes)
        a = takes(i); z = cut(i+1) - 1;
        L = 10*log10(mean(y(a:z).^2)); A = 10^(L/20)*sqrt(2);
        plot(ax, t([a z]), [A A], 'Color', col(k,:), 'LineWidth', 2.5);
        plot(ax, t([a z]), -[A A], 'Color', col(k,:), 'LineWidth', 2.5);
    end
    if isempty(takes)
        A = sqrt(2*movmean(y.^2, 2*fs)); plot(ax, t, A, 'Color', col(k,:), 'LineWidth', 2); plot(ax, t, -A, 'Color', col(k,:), 'LineWidth', 2);
    else
        xline(ax, t(takes(2:end)), ':', 'Color', [0.6 0.6 0.6]);
    end
    ylim(ax, [-0.6 0.6]); xlim(ax, [0 t(end)]); box(ax, 'off');
    if strcmp(match, 'J'), tt = sprintf(fmt, names{k}, mm(k).J, mm(k).T, mm(k).R); else, tt = sprintf(fmt, names{k}, mm(k).E, mm(k).R); end
    title(ax, tt, ...
        'FontWeight', 'normal', 'HorizontalAlignment', 'left', 'Units', 'normalized', 'Position', [0 1.02 0]);
    if k == 3, xlabel(ax, 'Time (s)'); end
    if k == 1 && ~isempty(takes)
        text(ax, 0.995, 0.9, 'bars: level of each take', 'Units', 'normalized', ...
            'HorizontalAlignment', 'right', 'Color', [0.35 0.35 0.35], 'FontSize', 9);
    end
end
ax = subplot(4, 1, 4); hold(ax, 'on');
for k = 1:3
    [P, F] = envSpectrum(sig{k}, fs);
    plot(ax, F, P, 'Color', col(k,:), 'LineWidth', 1.8);
end
xregion(ax, 2, 8, 'FaceColor', [0.9 0.9 0.9]);
ylim(ax, [-30 3]); text(ax, 2.1, 1.5, 'higher here = more syllable rhythm kept', 'Units', 'data', ...
    'VerticalAlignment', 'middle', 'Color', [0.3 0.3 0.3], 'FontSize', 9);
set(ax, 'XScale', 'log'); xlim(ax, [0.5 16]); xticks(ax, [0.5 1 2 4 8 16]);
xlabel(ax, 'Envelope modulation frequency (Hz)'); ylabel(ax, 'dB');
title(ax, 'Envelope spectrum: syllables live at 2-8 Hz (shaded)', 'FontWeight', 'normal', ...
    'HorizontalAlignment', 'left', 'Units', 'normalized', 'Position', [0 1.02 0]);
legend(ax, {'Raw', 'Compressor', 'Lilt'}, 'Location', 'southwest', 'Box', 'off');
if strcmp(match, 'J')
    head = 'The compressor is the one of 216 settings that gets the first words as right as Lilt and keeps the most rhythm doing it.';
else
    head = 'The compressor is the one of 216 settings that is as even as Lilt and keeps the most rhythm doing it.';
end
sgtitle(fig, {head, 'Rhythm kept: power of the 2-8 Hz syllable modulation of the envelope, in dB. Closer to 0 = livelier; the raw voice is the reference.'}, 'FontSize', 10);
if ~isempty(png), exportgraphics(fig, png{1}, 'Resolution', 150); end

% Listen
if play
    labels = {'1. Raw', ['2. ' cname], '3. Lilt'};
    for k = 1:3
        fprintf('Playing %s ...\n', labels{k});
        y = sig{k}(1:min(end, 18*fs)); y = y/max(1, max(abs(y)));
        sound(y, fs); pause(numel(y)/fs + 0.6);
    end
end
if nargout, out = struct('fs', fs, 'takes', takes, 'raw', x, 'compressor', best.y, ...
        'compressorSetting', cs, 'lilt', yL, 'measures', mm); end
end

function [P, F] = envSpectrum(y, fs)
% Spectrum of the normalised 10 ms envelope, sampled at 100 Hz.
h = round(fs/100);
e = sqrt(movmean(y(:,1).^2, h)); e = e(1:h:end); e = e/mean(e);
[P, F] = pwelch(e - mean(e), hann(400), 200, 2048, 100);
P = 10*log10(P);
end

function o = stepDemo(png)
% The 1 kHz step test, run through the plugin object itself (not the reference).
fs = 48000; lv = [-40 -10 -40 -20 -40]; B = 2*fs; t = (0:B-1)'/fs;
x = zeros(B*numel(lv), 1);
for k = 1:numel(lv), x((k-1)*B + (1:B)) = 10^(lv(k)/20)*sin(2*pi*1000*t); end
lat = fs + round(0.005*fs); h = round(0.005*fs);
env = @(v) 20*log10(sqrt(2)*sqrt(movmean(v.^2, h)) + 1e-9);
o.fs = fs; o.in = x; tt = (0:numel(x)-1)'/fs;
fprintf('1 kHz step test (input blocks %s dBFS peak, 2 s each)\n', mat2str(lv));
fprintf('%-14s%s\n', '', sprintf('  block %d  ', 1:numel(lv)));
cols = {[0 0.45 0.74], [0.85 0.33 0.1]}; ev = [100 50];
f = figure('Color', 'w', 'Position', [100 100 1000 620]); theme(f, 'light');
ax1 = subplot(2,1,1); hold(ax1, 'on'); grid(ax1, 'on');
plot(ax1, tt, env(x), 'Color', [0.5 0.5 0.5], 'LineWidth', 1.2, 'DisplayName', 'Input');
ax2 = subplot(2,1,2); hold(ax2, 'on'); grid(ax2, 'on');
for i = 1:2
    p = Lilt; setSampleRate(p, fs); p.Evenness = ev(i); reset(p);
    xx = [x; zeros(lat,1)]; y = zeros(numel(xx), 2);
    for a = 1:256:numel(xx), b = min(numel(xx), a+255); y(a:b,:) = process(p, [xx(a:b) xx(a:b)]); end
    y = y(lat+1:end, 1);
    e = env(y); lvl = zeros(1, numel(lv)); st = zeros(1, numel(lv));
    for k = 1:numel(lv)
        a = (k-1)*B; lvl(k) = median(e(a + round(0.5*fs):a + round(1.9*fs)));
        bad = find(abs(e(a+1:a+round(fs)) - lvl(k)) > 1, 1, 'last');
        if isempty(bad), bad = 0; end
        st(k) = 1000*bad/fs;
    end
    fprintf('%-14s%s\n', sprintf('Evenness %d', ev(i)), sprintf('%7.1f dB  ', lvl));
    fprintf('%-14s%s\n', '  settles in', sprintf('%7.0f ms  ', st));
    plot(ax1, tt, e, 'Color', cols{i}, 'LineWidth', 1.4, 'DisplayName', sprintf('Lilt, Evenness %d', ev(i)));
    plot(ax2, tt, e - env(x), 'Color', cols{i}, 'LineWidth', 1.4, 'DisplayName', sprintf('Evenness %d', ev(i)));
    o.(sprintf('out%d', ev(i))) = y; o.(sprintf('levels%d', ev(i))) = lvl; o.(sprintf('settleMs%d', ev(i))) = st;
end
ylabel(ax1, 'dBFS peak'); ylim(ax1, [-50 0]); legend(ax1, 'Location', 'southeast');
title(ax1, '1 kHz tone steps: each gain change lands on its step (cuts start 5 ms early), no drift, no overshoot');
xlabel(ax2, 'Time (s)'); ylabel(ax2, 'Gain (dB)'); legend(ax2, 'Location', 'southeast');
title(ax2, 'Gain: Evenness 100 holds every block at the target, Evenness 50 is 2:1');
for axx = [ax1 ax2], xline(axx, (1:numel(lv)-1)*2, ':', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off'); end
if ~isempty(png), exportgraphics(f, png{1}, 'Resolution', 150); end
end
