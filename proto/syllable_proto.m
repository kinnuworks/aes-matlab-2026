% Prototype: level a voice while keeping its 2-8 Hz syllable modulation.
% Compare against MATLAB's compressor tuned to give similar level evenness.
files = {'FemaleVolumeUp-16-mono-11secs.ogg','MaleVolumeUp-16-mono-6secs.ogg','Counting-16-44p1-mono-15secs.wav','SingingAMajor-16-mono-18secs.ogg'};
for k = 1:numel(files)
  [x,fs] = audioread(files{k}); x = x(:,1);
  [sdI,mI] = metrics(x,fs); fprintf('%s  input sd %.2f mod %.2f\n',files{k},sdI,mI);
  for fc = [0.25 0.5 1 2]
    y1 = syllable_safe(x, fs, fc); [s1,m1] = metrics(y1,fs);
    fprintf('   ours fc=%.2f Hz       sd %6.2f  mod %7.2f\n',fc,s1,m1);
  end
  for r = [2 4 8]
   for rel = [0.1 0.5]
    c = compressor('Threshold',-40,'Ratio',r,'AttackTime',0.005,'ReleaseTime',rel,'SampleRate',fs);
    [s2,m2] = metrics(c(x),fs);
    fprintf('   comp r=%d rel=%.1f     sd %6.2f  mod %7.2f\n',r,rel,s2,m2);
   end
  end
end

function y = syllable_safe(x, fs, fc)
  % slow loudness follower (400 ms RMS), gain toward -20 dBFS, gain low-passed at 1.2 Hz so it
  % cannot move at syllable rate; gain frozen when level is near the noise floor.
  N = numel(x); y = zeros(N,1);
  aR = exp(-1/(0.4*fs));                 % RMS follower
  aG = exp(-2*pi*fc/fs);       % two cascaded one-poles on the gain (dB)
  p = 1e-6; g1 = 0; g2 = 0; floorDb = -60;
  for n = 1:N
    p = aR*p + (1-aR)*x(n)^2;
    L = 10*log10(p+1e-12);
    floorDb = min(floorDb + 2/fs, L);      % minimum tracker, rises 2 dB/s
    if L > floorDb + 12
      gd = min(max(-20 - L, -18), 18);
    else
      gd = g2;                            % freeze in gaps
    end
    g1 = aG*g1 + (1-aG)*gd; g2 = aG*g2 + (1-aG)*g1;
    y(n) = x(n)*10^(g2/20);
  end
end

function [sdLevel, modDb] = metrics(x, fs)
  % sdLevel: std of 2 s phrase level (dB) over active frames (evenness; lower = more even)
  % modDb: 2-8 Hz envelope modulation power relative to the envelope mean (dB; higher = more rhythm kept)
  hop = round(0.02*fs); w = round(2*fs);
  e = sqrt(movmean(x.^2, round(0.01*fs))); env = e(1:hop:end); fe = fs/hop;
  st = 10*log10(movmean(x.^2, w)+1e-12); st = st(1:hop:end);
  act = st > max(st) - 30;
  sdLevel = std(st(act));
  envA = env(act); envA = envA/mean(envA);
  [b,a] = butter(2,[2 8]/(fe/2),'bandpass');
  modDb = 10*log10(var(filtfilt(b,a,envA)));
end
