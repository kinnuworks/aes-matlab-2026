% Tuning on the BUILD slice only (evidence/EVAL_PLAN.md). 16 kHz for speed; the plan's run is at 48 kHz.
fs = 16000; root = fullfile(pwd,'.kit','data','LibriSpeech');
[progs, ids] = lilt_corpus(root,'build',fs,8);
sets = {};
for r = [1.5 2 3 4 8 20], for rel = [0.05 0.1 0.2 0.5 1 2], for att = [0.001 0.01 0.05], for thr = [-40 -30]
  sets{end+1} = {r,att,rel,thr}; %#ok<AGROW>
end, end, end, end
variants = {};
q = liltDefaults(); q.Lookahead = 0.8; q.FastRate = 500; variants{end+1} = q;
q.Evenness = 0.7; variants{end+1} = q;
q.Evenness = 0.4; variants{end+1} = q;
M = nan(numel(progs),numel(variants)); Ev = M; E0 = zeros(numel(progs),1); Emin = E0;
for k = 1:numel(progs)
  x = progs{k}; [E0(k),R0] = lilt_metrics(x,fs);
  P = zeros(numel(sets),2);
  for i = 1:numel(sets)
    s = sets{i}; c = compressor('Ratio',s{1},'AttackTime',s{2},'ReleaseTime',s{3},'Threshold',s{4},'KneeWidth',0,'SampleRate',fs);
    yc = c(x); yc = yc*rms(x)/rms(yc); [P(i,1),P(i,2)] = lilt_metrics(yc,fs);
  end
  Emin(k) = min(P(:,1));
  for v = 1:numel(variants)
    y = liltCore(x,fs,variants{v}); [Ev(k,v),Rl] = lilt_metrics(y,fs);
    ok = P(:,1) <= Ev(k,v); if any(ok), [bR,bi] = max(P(ok,2)); M(k,v) = Rl - bR; idx = find(ok); bs = sets{idx(bi)}; fprintf('   v%d lilt E %.2f R %.2f | best comp R %.2f E %.2f (r %.1f att %.3f rel %.2f thr %d)\n', v, Ev(k,v), Rl, bR, P(idx(bi),1), bs{1}, bs{2}, bs{3}, bs{4}); end
  end
  fprintf('spk %5d  in E %.2f R %.2f | comp Emin %.2f | lilt E %s | margin %s\n', ids(k), E0(k), R0, Emin(k), mat2str(Ev(k,:),3), mat2str(M(k,:),3));
end
fprintf('MEAN in E %.2f comp Emin %.2f\n', mean(E0), mean(Emin));
for v = 1:numel(variants)
  half = mean(Ev(:,v)) <= mean(E0) - 0.5*(mean(E0)-mean(Emin));
  q = variants{v}; fprintf('LA %.1f FR %d LT %.1f SR %.1f | ', q.Lookahead, q.FastRate, q.LevelTime, q.SlowRate); fprintf('variant %d: E %.2f  margin mean %.2f (n=%d with a comparable setting)  levels-hard=%d\n', v, mean(Ev(:,v)), mean(M(~isnan(M(:,v)),v)), nnz(~isnan(M(:,v))), half);
end
