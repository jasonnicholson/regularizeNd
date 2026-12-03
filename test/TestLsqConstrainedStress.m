classdef TestLsqConstrainedStress < matlab.unittest.TestCase
  % Problems pushed along one difficulty at a time, at and beyond the points where lsqlin (default interior-point
  % algorithm) gives wrong answers. Every problem has a known answer (stressedLsqProblem); "accurate" means within
  % max(1e-6, 100 times the error of a backward-stable reference solve given the true active set).
  %
  % Where lsqlin fails (measured with lsqlin in R2026a, 20 problems per setting):
  %   C and d scaled by <= 1e-3: errors 0.4 to 7, exitflag 1.   d scaled by <= 1e-3: errors up to 3e9, exitflag 1;
  %   by >= 1e9: "infeasible" on a feasible problem.   Active constraints with zero multipliers: errors 1e-3.
  %   Inconsistent equalities: iteration limit (exitflag 0) on 10-20% instead of "infeasible".
  % Earlier versions of lsqConstrained failed silently on ill-conditioned C (cond >= 1e3) and on large multipliers
  % (>= 1e6): errors up to 7e6 with exitflag 1. Those cases are here too.

  % Copyright (c) 2016-2026 Jason Nicholson
  % Licensed under the MIT License
  % See LICENSE file in project root

  properties (TestParameter)
    conditioning = {1, 1e2, 1e3, 1e4}
    illConditioning = {1e6, 1e8, 1e10}
    scale = {1e-12, 1e-6, 1e6, 1e12}
    spread = {4, 8, 12}
    distance = {1e-4, 1e-2, 1e2, 1e4, 1e6}
    extremeDistance = {1e8, 1e10}
    zeroFraction = {0.25, 0.5, 1}
    copies = {1, 2, 4}
    duplicates = {1, 3, 10}
    slabWidth = {1e-2, 1e-6, 1e-10, 1e-14}
    infeasibleKind = {"inequalities", "equalities", "boundsAndInequality"}
    margin = {1, 1e-2, 1e-4, 1e-6}
  end

  properties (Constant)
    Seeds = 1:5
  end

  methods (TestMethodSetup)
    function clearHooks(testCase)
      internal.clearRegularizeNdHooks();
      testCase.addTeardown(@internal.clearRegularizeNdHooks);
    end
  end

  methods (Test)
    function accurateAcrossConditioning(testCase, conditioning)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, Cond=conditioning));
    end

    function illConditioningIsAccurateOrExplained(testCase, illConditioning)
      % cond(C) 1e6..1e10 with a large residual: double precision determines x only to about 1e-5..1e2 (the
      % reference error). Exitflag 1 must still mean accurate (spec R2); otherwise exitflag 2 with a condition
      % estimate in the message (R6).
      for seed = 1:10
        p = stressedLsqProblem(seed, Cond=illConditioning);
        [x, exitflag, output] = solveProblem(p);
        label = sprintf("seed %d: exitflag %d, error %.1e (reference %.1e): %s", seed, exitflag, p.errFn(x), ...
          p.oracleErr, output.message);
        if exitflag == 1
          testCase.verifyLessThanOrEqual(p.errFn(x), max(1e-6, 100*p.oracleErr), label);
        else
          testCase.verifyEqual(exitflag, 2, label);
          testCase.verifySubstring(output.message, "condition", label);
        end
      end
    end

    function exactAcrossObjectiveScale(testCase, scale)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, ObjScale=scale), 1e-10);
    end

    function exactAcrossDataScale(testCase, scale)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, DataScale=scale), 1e-10);
    end

    function exactAcrossConstraintRowUnits(testCase, spread)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, RowSpread=spread), 1e-10);
    end

    function exactAcrossVariableUnits(testCase, spread)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, ColSpread=spread), 1e-10);
    end

    function accurateAcrossDistanceToTheSolution(testCase, distance)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, Distance=distance));
    end

    function extremeDistanceIsNeverSilentlyWrong(testCase, extremeDistance)
      % Multipliers 1e8..1e10 times the curvature: rounding in the gradient terms limits the attainable accuracy.
      % The solver may stop short, but must then say so and why; exitflag 1 must still mean accurate.
      for seed = 1:20
        p = stressedLsqProblem(seed, Distance=extremeDistance);
        [x, exitflag, output] = solveProblem(p);
        label = sprintf("seed %d: exitflag %d, error %.1e: %s", seed, exitflag, p.errFn(x), output.message);
        if exitflag == 1
          testCase.verifyLessThanOrEqual(p.errFn(x), max(1e-6, 100*p.oracleErr), label);
        else
          testCase.verifyTrue(ismember(exitflag, [2 -8]), label);
          testCase.verifySubstring(output.message, "Rounding limits the attainable accuracy", label);
        end
      end
    end

    function convergenceInUnitsTooLargeForTheSolutionIsNotReported(testCase)
      % The solution is about 1e-10 of the starting estimate of its size, so the tolerances, met in the starting
      % units, say little about x. An earlier version reported "converged" with errors up to 7e6. Exitflag 1 must
      % mean accurate (R2).
      p = stressedLsqProblem(6, Distance=1e10);
      [x, exitflag, output] = solveProblem(p);
      label = sprintf("exitflag %d, error %.1e (reference %.1e): %s", exitflag, p.errFn(x), p.oracleErr, output.message);
      if exitflag == 1
        testCase.verifyLessThanOrEqual(p.errFn(x), max(1e-6, 100*p.oracleErr), label);
      else
        testCase.verifyTrue(ismember(exitflag, [2 -8]), label);
      end
    end

    function exactWithZeroMultipliersOnActiveConstraints(testCase, zeroFraction)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, ZeroMultiplierFraction=zeroFraction), 1e-10);
    end

    function accurateWithEqualitiesAlsoWrittenAsInequalities(testCase, copies)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, ImpliedCopies=copies), 1e-8);
    end

    function accurateWithDuplicatedActiveRows(testCase, duplicates)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, DuplicateCopies=duplicates));
    end

    function accurateInANarrowFeasibleSlab(testCase, slabWidth)
      verifyAccurate(testCase, @(seed) stressedLsqProblem(seed, SlabWidth=slabWidth));
    end

    function infeasibilityIsProven(testCase, infeasibleKind, margin)
      % Infeasible by margin (relative to unit-norm rows and right-hand sides of order one), far above the
      % ConstraintTolerance of 1e-8: exitflag -2, with the size of the least violation in the message.
      for seed = testCase.Seeds
        p = infeasibleProblem(infeasibleKind, margin, seed);
        [~, exitflag, output] = solveProblem(p);
        testCase.verifyEqual(exitflag, -2, sprintf("seed %d: %s", seed, output.message));
        testCase.verifySubstring(output.message, "least weighted violation achievable is at least");
      end
    end

    function infeasibilityWithinTheToleranceIsFeasible(testCase, infeasibleKind)
      % Infeasible by 1e-12, far inside ConstraintTolerance: a point satisfying every row to within the tolerance
      % exists, so this is a feasible problem and must converge.
      for seed = testCase.Seeds
        p = infeasibleProblem(infeasibleKind, 1e-12, seed);
        [~, exitflag, output] = solveProblem(p);
        testCase.verifyEqual(exitflag, 1, sprintf("seed %d: %s", seed, output.message));
        testCase.verifyLessThanOrEqual(output.constrviolation, 1e-8*(1 + max(abs([p.b; p.beq]))));
      end
    end

    function infeasibilityAtTheToleranceIsDecidedOrExplained(testCase)
      % Infeasible by 2e-8, at the ConstraintTolerance: either answer can be right (exitflag 2 is "feasible to
      % within the tolerance, accuracy limited"), but an undecided result must say what the least-violation
      % (phase 1) solve found.
      for seed = 1:20
        p = infeasibleProblem("inequalities", 1e-8, seed);
        [~, exitflag, output] = solveProblem(p);
        label = sprintf("seed %d: exitflag %d: %s", seed, exitflag, output.message);
        testCase.verifyTrue(ismember(exitflag, [1 2 -2 -8]), label);
        if exitflag == -8
          testCase.verifySubstring(lower(output.message), "phase 1", label);
        end
      end
    end
  end
end


function verifyAccurate(testCase, makeProblem, limit)
  % With limit: exitflag 1 and an error (natural units) within limit, for every seed.
  % Without: the spec's R2/R3 with its per-variable error: exitflag 1 is required when the reference error is at
  % most 1e-8 (well conditioned), and then, or whenever exitflag is 1, the error must be within max(1e-6, 100 times
  % the reference's); otherwise exitflag 2 with a message.
  for seed = testCase.Seeds
    p = makeProblem(seed);
    [x, exitflag, output] = solveProblem(p);
    if nargin < 3
      err = p.contractErrFn(x);
      reference = p.oracleContractErr;
      label = sprintf("seed %d: exitflag %d, per-variable error %.1e (reference %.1e): %s", seed, exitflag, err, ...
        reference, output.message);
      if reference <= 1e-8 || exitflag == 1
        testCase.verifyEqual(exitflag, 1, label);
        testCase.verifyLessThanOrEqual(err, max(1e-6, 100*reference), label);
      else
        testCase.verifyEqual(exitflag, 2, label);
        testCase.verifyGreaterThan(strlength(string(output.message)), 20, label);
      end
    else
      label = sprintf("seed %d: exitflag %d, error %.1e (reference %.1e): %s", seed, exitflag, p.errFn(x), ...
        p.oracleErr, output.message);
      testCase.verifyEqual(exitflag, 1, label);
      testCase.verifyLessThanOrEqual(p.errFn(x), limit, label);
    end
  end
end


function [x, exitflag, output] = solveProblem(p)
  [x, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
end


function p = infeasibleProblem(kind, margin, seed)
  % 20 variables, a random least squares objective, harmless feasible rows, and constraints that are infeasible
  % by about margin:
  %   "inequalities"         a'x <= -margin and a'x >= margin (unit-norm a)
  %   "equalities"           a'x = 1 and a'x = 1 + margin
  %   "boundsAndInequality"  x <= 1 and sum(x) >= n*(1 + margin)
  rng(seed, "twister");
  n = 20;
  p = struct("C", sparse(randn(40, n)), "d", randn(40, 1), "A", sparse(0, n), "b", zeros(0, 1), ...
    "Aeq", sparse(0, n), "beq", zeros(0, 1), "lb", [], "ub", []);
  a = randn(1, n); a = a/norm(a);
  other = randn(5, n); other = other./vecnorm(other, 2, 2);
  bOther = other*randn(n, 1) + 1;
  switch kind
    case "inequalities"
      p.A = sparse([a; -a; other]); p.b = [-margin; -margin; bOther];
    case "equalities"
      p.Aeq = sparse([a; a]); p.beq = [1; 1 + margin]; p.A = sparse(other); p.b = bOther;
    case "boundsAndInequality"
      p.ub = ones(n, 1); p.A = sparse(-ones(1, n)/sqrt(n)); p.b = -n*(1 + margin)/sqrt(n);
  end
end
