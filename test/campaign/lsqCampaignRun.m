function summary = lsqCampaignRun(firstSeed, lastSeed, outDir, options)
% lsqCampaignRun runs the randomized campaign of docs/lsqConstrained_spec.md on seeds firstSeed:lastSeed ::
%
%   summary = lsqCampaignRun(1, 20000, "/path/out")
%
% Per problem (campaignLsqProblem(seed)), with default options:
%   R3  the problem is well conditioned (reference error <= 1e-8)  =>  exitflag 1
%   R2  exitflag 1  =>  error <= max(1e-6, 100*reference error), KKT gates met (campaignCheck)   [all problems]
%   R7  exitflag ~= 1  =>  a message
% Every failure is appended to failures_<first>_<last>.jsonl as one JSON line with the seed, the generator
% parameters, and the measures; campaignLsqProblem(seed) rebuilds the problem exactly. A per-seed table
% (exitflag, error, reference error, iterations, times) is saved to chunk_<first>_<last>.mat. Runs single-threaded:
% the reference error depends on the BLAS thread count.
%
% Comparison with another solver (not used by default): Compare is a function handle [x, exitflag] = Compare(p),
% called on every CompareEvery-th seed; its exitflag and error (the same per-variable error) are saved in the
% columns compareFlag and compareErr. For example, to compare with lsqlin:
%
%   compare = @(p) lsqlinForCampaign(p);   % with, in a file of its own:
%   % function [x, exitflag] = lsqlinForCampaign(p)
%   %   [x, ~, ~, exitflag] = lsqlin(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], optimset("Display", "off"));
%   % end
%   lsqCampaignRun(1, 2000, "/path/out", Compare=compare, CompareEvery=10)
  arguments
    firstSeed (1,1) double
    lastSeed (1,1) double
    outDir (1,1) string
    options.Threads (1,1) double = 1
    options.Compare = []
    options.CompareEvery (1,1) double {mustBePositive, mustBeInteger} = 1
  end
  maxNumCompThreads(options.Threads);
  if ~isfolder(outDir), mkdir(outDir); end
  tag = sprintf("%d_%d", firstSeed, lastSeed);
  failFile = fullfile(outDir, "failures_" + tag + ".jsonl");
  fid = fopen(failFile, "w");
  cleanup = onCleanup(@() fclose(fid));
  seeds = (firstSeed:lastSeed).';
  N = numel(seeds);
  T = table(seeds, zeros(N,1), NaN(N,1), NaN(N,1), zeros(N,1), zeros(N,1), false(N,1), false(N,1), zeros(N,1), ...
    zeros(N,1), strings(N,1), NaN(N,1), strings(N,1), NaN(N,1), NaN(N,1), 'VariableNames', ["seed", "exitflag", ...
    "err", "oracleErr", "iterations", "n", "inClass", "skipped", "solveTime", "buildTime", "failed", "kktMax", ...
    "structure", "compareFlag", "compareErr"]);
  warnState = warning("off", "all");
  restore = onCleanup(@() warning(warnState));
  cpuSolve = 0; cpuStart = cputime;
  for k = 1:N
    seed = seeds(k);
    t0 = tic;
    p = campaignLsqProblem(seed);
    T.buildTime(k) = toc(t0);
    T.n(k) = p.sizes.n; T.oracleErr(k) = p.oracleErr; T.structure(k) = p.params.structure;
    if ~p.valid
      T.skipped(k) = true;
      continue
    end
    kinds = strings(1, 0);
    record = struct("seed", seed, "params", p.params, "sizes", p.sizes, "oracleErr", p.oracleErr);
    try
      t0 = tic; c0 = cputime;
      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
      T.solveTime(k) = toc(t0); cpuSolve = cpuSolve + (cputime - c0);
      r = campaignCheck(p, x, exitflag, output, lambda);
      T.exitflag(k) = exitflag; T.err(k) = r.err; T.iterations(k) = output.iterations;
      T.inClass(k) = r.inClass; T.kktMax(k) = r.kkt.max;
      if ~r.r3ok, kinds(end+1) = "R3"; end %#ok<AGROW>
      if ~r.r2ok, kinds(end+1) = "R2"; end %#ok<AGROW>
      if ~r.r7ok, kinds(end+1) = "R7"; end %#ok<AGROW>
      record.exitflag = exitflag; record.err = r.err; record.bound = r.bound; record.kkt = r.kkt;
      record.minMultiplier = r.minMultiplier; record.iterations = output.iterations;
      record.message = string(output.message);
      if ~isempty(options.Compare) && mod(seed, options.CompareEvery) == 0
        try
          [xCompare, flagCompare] = options.Compare(p);
          T.compareFlag(k) = flagCompare;
          if ~isempty(xCompare), T.compareErr(k) = p.errFn(xCompare); end
        catch
          T.compareFlag(k) = -99;
        end
      end
    catch err
      kinds(end+1) = "exception"; %#ok<AGROW>
      record.message = string(err.identifier) + ": " + string(err.message);
      T.exitflag(k) = -99;
    end
    if ~isempty(kinds)
      T.failed(k) = join(kinds, "+");
      record.failed = T.failed(k);
      fprintf(fid, "%s\n", jsonencode(record));
    end
  end
  summary = struct("first", firstSeed, "last", lastSeed, "problems", N, "skipped", nnz(T.skipped), ...
    "inClass", nnz(T.inClass), "failures", nnz(T.failed ~= ""), "solveTime", sum(T.solveTime), ...
    "buildTime", sum(T.buildTime), "cpuSolve", cpuSolve, "cpuTotal", cputime - cpuStart);
  save(fullfile(outDir, "chunk_" + tag + ".mat"), "T", "summary");
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
