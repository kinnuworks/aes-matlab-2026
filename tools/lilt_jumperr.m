function J = lilt_jumperr(y, fs, bounds)
%LILT_JUMPERR Level error right after each level jump (dB RMS over utterances).
%   For each utterance start, the RMS level of its first 1 s is compared with the median
%   whole-utterance level of the programme. A leveller that lags lets the start of a louder
%   take through too loud and leaves a quieter one buried; one that keeps up scores near 0.
y = y(:,1); n = numel(y); e = [bounds(:); n+1];
Ls = zeros(numel(bounds),1); Lu = Ls;
for i = 1:numel(bounds)
    a = e(i); z = e(i+1)-1;
    seg = y(a:min(z, a+fs-1)); Ls(i) = 10*log10(mean(seg.^2)+1e-12);
    Lu(i) = 10*log10(mean(y(a:z).^2)+1e-12);
end
J = sqrt(mean((Ls - median(Lu)).^2));
end
