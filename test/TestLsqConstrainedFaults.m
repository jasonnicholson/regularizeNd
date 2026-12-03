classdef TestLsqConstrainedFaults < matlab.unittest.TestCase
  % Fault-injection tests for lsqConstrained failure paths and stopping rules, using internal.setRegularizeNdHooks:
  %   lsqConstrainedFactorFn(K, E, deltaP, deltaE) -> solve handle   (replaces the KKT factorization)
  %   lsqConstrainedStepFn(alpha, iter) -> alpha                     (modifies the step length)
  %   lsqConstrainedIterateFn(x, s, z, y) -> [x, s, z, y]            (modifies the iterate after each step)
  %   lsqConstrainedObserverFn(state)                                (sees every iterate, including phase 1)
  %
  % No test depends on a particular iteration number. Tests that need the solve to stop in a particular state
  % first record the iteration trace (Display = "iter") of a run with the same hooks, pick the first iteration
  % whose printed residuals meet the wanted conditions, and then freeze the steps from that iteration on.

  properties (TestParameter)
    polishFault = {"multipliers", "x", "throw", "nan"};
  end

  methods (TestMethodSetup)
    function clearHooks(testCase)
      internal.clearRegularizeNdHooks();
      testCase.addTeardown(@internal.clearRegularizeNdHooks);
    end
  end

  methods (Test)
    %% Numerical failures
    function factorizationFailsAtStartingPoint(testCase)
      setHooks("lsqConstrainedFactorFn", @throwInjected);
      p = smallProblem();

      [x, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "starting point");
      testCase.verifySubstring(output.message, "injected factorization failure");
      testCase.verifyTrue(all(isnan(x)));
    end

    function factorizationFailsDuringIterations(testCase)
      setHooks("lsqConstrainedFactorFn", failingOnCall(4, "throw"));
      p = smallProblem();

      [x, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "Factorization failed");
      testCase.verifyTrue(all(isfinite(x)), "The best finite iterate should be returned.");
    end

    function searchDirectionNotFinite(testCase)
      setHooks("lsqConstrainedFactorFn", failingOnCall(4, "nan"));
      p = smallProblem();

      [x, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "search direction");
      testCase.verifyTrue(all(isfinite(x)));
    end

    function iteratesBecomeNonFinite(testCase)
      counter = newCounter();
      setHooks("lsqConstrainedIterateFn", @(x, s, z, y) poisonOnCall(counter, 3, x, s, z, y));
      p = smallProblem();

      [x, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "non-finite");
      testCase.verifyTrue(all(isfinite(x)));
      testCase.verifyEqual(output.iterations, 3);
    end

    function startingPointSolveNotFinite(testCase)
      setHooks("lsqConstrainedFactorFn", failingOnCall(1, "nan"));
      p = smallProblem();

      [~, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "starting point");
    end

    function safeguardDirectionNotFinite(testCase)
      % With Mehrotra disabled, the safeguarded direction is the first one checked for finiteness.
      internal.setRegularizeNdHooks(struct("lsqConstrainedFactorFn", failingOnCall(4, "nan"), ...
        "lsqConstrainedUseMehrotra", false));
      p = smallProblem();

      [x, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "search direction");
      testCase.verifyTrue(all(isfinite(x)));
    end

    function equalityOnlyFactorizationFails(testCase)
      setHooks("lsqConstrainedFactorFn", @throwInjected);
      [~, ~, ~, exitflag, output] = lsqConstrained(eye(3), [1; 2; 3], [], [], [1 1 1], 1);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "Numerical failure solving the KKT system");
    end

    function equalityOnlyInaccurateSolve(testCase)
      % Corrupt only the multiplier part of the KKT solution: x stays feasible but stationarity fails.
      n = 3;
      setHooks("lsqConstrainedFactorFn", @(K, E, dP, dE) corruptMultipliers(K, E, n));
      [~, ~, ~, exitflag, output] = lsqConstrained(eye(n), [1; 2; 3], [], [], [1 1 1], 1);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "ill-conditioned");
    end

    function equalityOnlyInaccurateSolveOfConsistentEqualitiesIsNotInfeasible(testCase)
      % Corrupt x so the equalities look violated. They are consistent (lsqminnorm satisfies them), so the result
      % must be a numerical failure (-8), not infeasibility (-2).
      n = 3;
      setHooks("lsqConstrainedFactorFn", @(K, E, dP, dE) corruptX(K, E, n));
      [~, ~, ~, exitflag, output] = lsqConstrained(eye(n), [1; 2; 3], [], [], [1 1 1], 1);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "consistent");
    end

    %% Stalls
    function stallStopsTenIterationsAfterTheLastProgress(testCase)
      % Tiny steps from the start: the constraints are never satisfied. The phase-1 check runs with the same
      % frozen steps, so it cannot confirm infeasibility and the result must be -8, not -2.
      setHooks("lsqConstrainedStepFn", @(alpha, iter) 1e-12);
      p = smallProblem();

      [~, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8);
      testCase.verifySubstring(output.message, "constraints unsatisfied");
      testCase.verifyEqual(output.iterations, 10, "The stall window is 10 iterations.");
    end

    function slowSteadyProgressIsNotAStall(testCase)
      % Steps of 3% improve the progress measure by more than 10% within any 10 iterations (but by less than
      % 10% from one iteration to the next), so the solve must run on to MaxIterations. Safeguarded steps only: their
      % centering sigma <= 0.5 makes mu fall by at least 1.5% per step, where Mehrotra's sigma can be close to 1.
      internal.setRegularizeNdHooks(struct("lsqConstrainedStepFn", @(alpha, iter) 0.03, ...
        "lsqConstrainedUseMehrotra", false));
      p = smallProblem();

      % The tolerances make the primal residual dominate the progress measure; it falls by exactly 3% per step.
      [~, ~, ~, exitflag, output] = solve(p, lsqConstrainedOptions("MaxIterations", 40, "ConstraintTolerance", 1e-12, ...
        "OptimalityTolerance", 1e-2));

      testCase.verifyEqual(exitflag, 0, output.message);
      testCase.verifyEqual(output.iterations, 40);
    end

    function progressBelowTenPercentPerWindowIsAStall(testCase)
      % Steps of 0.4% improve the measure by about 4% in 10 iterations: a stall, declared at iteration 10.
      setHooks("lsqConstrainedStepFn", @(alpha, iter) 0.004);
      p = smallProblem();

      [~, ~, ~, exitflag, output] = solve(p, lsqConstrainedOptions("MaxIterations", 40));

      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifyEqual(output.iterations, 10);
    end

    function stallWithinThousandTimesToleranceGivesExitflag2(testCase)
      % Freeze where the constraints are satisfied and the gap is between 3 and 300 times its tolerance (dual
      % residual below 300 times): what a precision floor looks like. Polishing is blocked, so the result stays 2.
      p = smallProblem();
      opts = lsqConstrainedOptions("ConstraintTolerance", 1e-2, "OptimalityTolerance", 1e-9);
      trace = iterationTrace(p, opts);
      tolO = opts.OptimalityTolerance;
      k = find(trace.primal <= opts.ConstraintTolerance & trace.dual <= 300*tolO ...
        & trace.gap > 3*tolO & trace.gap <= 300*tolO, 1);
      testCase.assertNotEmpty(k, "No iterate of the damped solve is in the exitflag-2 window.");

      hooks = polishBlockingHooks(0);
      hooks.lsqConstrainedStepFn = dampedUntil(trace.iter(k));
      internal.setRegularizeNdHooks(hooks);
      [x, ~, ~, exitflag, output] = solve(p, opts);

      testCase.verifyEqual(exitflag, 2, output.message);
      testCase.verifySubstring(output.message, "constraints satisfied");
      % The stall is declared 10 iterations after the freeze. The solution of this problem is less than half the
      % starting estimate of its size, so a second pass in rescaled units follows; it is frozen too and stalls
      % after another 10.
      testCase.verifyTrue(ismember(output.iterations, trace.iter(k) + [10 20]), string(output.iterations));
      testCase.verifyLessThanOrEqual(output.constrviolation, 1e-2);
      testCase.verifyTrue(all(isfinite(x)));
    end

    function stallWithinThousandTimesToleranceIsPolishedToExitflag1(testCase)
      % Same stall, polishing allowed: the best iterate identifies the active set, so the result is a polished
      % KKT point with exitflag 1.
      p = smallProblem();
      opts = lsqConstrainedOptions("ConstraintTolerance", 1e-2, "OptimalityTolerance", 1e-9);
      trace = iterationTrace(p, opts);
      tolO = opts.OptimalityTolerance;
      k = find(trace.primal <= opts.ConstraintTolerance & trace.dual <= 300*tolO ...
        & trace.gap > 3*tolO & trace.gap <= 300*tolO, 1);
      testCase.assertNotEmpty(k);

      setHooks("lsqConstrainedStepFn", dampedUntil(trace.iter(k)));
      [x, ~, ~, exitflag, output, lambda] = solve(p, opts);

      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifySubstring(output.message, "solution polished");
      kkt = lsqKktResiduals(p.C, p.d, p.A, p.b, [], [], p.lb, p.ub, x, lambda);
      testCase.verifyLessThan(kkt.max, 1e-10);
    end

    function stallWithOnlyTheGapBeyondThousandTimesToleranceIsNotExitflag2(testCase)
      % With undamped steps the dual residual falls much faster than the gap. Pick the first iterate whose gap is
      % at least 100 times its dual residual with the constraints satisfied, and choose OptimalityTolerance so
      % that the gap is 3e4 times the tolerance while the dual residual is below 300 times: only the gap is
      % outside the exitflag-2 window. That is not a precision floor: -8. Polishing is blocked (it would otherwise
      % verify the stalled point's active set and correctly return exitflag 1).
      p = smallProblem();
      opts = lsqConstrainedOptions("ConstraintTolerance", 1e-2, "OptimalityTolerance", 1e-14);
      trace = iterationTrace(p, opts, 1);
      k = find(trace.primal <= opts.ConstraintTolerance & trace.gap >= 100*trace.dual & trace.gap > 1e-10, 1);
      testCase.assertNotEmpty(k, "No iterate has a gap 100 times its dual residual.");
      opts.OptimalityTolerance = trace.gap(k)/3e4;

      hooks = polishBlockingHooks(0);
      hooks.lsqConstrainedStepFn = dampedUntil(trace.iter(k), 1);
      internal.setRegularizeNdHooks(hooks);
      [~, ~, ~, exitflag, output] = solve(p, opts);

      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifySubstring(output.message, "before converging");
      testCase.verifyEqual(output.iterations, trace.iter(k) + 10);
    end

    function stallWithConstraintsJustOutsideToleranceIsNotExitflag2(testCase)
      % Freeze where the primal residual is between 3 and 300 times ConstraintTolerance and the other measures
      % are (trivially) within tolerance. Exitflag 2 promises satisfied constraints, so this must be -8.
      p = smallProblem();
      opts = lsqConstrainedOptions("ConstraintTolerance", 1e-6, "OptimalityTolerance", 10);
      trace = iterationTrace(p, opts);
      tolC = opts.ConstraintTolerance;
      k = find(trace.primal > 3*tolC & trace.primal <= 300*tolC, 1);
      testCase.assertNotEmpty(k, "No iterate of the damped solve has its primal residual in (3, 300] x tolerance.");
      testCase.assertLessThanOrEqual([trace.dual(k), trace.gap(k)], 10);

      setHooks("lsqConstrainedStepFn", dampedUntil(trace.iter(k)));
      [~, ~, ~, exitflag, output] = solve(p, opts);

      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifySubstring(output.message, "constraints unsatisfied");
    end

    function largeDualResidualIsNeitherConvergedNorExitflag2(testCase)
      % After the first step, shift x by 10, shrink z by 1e-12, and freeze. The gap is then far below its tolerance
      % and the (deliberately huge) ConstraintTolerance is met, but the dual residual is of order one. The dual residual alone must prevent both
      % "converged" and "limit of precision". Polishing after the stall is blocked: with this ConstraintTolerance the
      % unconstrained minimizer counts as feasible, so polishing would (correctly) return it with exitflag 1. The
      % stall is declared at iteration 11 (the freeze after step 1, plus the 10-iteration window).
      p = smallProblem();
      opts = lsqConstrainedOptions("ConstraintTolerance", 1e3, "OptimalityTolerance", 1e-8);
      counter = newCounter();
      counter("iter") = 0;
      internal.setRegularizeNdHooks(struct( ...
        "lsqConstrainedIterateFn", @(x, s, z, y) shiftXAndShrinkMultipliersOnCall(counter, 1, x, s, z, y), ...
        "lsqConstrainedStepFn", @(alpha, iter) alpha*(iter < 1) + 1e-12*(iter >= 1), ...
        "lsqConstrainedObserverFn", @(iterate) recordIteration(counter, iterate), ...
        "lsqConstrainedFactorFn", @(K, E, dP, dE) factorUntilIteration(K, E, counter, 11)));

      [~, ~, ~, exitflag, output] = solve(p, opts);

      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifySubstring(output.message, "before converging");
      dualResidual = sscanf(extractAfter(string(output.message), "dual inf "), "%g", 1);
      gap = sscanf(extractAfter(string(output.message), "gap "), "%g", 1);
      testCase.verifyGreaterThan(dualResidual, 1e3*opts.OptimalityTolerance);
      testCase.verifyLessThan(gap, opts.OptimalityTolerance, "The returned iterate must be the perturbed one.");
    end

    %% Best iterate
    function bestIterateIsReturnedAfterStall(testCase)
      % Reference: the iterate after k steps. Then repeat with the iterate after it pushed far away and the steps
      % frozen. Every later iterate is worse, so the stalled solve must return the reference iterate.
      p = smallProblem();
      k = 3;
      xReference = solve(p, lsqConstrainedOptions("MaxIterations", k));

      counter = newCounter();
      internal.setRegularizeNdHooks(struct( ...
        "lsqConstrainedIterateFn", @(x, s, z, y) shiftXOnCall(counter, k + 1, x, s, z, y), ...
        "lsqConstrainedStepFn", @(alpha, iter) alpha*(iter < k) + 1e-12*(iter >= k)));
      [x, ~, ~, exitflag, output] = solve(p);

      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifyEqual(output.iterations, k + 10);
      testCase.verifyEqual(x, xReference, "AbsTol", 1e-13);
    end

    function bestIterateIsReturnedAtMaxIterations(testCase)
      p = smallProblem();
      k = 3;
      xReference = solve(p, lsqConstrainedOptions("MaxIterations", k));

      counter = newCounter();
      setHooks("lsqConstrainedIterateFn", @(x, s, z, y) shiftXOnCall(counter, k + 1, x, s, z, y));
      [x, ~, ~, exitflag, output] = solve(p, lsqConstrainedOptions("MaxIterations", k + 1));

      testCase.verifyEqual(exitflag, 0, output.message);
      testCase.verifyEqual(output.iterations, k + 1);
      testCase.verifyEqual(x, xReference, "AbsTol", 1e-13);
      testCase.verifyNotEqual(x, solve(p, lsqConstrainedOptions("MaxIterations", k + 1)), "The last iterate differs from the best.");
    end

    %% Polishing
    function rejectedPolishIsNotReportedAsConverged(testCase, polishFault)
      % A polishing solve that fails, or returns a point that is not a KKT point (wrong multipliers: dual
      % residual; wrong x: infeasible or not stationary), must be discarded. Exitflag 1 needs a verified (polished)
      % point, so the result is exitflag 2 with the interior-point solution.
      p = smallProblem();
      setHooks("lsqConstrainedFactorFn", @(K, E, dP, dE) factorWithPolishFault(K, E, 0, size(p.C, 2), polishFault));

      [x, ~, ~, exitflag, output, lambda] = solve(p);

      testCase.verifyEqual(exitflag, 2, output.message);
      testCase.verifyTrue(~contains(output.message, "polished"), output.message);
      kkt = lsqKktResiduals(p.C, p.d, p.A, p.b, [], [], p.lb, p.ub, x, lambda);
      testCase.verifyLessThan(kkt.max, 1e-6, "The interior-point solution must be returned.");
    end

    function polishRejectsPointThatViolatesAnEquality(testCase)
      % The polishing solve returns x shifted by -1e-3: every inequality (all upper bounds) is still satisfied,
      % and the huge OptimalityTolerance accepts the dual residual, so only the violated equality can reject it.
      rng(9, "twister");
      n = 6;
      C = randn(12, n);
      d = C*(0.3*ones(n, 1)) + 0.1*randn(12, 1);
      Aeq = ones(1, n);
      beq = 0.5;
      ub = 0.2*ones(n, 1);
      faults = newCounter();
      setHooks("lsqConstrainedFactorFn", @(K, E, dP, dE) factorWithShiftedPolish(K, E, 1, n, faults));

      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], Aeq, beq, [], ub, [], ...
        lsqConstrainedOptions("OptimalityTolerance", 10, "ConstraintTolerance", 1e-8));

      testCase.verifyGreaterThanOrEqual(faults("calls"), 1, "A polishing solve with active rows must have run.");
      testCase.verifyTrue(ismember(exitflag, [2 -8]), "The shifted point must be rejected, leaving x unverified: " + ...
        output.message);
      testCase.verifyEqual(Aeq*x, beq, "AbsTol", 1e-7);
      testCase.verifyLessThanOrEqual(max(x - ub), 1e-7);
    end

    function polishIsAppliedWithTheReferenceFactorization(testCase)
      % Control for the test above: the same hook without a fault polishes.
      p = smallProblem();
      setHooks("lsqConstrainedFactorFn", @(K, E, dP, dE) factorWithPolishFault(K, E, 0, size(p.C, 2), "none"));
      [~, ~, ~, exitflag, output] = solve(p);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifySubstring(output.message, "solution polished");
    end

    %% Phase 1
    function phaseOneRunsToCompletionOnFeasibleProblem(testCase)
      % Freeze only the main solve, so it ends with the constraints unsatisfied and phase 1 runs freely on a
      % feasible problem. Phase 1 finds a zero violation, so the result must be -8, never -2.
      p = smallProblem();
      phase = newCounter();
      internal.setRegularizeNdHooks(struct( ...
        "lsqConstrainedObserverFn", @(state) notePhase(phase, state), ...
        "lsqConstrainedStepFn", @(alpha, iter) freezeMainSolve(phase, alpha)));

      [~, ~, ~, exitflag, output] = solve(p);

      testCase.verifyGreaterThan(phase("phaseOneIterates"), 3, "Phase 1 must have run past its starting point.");
      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifySubstring(output.message, "constraints unsatisfied");
    end

    function phaseOneConfirmsInfeasibilityWhenMainSolveIsFrozen(testCase)
      % Control for the test above: same hooks, infeasible problem, so phase 1 must report -2.
      p = knownAnswerLsqProblem("infeasible", 1);
      phase = newCounter();
      internal.setRegularizeNdHooks(struct( ...
        "lsqConstrainedObserverFn", @(state) notePhase(phase, state), ...
        "lsqConstrainedStepFn", @(alpha, iter) freezeMainSolve(phase, alpha)));

      [~, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);

      testCase.verifyEqual(exitflag, -2, output.message);
    end

    function hooksDoNotPersist(testCase)
      % Sanity check that the hooks are cleared and the solver behaves normally.
      testCase.verifyEmpty(fieldnames(internal.getRegularizeNdHooks()));
      p = smallProblem();
      [~, ~, ~, exitflag] = solve(p);
      testCase.verifyEqual(exitflag, 1);
    end
  end
