% How far is MATLAB's compressor's measured attack/release (10-90% of gain change) from its labels?
addpath('tools'); fs = 48000;
att = [0.001 0.005 0.010 0.030 0.100]; rel = [0.050 0.200 0.500];
fprintf('label_att_ms label_rel_ms thr ratio meas_att_ms meas_rel_ms\n');
for thr = [-30 -20]
 for ratio = [4 20]
  for a = att
   for r = rel
    c = compressor('Threshold',thr,'Ratio',ratio,'AttackTime',a,'ReleaseTime',r,'SampleRate',fs,'KneeWidth',0);
    [ma, mr] = measure_ballistics(@(x) c(x), fs, -40, -6);
    fprintf('%6.0f %6.0f %4d %3d %8.1f %8.1f\n', a*1e3, r*1e3, thr, ratio, ma, mr);
   end
  end
 end
end
