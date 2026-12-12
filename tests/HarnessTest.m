classdef HarnessTest < matlab.unittest.TestCase
    % The measurement harness must read a known reference correctly before it judges our plugin.
    methods (Test)
        function staticCurveMatchesBuiltInCompressor(tc)
            addpath(fullfile(fileparts(mfilename('fullpath')),'..','tools'));
            fs = 48000;
            c = compressor('Threshold',-20,'Ratio',4,'KneeWidth',0,'SampleRate',fs);
            [inDb,outDb] = measure_static_curve(@(x) c(x), fs, [-40 -30 -10 0]);
            expected = [-40 -30 -20+(-10+20)/4 -20+(0+20)/4];
            tc.verifyEqual(outDb, expected, 'AbsTol', 0.6);
        end
        function ballisticsAreOrderedAndFinite(tc)
            addpath(fullfile(fileparts(mfilename('fullpath')),'..','tools'));
            fs = 48000;
            c = compressor('Threshold',-30,'Ratio',8,'AttackTime',0.005,'ReleaseTime',0.2,'SampleRate',fs);
            [a,r] = measure_ballistics(@(x) c(x), fs, -40, -6);
            tc.verifyGreaterThan(a, 0); tc.verifyGreaterThan(r, a);
            tc.verifyLessThan(a, 50);  tc.verifyLessThan(r, 1500);
        end
    end
end
