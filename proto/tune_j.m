fs = 16000; root = fullfile(pwd,'.kit','data','LibriSpeech');
[progs, ids, bounds] = lilt_corpus(root,'build',fs,8);
sets = {};
for r = [1.5 2 3 4 8 20], for rel = [0.05 0.1 0.2 0.5 1 2], for att = [0.001 0.01 0.05], for thr = [-40 -30]
  sets{end+1} = {r,att,rel,thr}; %#ok<AGROW>
end, end, end, end
q = Lilt.defaults(); V = {};
for cu = [3], for rg = [0 6 10 15]
  q.CatchUp = cu; q.NoiseMargin = rg; V{end+1} = q; %#ok<AGROW>
end, end
for k = 1:numel(progs)
  x = progs{k}; [~,R0] = lilt_metrics(x,fs); J0 = lilt_jumperr(x,fs,bounds{k});
  P = zeros(numel(sets),2);
  for i = 1:numel(sets)
    s = sets{i}; c = compressor('Ratio',s{1},'AttackTime',s{2},'ReleaseTime',s{3},'Threshold',s{4},'KneeWidth',0,'SampleRate',fs);
    yc = c(x); P(i,:) = [lilt_jumperr(yc,fs,bounds{k}), 0]; [~,P(i,2)] = lilt_metrics(yc*rms(x)/rms(yc),fs);
  end

  for v = 1:numel(V)
    y = Lilt.reference(x,fs,V{v}); D = round(V{v}.Lookahead*fs); y = y(D+1:end); y(end+D) = 0;
    Jl = lilt_jumperr(y,fs,bounds{k}); [~,Rl] = lilt_metrics(y,fs);
    ok = P(:,1) <= Jl; if any(ok), m = Rl - max(P(ok,2)); else, m = NaN; end
    MM(k,v) = m; JJ(k,v) = Jl; RR(k,v) = Rl - R0;
  end
end
for v = 1:numel(V), q = V{v}; fprintf('CatchUp %g NoiseMargin %g | J %.2f  dR(vs input) %.2f  margin mean %.2f wins %d/%d\n', q.CatchUp, q.NoiseMargin, mean(JJ(:,v)), mean(RR(:,v)), mean(MM(~isnan(MM(:,v)),v)), nnz(MM(:,v)>0 | isnan(MM(:,v))), size(MM,1)); end
