function [y, gDb] = liltCore(x, fs, p)
%LILTCORE Reference Lilt leveller (whole-signal form of the plugin's process loop).
%   Levels a voice toward a target loudness while keeping its 2-8 Hz syllable rhythm.
%   The output is delayed by p.Lookahead seconds. The level that sets the gain is the
%   mean power of the voiced samples in that lookahead window (what is about to play),
%   and the gain moves quickly only in gaps between syllables and words (valleys of the
%   voice's envelope), slowly while a syllable sounds.
if nargin < 3, p = liltDefaults(); end
N = size(x,1); D = max(1,round(p.Lookahead*fs));
xm = mean(x,2);
aE = exp(-1/(0.010*fs));                          % 10 ms energy for the voiced gate
aS = exp(-1/(0.3*fs));                            % slow envelope at the output position
aFa = exp(-1/(0.003*fs)); aFr = exp(-1/(0.030*fs));
aG = exp(-1/(0.005*fs));                          % de-click smoothing of the gain
fast = p.FastRate/fs; slow = p.SlowRate/fs; vd = 10^(-p.ValleyDepth/20); gate = 10^(p.Gate/10);
eBuf = zeros(D,1); aBuf = false(D,1); xBuf = zeros(D,1); w = 1;
sumE = 0; cnt = 0; e10 = 0; pS = 1e-4; ef = 0; g = 0; gs = 0; quiet = 0; minPause = round(p.MinPause*fs);
gDb = zeros(N,1);
for n = 1:N
    v = xm(n)^2; e10 = aE*e10 + (1-aE)*v; act = e10 > gate;
    % slide the lookahead window: drop the oldest sample, add the newest
    if aBuf(w), sumE = sumE - eBuf(w); cnt = cnt - 1; end
    xo = xBuf(w);                                 % the sample leaving the window = output now
    eBuf(w) = v; aBuf(w) = act; xBuf(w) = xm(n);
    if act, sumE = sumE + v; cnt = cnt + 1; end
    w = w + 1; if w > D, w = 1; end
    if cnt > 0.05*D
        L = 10*log10(max(sumE,1e-20)/cnt);
        gt = max(-p.Range, min(p.Range, p.Evenness*(p.Target - L)));
    else
        gt = g;                                   % nothing voiced ahead: hold
    end
    a = abs(xo); if a > ef, ef = aFa*ef + (1-aFa)*a; else, ef = aFr*ef + (1-aFr)*a; end
    pS = aS*pS + (1-aS)*xo^2;
    if ef < vd*sqrt(pS) || ef^2 < gate, quiet = quiet + 1; else, quiet = 0; end
    if quiet >= minPause, step = fast; else, step = slow; end
    g = g + max(-step, min(step, gt - g));
    gs = aG*gs + (1-aG)*g;
    gDb(n) = gs;
end
xd = [zeros(D,size(x,2)); x(1:N-D,:)];
y = xd .* 10.^(gDb/20);
end
