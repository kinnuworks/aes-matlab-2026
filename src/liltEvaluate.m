function T = liltEvaluate(slice, root)
%LILTEVALUATE Does Lilt keep more speech rhythm than a compressor at the same evenness?
%   T = liltEvaluate('test') runs the test in evidence/EVAL_PLAN.md: Lilt at its default
%   settings against 216 settings of MATLAB's compressor, on 20 level-jumped programmes
%   made from LibriSpeech test-clean (speakers 21-40 by ID; 'build' gives speakers 1-20).
%   T = liltEvaluate(slice, root) reads LibriSpeech from root (the folder that holds
%   test-clean). If it is missing, the 346 MB archive is downloaded from openslr.org.
%
%   For each programme it measures, on the input, on every compressor setting and on Lilt:
%     J  jump error: level of the first second after each take change, against the
%        programme's median take level (dB, RMS over takes). Lower = levels faster.
%     E  spread of the 2 s level (dB). Lower = more even overall.
%     R  2-8 Hz syllable modulation of the envelope (dB). Higher = more rhythm kept.
%   Margin on J: R(Lilt) minus the best R of any compressor setting whose J is no worse
%   than Lilt's. Positive means no compressor setting levels as well and keeps as much rhythm.
%   The same margin on E is reported too, win or lose.
%
%   Results go to evidence/results-<slice>.csv and print as a summary.
%
%   See also Lilt, liltDemo.
if nargin < 1, slice = 'test'; end
if nargin < 2, root = fullfile(pwd, 'LibriSpeech'); end
if ~isfolder(fullfile(root, 'test-clean'))
    fprintf('Downloading LibriSpeech test-clean (346 MB, CC BY 4.0) ...\n');
    tgz = websave([tempname '.tar.gz'], 'https://www.openslr.org/resources/12/test-clean.tar.gz');
    untar(tgz, fileparts(root)); delete(tgz);
end
fs = 48000;
[progs, ids, bounds] = corpus(root, slice, fs);
sets = {};
for r = [1.5 2 3 4 8 20], for att = [0.001 0.01 0.05], for rel = [0.05 0.1 0.2 0.5 1 2], for thr = [-40 -30]
    sets{end+1} = [r att rel thr]; %#ok<AGROW>
end, end, end, end
p = Lilt.defaults(); D = round(p.Lookahead*fs);
n = numel(progs); z = nan(n,1);
T = table(ids(:), z, z, z, z, z, z, z, z, z, z, z, z, z, 'VariableNames', ...
    {'speaker','J_in','E_in','R_in','J_lilt','E_lilt','R_lilt','J_compMin','E_compMin', ...
     'R_bestCompAtJ','marginJ','R_bestCompAtE','marginE','nCompAtJ'});
for k = 1:n
    x = progs{k};
    [T.E_in(k), T.R_in(k)] = metrics(x, fs); T.J_in(k) = jumpErr(x, fs, bounds{k});
    P = zeros(numel(sets), 3);
    for i = 1:numel(sets)
        s = sets{i};
        c = compressor('Ratio', s(1), 'AttackTime', s(2), 'ReleaseTime', s(3), ...
            'Threshold', s(4), 'KneeWidth', 0, 'SampleRate', fs);
        yc = c(x); yc = yc*rms(x)/rms(yc);
        [P(i,2), P(i,3)] = metrics(yc, fs); P(i,1) = jumpErr(yc, fs, bounds{k});
    end
    y = Lilt.reference([x; zeros(D,1)], fs, p); y = y(D+1:end);   % flush the lookahead, undo its delay
    [T.E_lilt(k), T.R_lilt(k)] = metrics(y, fs); T.J_lilt(k) = jumpErr(y, fs, bounds{k});
    T.J_compMin(k) = min(P(:,1)); T.E_compMin(k) = min(P(:,2));
    okJ = P(:,1) <= T.J_lilt(k); T.nCompAtJ(k) = nnz(okJ);
    if any(okJ), T.R_bestCompAtJ(k) = max(P(okJ,3)); T.marginJ(k) = T.R_lilt(k) - T.R_bestCompAtJ(k); end
    okE = P(:,2) <= T.E_lilt(k);
    if any(okE), T.R_bestCompAtE(k) = max(P(okE,3)); T.marginE(k) = T.R_lilt(k) - T.R_bestCompAtE(k); end
    fprintf('speaker %5d  J %5.2f -> %5.2f (best compressor %5.2f)  margin on J %+5.2f dB  on E %+5.2f dB\n', ...
        ids(k), T.J_in(k), T.J_lilt(k), T.J_compMin(k), T.marginJ(k), T.marginE(k));