end


%% Problem and solve helpers
function p = smallProblem()
  rng(7, "twister");
  n = 20;
  p.C = sprandn(40, n, 0.2) + speye(40, n);
  p.d = randn(40, 1);
  p.A = sprandn(8, n, 0.4) + sparse(1:8, 1:8, 1, 8, n);
  p.b = 0.1*rand(8, 1);
  p.lb = -0.5*ones(n, 1);
  p.ub = 0.5*ones(n, 1);
end


function [x, resnorm, residual, exitflag, output, lambda] = solve(p, opts)
  if nargin < 2
    opts = [];
  end
  [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, [], [], p.lb, p.ub, [], opts);
end


function trace = iterationTrace(p, opts, cap) %#ok<INUSL> p is used inside evalc
  % Residuals printed by Display = "iter" for a solve whose steps are capped at cap (default 0.5, so the residuals
  % fall by at most half per iteration and every decade is visited). Fields: iter, primal, dual, gap.
  if nargin < 3
    cap = 0.5;
  end
  internal.setRegularizeNdHooks(struct("lsqConstrainedStepFn", dampedUntil(Inf, cap)));
  opts.Display = "iter";
  text = evalc("solve(p, opts);");
  internal.clearRegularizeNdHooks();
  rows = regexp(text, "^\s*(\d+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+\S+", "tokens", "lineanchors");
  values = cellfun(@(row) str2double(row(1:5)), rows, "UniformOutput", false);
  values = vertcat(values{:});
  trace = struct("iter", values(:,1), "primal", values(:,3), "dual", values(:,4), "gap", values(:,5));
