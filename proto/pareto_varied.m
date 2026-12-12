% Level-varied speech: MATLAB's speech samples resampled to 16 kHz, cut into 3 s phrases,
% each given a random gain in +-12 dB (seed 1). The leveller should undo the jumps while keeping rhythm.
rng(1); fs = 16000; src = {'Counting-16-44p1-mono-15secs.wav','FemaleVolumeUp-16-mono-11secs.ogg','MaleVolumeUp-16-mono-6secs.ogg','SpeechDFT-16-8-mono-5secs.wav','FemaleSpeech-16-8-mono-3secs.wav','CleanSpeech-16-mono-3secs.ogg'};
x = [];
for k = 1:numel(src)
  [s,f] = audioread(src{k}); s = resample(s(:,1),fs,f); s = s/rms(s)*0.05;
  for i = 1:round(3*fs):numel(s)-round(3*fs)
    x = [x; s(i:i+round(3*fs)-1)*10^((rand*24-12)/20)]; %#ok<AGROW>
  end
end
fprintf('test signal %.1f s\n', numel(x)/fs);
[sdI,mI] = metrics(x,fs); fprintf('input           sd %5.2f mod %6.2f\n',sdI,mI);
P = []; L = {};
for r = [1.5 2 3 4 8 20], for rel = [0.05 0.1 0.2 0.5 1 2], for att = [0.001 0.01 0.05], for thr = [-40 -30]
  c = compressor('Threshold',thr,'Ratio',r,'AttackTime',att,'ReleaseTime',rel,'SampleRate',fs);
  [s1,m1] = metrics(c(x),fs); P(end+1,:) = [s1 m1]; %#ok<AGROW>
end, end, end, end
fprintf('%d compressor settings; most even: sd %.2f (mod %.2f)\n', size(P,1), min(P(:,1)), P(P(:,1)==min(P(:,1)),2));
for fc = [0.3 0.6 1.2], for strength = [0.6 0.9 1.0]
  [s1,m1] = metrics(leveller(x,fs,fc,strength),fs);
  ok = P(:,1) <= s1; if any(ok), best = max(P(ok,2)); else, best = NaN; end
  fprintf('ours fc=%.1f str=%.1f  sd %5.2f mod %6.2f | best comp as even: mod %6.2f (%d settings as even)\n',fc,strength,s1,m1,best,nnz(ok));
end, end
function y = leveller(x, fs, fc, strength)
  N = numel(x); y = zeros(N,1); aR = exp(-1/(0.8*fs)); aG = exp(-2*pi*fc/fs);
  p = mean(x(1:fs).^2); g1 = 0; g2 = 0; T = -26;
  for n = 1:N
    v = x(n)^2; if 10*log10(v+1e-12) > -65, p = aR*p + (1-aR)*v; end
    gd = strength*(T - 10*log10(p+1e-12)); gd = min(max(gd,-24),24);
    g1 = aG*g1 + (1-aG)*gd; g2 = aG*g2 + (1-aG)*g1;
    y(n) = x(n)*10^(g2/20);
  end
end
function [sdLevel, modDb] = metrics(x, fs)
  hop = round(0.02*fs);
  e = sqrt(movmean(x.^2, round(0.01*fs))); env = e(1:hop:end); fe = fs/hop;
  st = 10*log10(movmean(x.^2, round(2*fs))+1e-12); st = st(1:hop:end);
  act = st > max(st) - 40; sdLevel = std(st(act));
  envA = env(act)/mean(env(act)); [b,a] = butter(2,[2 8]/(fe/2),'bandpass');
  modDb = 10*log10(var(filtfilt(b,a,envA)));
end
