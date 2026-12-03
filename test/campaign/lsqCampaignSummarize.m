function T = lsqCampaignSummarize(outDir)
% Collects the chunk tables of a campaign directory and prints the verdict per requirement of
% docs/lsqConstrained_spec.md, with the R3 rate and its two-sided 95% Clopper-Pearson interval.
  files = dir(fullfile(outDir, "chunk_*.mat"));
  parts = cell(numel(files), 1);
  cpu = zeros(numel(files), 2);
  for k = 1:numel(files)
    S = load(fullfile(files(k).folder, files(k).name), "T", "summary");
    parts{k} = S.T; cpu(k,:) = [S.summary.cpuSolve, S.summary.cpuTotal];
  end
  T = sortrows(vertcat(parts{:}), "seed");
  ran = ~T.skipped;
  has = @(tag) contains(T.failed, tag);
  nClass = nnz(T.inClass & ran);
  nR3 = nnz(has("R3"));
  converged = nClass - nR3;
  [low, high] = clopperPearson(converged, nClass);
  fprintf("problems %d (seeds %d to %d), skipped (dependent active set) %d, well conditioned " + ...
    "(reference error <= 1e-8) %d\n", height(T), min(T.seed), max(T.seed), nnz(T.skipped), nClass);
  fprintf("R3: %d of %d well-conditioned problems converged, %.3f%%, 95%% interval %.3f%% to %.3f%%  " + ...
    "[non-converged exitflags: %s]\n", converged, nClass, 100*converged/nClass, 100*low, 100*high, ...
    mat2str(unique(T.exitflag(has("R3"))).'));
  fprintf("R2 failures (exitflag 1 but inaccurate or KKT gate): %d of %d with exitflag 1; %d of them well " + ...
    "conditioned\n", nnz(has("R2")), nnz(T.exitflag == 1 & ran), nnz(has("R2") & T.inClass));
  fprintf("R7 failures (no message): %d;  exceptions: %d\n", nnz(has("R7")), nnz(has("exception")));
  if ismember("compareFlag", T.Properties.VariableNames) && any(~isnan(T.compareFlag))
    compared = ~isnan(T.compareFlag) & ran;
    inClass = compared & T.inClass;
    fprintf("comparison solver on %d (%d well conditioned): exitflag 1 on %d, of which error > 1e-6: %d; " + ...
      "this solver exitflag 1 on %d of the well-conditioned ones, comparison solver on %d\n", nnz(compared), ...
      nnz(inClass), nnz(compared & T.compareFlag == 1), nnz(compared & T.compareFlag == 1 & T.compareErr > 1e-6), ...
      nnz(inClass & T.exitflag == 1), nnz(inClass & T.compareFlag == 1));
  end
  fprintf("solve time: mean %.1f ms, median %.1f ms, 99%% %.0f ms, max %.1f s; build mean %.1f ms\n", ...
    1e3*mean(T.solveTime(ran)), 1e3*median(T.solveTime(ran)), 1e3*quantile(T.solveTime(ran), 0.99), ...
    max(T.solveTime), 1e3*mean(T.buildTime));
  fprintf("CPU per problem: solve %.1f ms, everything %.1f ms (single thread)\n", ...
    1e3*sum(cpu(:,1))/height(T), 1e3*sum(cpu(:,2))/height(T));
  fprintf("iterations: median %d, 99%% %d, max %d\n", median(T.iterations(ran)), ...
    quantile(T.iterations(ran), 0.99), max(T.iterations));
  fprintf("failing seeds (first 40): %s\n", mat2str(T.seed(find(T.failed ~= "", 40)).'));
end


function [low, high] = clopperPearson(successes, trials)
  % Two-sided 95% Clopper-Pearson interval of a binomial proportion (base MATLAB only).
  if trials == 0
    low = NaN; high = NaN;
    return
  end
  failures = trials - successes;
  if successes == 0, low = 0; else, low = betaincinv(0.025, successes, failures + 1); end
  if failures == 0, high = 1; else, high = betaincinv(0.975, successes + 1, failures); end
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