end


function fn = dampedUntil(freezeIteration, cap)
  % Steps capped at cap (default 0.5) before freezeIteration and frozen (1e-12) from it on.
  if nargin < 2
    cap = 0.5;
  end
  fn = @(alpha, iter) min(alpha, cap)*(iter < freezeIteration) + 1e-12*(iter >= freezeIteration);
end


function setHooks(name, fn)
  hooks = struct();
  hooks.(name) = fn;
  internal.setRegularizeNdHooks(hooks);
end


function counter = newCounter()
  % Handle object for state shared with hook functions (no persistent variables, so nothing leaks between tests).
  counter = containers.Map("KeyType", "char", "ValueType", "double");
  counter("calls") = 0;
  counter("isPhaseOne") = 0;
  counter("phaseOneIterates") = 0;
end


%% Factorization hooks
function varargout = throwInjected(varargin) %#ok<STOUT>
  error("test:injected", "injected factorization failure");
end


function fn = failingOnCall(failCall, mode)
  % Returns a factorization hook that works normally until call number failCall.
  counter = newCounter();
  fn = @(K, E, deltaP, deltaE) factorOrFail(K, E, counter, failCall, mode);
end


function solveFn = factorOrFail(K, E, counter, failCall, mode)
  counter("calls") = counter("calls") + 1;
  if counter("calls") >= failCall
    if mode == "throw"
      error("test:injected", "injected factorization failure");
    end
    solveFn = @(rhs) NaN(size(rhs));
    return
  end
  solveFn = referenceSolve(K, E);
