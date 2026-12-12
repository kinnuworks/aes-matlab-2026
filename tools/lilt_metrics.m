function [E, R] = lilt_metrics(x, fs)
%LILT_METRICS Evenness E (dB, lower = more even) and rhythm R (dB, 2-8 Hz envelope modulation).
%   Definitions fixed in evidence/EVAL_PLAN.md.
x = x(:,1);
hop = round(0.02*fs);
st = 10*log10(movmean(x.^2, round(2*fs)) + 1e-12); st = st(1:hop:end);
e  = sqrt(movmean(x.^2, round(0.01*fs)));          e  = e(1:hop:end);
act = st > max(st) - 40;
E = std(st(act));
fe = fs/hop; [b,a] = butter(2,[2 8]/(fe/2),'bandpass');
env = e(act)/mean(e(act));
R = 10*log10(var(filtfilt(b,a,env)));
end
