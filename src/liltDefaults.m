function p = liltDefaults()
%LILTDEFAULTS Default Lilt settings (shared by liltCore, the plugin and the evaluation).
p.Target = -26;        % dBFS RMS of active speech
p.Evenness = 1.0;      % 0 = no levelling, 1 = full correction toward Target
p.Lookahead = 1.0;     % s
p.FastRate = 400;       % dB/s gain change allowed in gaps between syllables
p.SlowRate = 1.5;      % dB/s gain change allowed while a syllable sounds
p.ValleyDepth = 8;     % dB below the slow envelope that counts as a gap
p.Gate = -50;          % dBFS: quieter 10 ms frames count as silence
p.MinPause = 0.12;     % s: a gap must last this long before the gain may move fast
p.Range = 18;          % dB maximum boost or cut
end