end


function solveFn = corruptMultipliers(K, E, n)
  inner = referenceSolve(K, E);
  solveFn = @(rhs) inner(rhs) + [zeros(n, 1); ones(numel(rhs) - n, 1)];
end


function solveFn = corruptX(K, E, n)
  inner = referenceSolve(K, E);
  solveFn = @(rhs) inner(rhs) + [ones(n, 1); zeros(numel(rhs) - n, 1)];
end


function hooks = polishBlockingHooks(nEqualities)
  % Hooks that make every polishing solve fail and leave all other solves alone. A polishing solve is
  % recognized by its equality block, which has more rows than the problem has equalities (it appends the
  % active inequality rows). Once one is blocked, further solves before the next iterate are polishing retries
  % with another active-set guess (possibly an empty one), and are blocked too.
  state = newCounter();
  state("blocking") = 0;
  hooks = struct("lsqConstrainedFactorFn", @(K, E, dP, dE) factorExceptPolish(K, E, nEqualities, state), ...
    "lsqConstrainedObserverFn", @(iterate) stopBlocking(state));
end


function stopBlocking(state)
  state("blocking") = 0; %#ok<NASGU> containers.Map is a handle
end


function solveFn = factorExceptPolish(K, E, nEqualities, state)
  if size(E, 1) > nEqualities || state("blocking")
    state("blocking") = 1; %#ok<NASGU> containers.Map is a handle
    error("test:injected", "polishing blocked");
  end
  solveFn = referenceSolve(K, E);
