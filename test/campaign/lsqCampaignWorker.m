function lsqCampaignWorker(firstSeed, lastSeed, outDir, worker, workers, chunk)
% Runs every chunk of seeds whose index is congruent to worker (mod workers); skips chunks already saved, so a
% campaign can be restarted. See lsqCampaignLaunch.sh.
  starts = firstSeed:chunk:lastSeed;
  for c = 1:numel(starts)
    if mod(c - 1, workers) ~= worker, continue, end
    a = starts(c); b = min(lastSeed, a + chunk - 1);
    if isfile(fullfile(outDir, sprintf("chunk_%d_%d.mat", a, b))), continue, end
    t0 = tic;
    s = lsqCampaignRun(a, b, outDir);
    fprintf("chunk %d-%d: %d failures, %d in class, %.0f s\n", a, b, s.failures, s.inClass, toc(t0));
  end
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