end
out = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'evidence', ['results-' slice '.csv']);
if isfolder(fileparts(out)), writetable(T, out); fprintf('Wrote %s\n', out); end
levelsHard = mean(T.J_lilt) <= mean(T.J_in) - 0.5*(mean(T.J_in) - mean(T.J_compMin));
fprintf('\n%s slice, %d programmes at %d Hz\n', slice, n, fs);
fprintf('Jump error J: input %.2f dB, Lilt %.2f dB, best compressor setting %.2f dB (levels hard: %d)\n', ...
    mean(T.J_in), mean(T.J_lilt), mean(T.J_compMin), levelsHard);
fprintf('Rhythm margin at equal J: mean %+.2f dB, positive on %d of %d (no comparable setting: %d)\n', ...
    mean(T.marginJ, 'omitnan'), nnz(T.marginJ > 0), nnz(~isnan(T.marginJ)), nnz(isnan(T.marginJ)));
fprintf('Rhythm margin at equal E: mean %+.2f dB, positive on %d of %d\n', ...
    mean(T.marginE, 'omitnan'), nnz(T.marginE > 0), nnz(~isnan(T.marginE)));
end

function [progs, ids, bounds] = corpus(root, slice, fs)
% One 60 s programme per speaker: utterances in file order, each scaled by a seeded
% gain in +-12 dB (takes at different distances). bounds holds each take's first sample.
d = dir(fullfile(root, 'test-clean')); d = d([d.isdir] & ~startsWith({d.name}, '.'));
spk = sort(cellfun(@str2double, {d.name}));
if strcmp(slice, 'build'), spk = spk(1:20); else, spk = spk(21:40); end
progs = cell(numel(spk),1); ids = spk; bounds = cell(numel(spk),1);
for k = 1:numel(spk)
    rng(2026 + spk(k));
    f = dir(fullfile(root, 'test-clean', num2str(spk(k)), '*', '*.flac'));
    [~, o] = sort(fullfile({f.folder}, {f.name})); f = f(o);
    x = zeros(0,1); b = zeros(0,1);
    for i = 1:numel(f)
        [s, fr] = audioread(fullfile(f(i).folder, f(i).name));
        if fr ~= fs, s = resample(s, fs, fr); end
        s = s/rms(s)*0.05*10^((rand*24 - 12)/20);
        b(end+1,1) = numel(x) + 1; x = [x; s]; %#ok<AGROW>
        if numel(x) >= 60*fs, break, end
    end
    progs{k} = x(1:min(end, 60*fs)); bounds{k} = b(b < 60*fs - fs);
end
end

function [E, R] = metrics(x, fs)
% E: spread of the 2 s short-term level over active frames (within 40 dB of the loudest).
% R: power of the 2-8 Hz band of the normalised 10 ms envelope over active frames.
x = x(:,1); hop = round(0.02*fs);
st = 10*log10(movmean(x.^2, round(2*fs)) + 1e-12); st = st(1:hop:end);
e = sqrt(movmean(x.^2, round(0.01*fs))); e = e(1:hop:end);
act = st > max(st) - 40;
E = std(st(act));
[b, a] = butter(2, [2 8]/(fs/hop/2), 'bandpass');
env = e(act)/mean(e(act));
R = 10*log10(var(filtfilt(b, a, env)));
end

function J = jumpErr(y, fs, bounds)
% Level of each take's first second against the programme's median take level.
y = y(:,1); e = [bounds(:); numel(y) + 1];
Ls = zeros(numel(bounds),1); Lu = Ls;
for i = 1:numel(bounds)
    a = e(i); z = e(i+1) - 1;
    Ls(i) = 10*log10(mean(y(a:min(z, a+fs-1)).^2) + 1e-12);
    Lu(i) = 10*log10(mean(y(a:z).^2) + 1e-12);
end
J = sqrt(mean((Ls - median(Lu)).^2));
end