end


function solveFn = factorWithPolishFault(K, E, nEqualities, n, fault)
  inner = referenceSolve(K, E);
  if size(E, 1) <= nEqualities || fault == "none"
    solveFn = inner;
    return
  end
  switch fault
    case "throw"
      error("test:injected", "polishing blocked");
    case "nan"
      solveFn = @(rhs) NaN(size(rhs));
    case "multipliers"
      solveFn = @(rhs) inner(rhs) + [zeros(n, 1); 1e-3*ones(numel(rhs) - n, 1)];
    case "x"
      solveFn = @(rhs) inner(rhs) + [1e-3*ones(n, 1); zeros(numel(rhs) - n, 1)];
  end
end


function solveFn = factorWithShiftedPolish(K, E, nEqualities, n, faults)
  inner = referenceSolve(K, E);
  if size(E, 1) <= nEqualities
    solveFn = inner;
    return
  end
  faults("calls") = faults("calls") + 1; %#ok<NASGU> containers.Map is a handle
  solveFn = @(rhs) inner(rhs) - [1e-3*ones(n, 1); zeros(numel(rhs) - n, 1)];
end


function recordIteration(counter, iterate)
  counter("iter") = iterate.iter; %#ok<NASGU> containers.Map is a handle
end
function solveFn = factorUntilIteration(K, E, counter, lastIteration)
  % Factors normally until the observer has seen lastIteration; every factorization after that (polishing after a
  % stall declared there) fails.
  if counter("iter") >= lastIteration
    error("test:injected", "factorization blocked after iteration %d", lastIteration);
  end
  solveFn = referenceSolve(K, E);
