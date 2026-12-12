function [progs, ids, bounds] = lilt_corpus(root, slice, fs, nMax)
%LILT_CORPUS Level-jump speech programmes from LibriSpeech test-clean (evidence/EVAL_PLAN.md).
%   slice: 'build' (first 20 speakers by ID) or 'test' (last 20). One 60 s programme per
%   speaker: utterances in file order, resampled to fs, each scaled by a seeded gain in +-12 dB.
if nargin < 4, nMax = inf; end
d = dir(fullfile(root,'test-clean')); d = d([d.isdir] & ~startsWith({d.name},'.'));
spk = sort(cellfun(@str2double,{d.name}));
if strcmp(slice,'build'), spk = spk(1:20); else, spk = spk(21:40); end
spk = spk(1:min(end,nMax));
progs = cell(numel(spk),1); ids = spk; bounds = cell(numel(spk),1);
for k = 1:numel(spk)
    rng(2026 + spk(k));
    f = dir(fullfile(root,'test-clean',num2str(spk(k)),'*','*.flac'));
    [~,o] = sort(fullfile({f.folder},{f.name})); f = f(o);
    x = zeros(0,1); b = zeros(0,1);
    for i = 1:numel(f)
        [s,fr] = audioread(fullfile(f(i).folder,f(i).name));
        if fr ~= fs, s = resample(s,fs,fr); end
        s = s/rms(s)*0.05*10^((rand*24-12)/20);
        b(end+1,1) = numel(x)+1; x = [x; s]; %#ok<AGROW>
        if numel(x) >= 60*fs, break, end
    end
    progs{k} = x(1:min(end,60*fs)); bounds{k} = b(b < 60*fs - fs);
end
end
