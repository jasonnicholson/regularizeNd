function [p, x, exitflag, output, lambda, r] = lsqCampaignReproduce(seed, overrides)
% Rebuilds and re-solves one campaign problem from its seed (optionally with generator parameters overridden, to
% find which difficulty causes a failure) and prints the acceptance measures.
  if nargin < 2, overrides = struct(); end
  % The campaign runs single-threaded (lsqCampaignRun); the reference error depends on the BLAS thread count
  % (measured: 2.5e-11 single-threaded, 3.2e-12 multithreaded), and near the class threshold so does the class.
  previousThreads = maxNumCompThreads(1);
  restoreThreads = onCleanup(@() maxNumCompThreads(previousThreads));
  p = campaignLsqProblem(seed, overrides);
  [x, ~, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
  r = campaignCheck(p, x, exitflag, output, lambda);
  fprintf("seed %d: exitflag %d, error %.2e (bound %.2e, reference %.2e), KKT %.1e, R2 %d R3 %d: %s\n", seed, ...
    exitflag, r.err, r.bound, p.oracleErr, r.kkt.max, r.r2ok, r.r3ok, output.message);
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