end
function solveFn = referenceSolve(K, E)
  % Independent solve of [K E'; E 0] with a tiny regularization, as a symmetric indefinite factorization.
  n = size(K, 1);
  q = size(E, 1);
  K = (K + K.')/2;
  M = [K + 1e-14*speye(n), E.'; E, -1e-14*speye(q)];
  F = decomposition(M, "ldl", "CheckCondition", false);
  solveFn = @(rhs) F\rhs;
end


%% Iterate, step, and observer hooks
function [x, s, z, y] = poisonOnCall(counter, call, x, s, z, y)
  counter("calls") = counter("calls") + 1;
  if counter("calls") == call
    x(1) = NaN;
  end
end


function [x, s, z, y] = shrinkMultipliersOnCall(counter, call, x, s, z, y)
  counter("calls") = counter("calls") + 1;
  if counter("calls") == call
    z = 1e-12*z;
  end
end


function [x, s, z, y] = shiftXAndShrinkMultipliersOnCall(counter, call, x, s, z, y)
  counter("calls") = counter("calls") + 1;
  if counter("calls") == call
    x = x + 10;
    z = 1e-12*z;
  end
end
function [x, s, z, y] = shiftXOnCall(counter, call, x, s, z, y)
  counter("calls") = counter("calls") + 1;
  if counter("calls") == call
    x = x + 10;
  end
end


function notePhase(phase, state)
  phase("isPhaseOne") = double(state.isPhaseOne);
  phase("phaseOneIterates") = phase("phaseOneIterates") + double(state.isPhaseOne); %#ok<NASGU> handle
end


function alpha = freezeMainSolve(phase, alpha)
  if ~phase("isPhaseOne")
    alpha = 1e-12;
  end
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
