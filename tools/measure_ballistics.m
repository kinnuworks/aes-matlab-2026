function [attackMs, releaseMs, gDb] = measure_ballistics(procFn, fs, lowDb, highDb, frameLen)
%MEASURE_BALLISTICS Attack and release times from a level step (lowDb -> highDb -> lowDb).
%   Times are 10-90% of the gain change, read from the output/input envelope ratio.
if nargin < 5, frameLen = 256; end
seg = round(1.5*fs/frameLen)*frameLen;
n = 3*seg;
t = (0:n-1).'/fs;
env = [repmat(10^(lowDb/20),seg,1); repmat(10^(highDb/20),seg,1); repmat(10^(lowDb/20),seg,1)];
x = sqrt(2)*env.*sin(2*pi*1000*t)*[1 1];
y = zeros(size(x));
for i = 1:frameLen:n
    y(i:i+frameLen-1,:) = procFn(x(i:i+frameLen-1,:));
end
w = round(0.002*fs);                          % 2 ms RMS window
g = sqrt(movmean(y(:,1).^2,w)) ./ sqrt(movmean(x(:,1).^2,w));
gDb = 20*log10(max(g,1e-9));
attackMs  = tenNinety(gDb(seg+1:2*seg))*1000/fs;
releaseMs = tenNinety(gDb(2*seg+1:end))*1000/fs;
end

function d = tenNinety(seg)
s = seg(1); e = mean(seg(end-200:end));
p10 = s + 0.1*(e-s); p90 = s + 0.9*(e-s);
if e < s
    i10 = find(seg <= p10,1); i90 = find(seg <= p90,1);
else
    i10 = find(seg >= p10,1); i90 = find(seg >= p90,1);
end
d = i90 - i10;
end
