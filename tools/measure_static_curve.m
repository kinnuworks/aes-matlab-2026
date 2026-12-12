function [inDb, outDb] = measure_static_curve(procFn, fs, inDb, frameLen)
%MEASURE_STATIC_CURVE Steady-state input/output level curve of a dynamics processor.
%   procFn(x) processes one frame (frameLen x 2) and keeps its own state.
%   Each level is a 1 kHz sine held for 2 s; the RMS of the last 0.5 s is read.
if nargin < 4, frameLen = 256; end
outDb = zeros(size(inDb));
n = round(2*fs/frameLen)*frameLen;
t = (0:n-1).'/fs;
for k = 1:numel(inDb)
    a = sqrt(2)*10^(inDb(k)/20);           % sine whose RMS is inDb dBFS
    x = a*sin(2*pi*1000*t)*[1 1];
    y = zeros(size(x));
    for i = 1:frameLen:n
        y(i:i+frameLen-1,:) = procFn(x(i:i+frameLen-1,:));
    end
    tail = y(end-round(0.5*fs)+1:end,1);
    outDb(k) = 20*log10(rms(tail));
end
end
