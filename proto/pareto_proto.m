% Pareto test: phrase evenness (sd of 2 s level, lower better) vs 2-8 Hz modulation kept (higher better).
files = {'FemaleVolumeUp-16-mono-11secs.ogg','MaleVolumeUp-16-mono-6secs.ogg','Counting-16-44p1-mono-15secs.wav'};
for k = 1:numel(files)
  [x,fs] = audioread(files{k}); x = x(:,1);
  [sdI,mI] = metrics(x,fs); fprintf('%s input sd %.2f mod %.2f\n',files{k},sdI,mI);
  P = [];
  for r = [1.5 2 3 4 8], for rel = [0.05 0.1 0.2 0.5 1 2], for att = [0.001 0.01 0.05]
    c = compressor('Threshold',-45,'Ratio',r,'AttackTime',att,'ReleaseTime',rel,'SampleRate',fs);
    [s,m] = metrics(c(x),fs); P(end+1,:) = [s m]; %#ok<AGROW>
  end, end, end
  for fc = [0.3 0.6 1.2], for strength = [0.5 0.8 1.0]
    [s,m] = metrics(leveller(x,fs,fc,strength),fs);
    % best compressor modulation among settings at least as even as ours
    ok = P(:,1) <= s; if any(ok), best = max(P(ok,2)); else, best = NaN; end
    fprintf('  ours fc=%.1f str=%.1f  sd %5.2f mod %6.2f | best comp at <= this sd: mod %6.2f  -> %s\n', ...
      fc,strength,s,m,best, tern(isnan(best)||m>best,'OURS BEYOND FRONT','comp matches'));
  end, end
end
function out = tern(c,a,b), if c, out=a; else, out=b; end, end
function y = leveller(x, fs, fc, strength)
  % level = 1.5 s RMS of the voice; gain = strength*(target-level), smoothed by two one-poles at fc
  N = numel(x); y = zeros(N,1); aR = exp(-1/(1.5*fs)); aG = exp(-2*pi*fc/fs);
  p = mean(x(1:min(N,fs)).^2); g1 = 0; g2 = 0; T = -23;
  for n = 1:N
    v = x(n)^2; if 10*log10(v+1e-12) > -60, p = aR*p + (1-aR)*v; end   % ignore near-silence
    gd = strength*(T - 10*log10(p+1e-12)); gd = min(max(gd,-24),24);
    g1 = aG*g1 + (1-aG)*gd; g2 = aG*g2 + (1-aG)*g1;
    y(n) = x(n)*10^(g2/20);
  end
end
function [sdLevel, modDb] = metrics(x, fs)
  hop = round(0.02*fs);
  e = sqrt(movmean(x.^2, round(0.01*fs))); env = e(1:hop:end); fe = fs/hop;
  st = 10*log10(movmean(x.^2, round(2*fs))+1e-12); st = st(1:hop:end);
  act = st > max(st) - 30; sdLevel = std(st(act));
  envA = env(act)/mean(env(act)); [b,a] = butter(2,[2 8]/(fe/2),'bandpass');
  modDb = 10*log10(var(filtfilt(b,a,envA)));
end
