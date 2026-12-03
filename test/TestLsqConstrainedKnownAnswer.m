classdef TestLsqConstrainedKnownAnswer < matlab.unittest.TestCase
  % Tests lsqConstrained against problems whose exact solution is known by construction (knownAnswerLsqProblem).
  % No other solver is used as a reference. Each test runs many random seeds and reports every failing seed.

  properties (Constant)
    Seeds = 1:25;
    Tight = lsqConstrainedOptions("OptimalityTolerance", 1e-10, "ConstraintTolerance", 1e-10);
  end

  properties (TestParameter)
    variant = {"strict", "degenerate", "duplicateRows", "impliedEquality", "badlyScaled", "rankDeficientC", ...
      "fixedVariables", "infiniteRows"};
    % Changes of units that must not change the answer (other than by the change of units itself)
    transformation = {"scaleCd1e-6", "scaleCd1e-3", "scaleCd1e3", "scaleCd1e6", "scaleColumns", "scaleRows"};
    dataScale = {1e-6, 1e-3, 1e3, 1e6};
  end

  methods (TestMethodSetup)
    function clearHooks(testCase)
      internal.clearRegularizeNdHooks();
      testCase.addTeardown(@internal.clearRegularizeNdHooks);
    end
  end

  methods (Test)
    function tightToleranceRecoversKnownSolution(testCase, variant)
      failures = strings(0,1);
      for seed = testCase.Seeds
        p = knownAnswerLsqProblem(variant, seed);
        [x, resnorm, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, ...
          [], testCase.Tight);
        failures = [failures; checkSolution(p, x, resnorm, lambda, exitflag, output, [1 2], ...
          accuracy(variant, "tight"), seed)]; %#ok<AGROW>
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function defaultToleranceConverges(testCase, variant)
      failures = strings(0,1);
      for seed = testCase.Seeds
        p = knownAnswerLsqProblem(variant, seed);
        [x, resnorm, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        failures = [failures; checkSolution(p, x, resnorm, lambda, exitflag, output, 1, ...
          accuracy(variant, "default"), seed)]; %#ok<AGROW>
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function largerProblemsRecoverKnownSolution(testCase)
      failures = strings(0,1);
      for name = ["strict", "degenerate", "impliedEquality", "fixedVariables", "infiniteRows"]
        for seed = 1:2
          p = knownAnswerLsqProblem(name, seed, 300);
          [x, resnorm, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, ...
            [], testCase.Tight);
          failures = [failures; name + ": " + checkSolution(p, x, resnorm, lambda, exitflag, output, [1 2], ...
            accuracy(name, "tight"), seed)]; %#ok<AGROW>
        end
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function answerIsInvariantToScaling(testCase, variant, transformation)
      % The solve is documented to be invariant to scaling C and d together, to the units of each variable (column
      % scaling of C with A, Aeq, and the bounds transformed consistently), and to scaling the rows of A and Aeq.
      % The transformed problem has the transformed known solution, and it must be found to the same accuracy.
      failures = strings(0,1);
      for seed = 1:8
        p = transformProblem(knownAnswerLsqProblem(variant, seed), transformation, seed);
        [x, resnorm, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        failures = [failures; checkSolution(p, x, resnorm, lambda, exitflag, output, 1, ...
          accuracy(variant, "default"), seed)]; %#ok<AGROW>
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function iterationCountIsInvariantToScaling(testCase, variant)
      % Stronger than accuracy: the scaled problem the solver iterates on is the same, so the iteration count is.
      failures = strings(0,1);
      for seed = 1:5
        p = knownAnswerLsqProblem(variant, seed);
        [~, ~, ~, ~, reference] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        for name = ["scaleCd1e-6", "scaleCd1e6", "scaleColumns", "scaleRows"]
          q = transformProblem(p, name, seed);
          [~, ~, ~, ~, output] = lsqConstrained(q.C, q.d, q.A, q.b, q.Aeq, q.beq, q.lb, q.ub);
          if abs(output.iterations - reference.iterations) > 1
            failures(end+1,1) = sprintf("seed %d %s: %d iterations, unscaled problem took %d", seed, name, ...
              output.iterations, reference.iterations); %#ok<AGROW>
          end
        end
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function monotonicFitScalesWithTheData(testCase, dataScale)
      % regularizeNd use case: scaling y by k must scale the fitted grid by k and nothing else.
      [C, y, A, b] = monotonicGridProblem();
      d = @(k) [k*y; zeros(size(C,1) - numel(y), 1)];
      for bounds = ["none", "nonnegative"]
        lb = [];
        if bounds == "nonnegative"
          lb = 0;
        end
        [xReference, ~, ~, flagReference] = lsqConstrained(C, d(1), A, b, [], [], lb, []);
        [x, ~, ~, exitflag, output] = lsqConstrained(C, d(dataScale), A, b, [], [], lb, []);

        testCase.verifyEqual(flagReference, 1);
        testCase.verifyEqual(exitflag, 1, output.message);
        testCase.verifyEqual(x, dataScale*xReference, "AbsTol", 1e-10*dataScale*norm(xReference, Inf), ...
          "bounds: " + bounds);
        testCase.verifyLessThanOrEqual(max(A*x - b), 1e-12*dataScale);
      end
    end

    function detectsConstructedInfeasibility(testCase)
      failures = strings(0,1);
      for seed = testCase.Seeds
        p = knownAnswerLsqProblem("infeasible", seed);
        % The construction must really be infeasible: verify the Farkas certificate directly.
        cert = p.certificate;
        ray = norm(p.A.'*cert.ineqlin + p.Aeq.'*cert.eqlin, Inf);
        value = p.b.'*cert.ineqlin + p.beq.'*cert.eqlin;
        testCase.assertLessThan(ray, 1e-10);
        testCase.assertLessThan(value, -0.5);
        testCase.assertGreaterThanOrEqual(cert.ineqlin, 0);

        [x, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        if exitflag ~= -2
          failures(end+1,1) = sprintf("seed %d: exitflag %d (%s)", seed, exitflag, output.message); %#ok<AGROW>
        elseif ~all(isfinite(x)) || ~(output.constrviolation > 0)
          % Infeasibility found by the solve (not evident from the data): x is the best iterate, which violates.
          failures(end+1,1) = sprintf("seed %d: x finite %d, constrviolation %g", seed, all(isfinite(x)), ...
            output.constrviolation); %#ok<AGROW>
        end
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function infeasibilityIsInvariantToScaling(testCase, transformation)
      failures = strings(0,1);
      for seed = 1:8
        p = transformProblem(knownAnswerLsqProblem("infeasible", seed), transformation, seed);
        [~, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        if exitflag ~= -2
          failures(end+1,1) = sprintf("seed %d: exitflag %d (%s)", seed, exitflag, output.message); %#ok<AGROW>
        end
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function polishedSolutionsAreExactKktPoints(testCase, variant)
      % Whatever the tolerances, a solution reported as polished must be a KKT point to rounding error: feasible,
      % stationary, nonnegative multipliers, exact complementarity. A wrong active-set guess must be rejected.
      failures = strings(0,1);
      nPolishedAtDefault = 0;
      for tol = [1e-1, 1e-2, 1e-4, 1e-8]
        for seed = 1:10
          p = knownAnswerLsqProblem(variant, seed);
          [x, ~, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], ...
            lsqConstrainedOptions("OptimalityTolerance", tol, "ConstraintTolerance", tol));
          if exitflag ~= 1
            failures(end+1,1) = sprintf("tol %g seed %d: exitflag %d (%s)", tol, seed, exitflag, output.message); %#ok<AGROW>
            continue
          end
          if ~contains(output.message, "polished")
            continue
          end
          nPolishedAtDefault = nPolishedAtDefault + (tol == 1e-8);
          kkt = lsqKktResiduals(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, x, lambda);
          % Loose tolerances may accept a polished point that is only that accurate, never worse.
          limit = max(1e-9, 10*tol*(tol > 1e-8));
          multipliers = [lambda.ineqlin; lambda.lower; lambda.upper];
          if any(multipliers < 0)
            failures(end+1,1) = sprintf("tol %g seed %d: polished multiplier %.3e is negative", tol, seed, ...
              min(multipliers)); %#ok<AGROW>
          end
          if kkt.max > limit || kkt.complementarity > 1e-12 || kkt.absent > 0
            failures(end+1,1) = sprintf("tol %g seed %d: KKT %.1e > %.1e (stat %.1e, primal %.1e, sign %.1e, " + ...
              "compl %.1e, absent %.1e)", tol, seed, kkt.max, limit, kkt.stationarity, kkt.primal, ...
              kkt.dualSign, kkt.complementarity, kkt.absent); %#ok<AGROW>
          end
        end
      end
      testCase.verifyEmpty(failures, join(failures, newline));
      if ismember(variant, ["strict", "badlyScaled", "fixedVariables", "infiniteRows"])
        % At loose tolerances the iterations can stop before the active set is clear, and a wrong guess is
        % rejected; at the default tolerance the active set of a nondegenerate problem is clear.
        testCase.verifyEqual(nPolishedAtDefault, 10, "Polishing should succeed on nondegenerate problems.");
      end
    end

    function inactiveMultipliersAreExactlyZeroAfterPolishing(testCase)
      for seed = 1:5
        p = knownAnswerLsqProblem("strict", seed);
        [~, ~, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        star = p.lambdaStar;
        testCase.verifyEqual(exitflag, 1);
        testCase.verifySubstring(output.message, "solution polished");
        testCase.verifyEqual(lambda.ineqlin(star.ineqlin == 0), zeros(nnz(star.ineqlin == 0), 1));
        testCase.verifyEqual(lambda.lower(star.lower == 0), zeros(nnz(star.lower == 0), 1));
        testCase.verifyEqual(lambda.upper(star.upper == 0), zeros(nnz(star.upper == 0), 1));
        testCase.verifyGreaterThan(lambda.ineqlin(star.ineqlin > 0), 0);
      end
    end

    function generatorSatisfiesKktExactly(testCase, variant)
      % Guards the test oracle itself, for every seed the other tests use: the constructed solution must satisfy
      % KKT to rounding error, and the uniqueness properties the tests rely on must really hold.
      for seed = testCase.Seeds
        p = knownAnswerLsqProblem(variant, seed);
        label = sprintf("%s seed %d", variant, seed);
        r = lsqKktResiduals(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, p.xStar, p.lambdaStar);
        testCase.verifyLessThan(r.max, 1e-11, label);

        n = numel(p.xStar);
        I = speye(n);
        star = p.lambdaStar;
        % x is unique iff no direction keeps C*x and every constraint with a positive multiplier unchanged.
        strictlyActive = [p.A(star.ineqlin > 0, :); p.Aeq; I(star.lower > 0 | star.upper > 0, :)];
        xIsUnique = rank(full([p.C; strictlyActive])) == n;
        testCase.verifyEqual(xIsUnique, p.uniqueX, label + ": uniqueX claim");

        rowNorm = sqrt(full(sum(p.A.^2, 2)));
        slack = (p.b - p.A*p.xStar)./rowNorm;
        isActive = abs(slack) <= 1e-9;
        if p.uniqueLambda
          % Multipliers are unique when the active constraints are linearly independent.
          active = [p.A(isActive, :); p.Aeq; I(p.xStar == p.lb | p.xStar == p.ub, :)];
          active = active./vecnorm(full(active), 2, 2);
          testCase.verifyGreaterThan(min(svd(full(active))), 3e-5, label + ": active constraints independent");
        end
        % Every other row is strictly inactive, so the active set is exactly the one the generator chose.
        testCase.verifyGreaterThan(slack(~isActive), 1e-3, label + ": inactive rows strictly inactive");
        testCase.verifyEqual(star.ineqlin(~isActive), zeros(nnz(~isActive), 1), label);
      end
    end

    function generatedVariantsHaveTheirSpecialStructure(testCase)
      for seed = 1:5
        p = knownAnswerLsqProblem("fixedVariables", seed);
        fixed = p.lb == p.ub;
        testCase.verifyGreaterThanOrEqual(nnz(fixed), 2);
        testCase.verifyEqual(p.xStar(fixed), p.lb(fixed));
        testCase.verifyGreaterThan(abs(p.lambdaStar.lower(fixed) - p.lambdaStar.upper(fixed)), 0.4);

        p = knownAnswerLsqProblem("infiniteRows", seed);
        infinite = find(p.b == Inf);
        testCase.verifyGreaterThanOrEqual(numel(infinite), 2);
        testCase.verifyEqual(infinite(1), 1, "A b = Inf row must come before the active rows.");
        testCase.verifyTrue(any(p.lambdaStar.ineqlin(infinite(2)+1:end) > 0), "Active rows must follow b = Inf rows.");
        testCase.verifyEqual(p.lambdaStar.ineqlin(infinite), zeros(numel(infinite), 1));
      end
    end
  end
end


function tol = accuracy(variant, level)
  % Explicit accuracy required of each check. Polished solutions are KKT points to rounding error; the two
  % variants that cannot be polished (no strict interior, or a singular C'*C) are held to the requested tolerance.
  % Measured worst cases over the seeds are at least 100 times smaller than these limits.
  tol = struct("kkt", 1e-9, "resnorm", 1e-10, "Cx", 1e-9, "x", 1e-8, "lambda", 1e-5);
  if variant == "badlyScaled"
    tol.x = 1e-7;
  elseif variant == "impliedEquality" && level == "default"
    tol = struct("kkt", 1e-7, "resnorm", 1e-6, "Cx", 1e-5, "x", 1e-3, "lambda", NaN);
  elseif variant == "impliedEquality"
    tol = struct("kkt", 1e-7, "resnorm", 1e-8, "Cx", 1e-7, "x", 1e-5, "lambda", NaN);
  elseif variant == "rankDeficientC" && level == "default"
    tol = struct("kkt", 1e-7, "resnorm", 1e-4, "Cx", 1e-4, "x", NaN, "lambda", NaN);
  elseif variant == "rankDeficientC"
    tol = struct("kkt", 1e-7, "resnorm", 1e-5, "Cx", 1e-6, "x", NaN, "lambda", NaN);
  end
end


function failures = checkSolution(p, x, resnorm, lambda, exitflag, output, allowedFlags, tol, seed)
  failures = strings(0,1);
  fail = @(msg) sprintf("seed %d: %s", seed, msg);

  if ~ismember(exitflag, allowedFlags)
    failures(end+1,1) = fail(sprintf("exitflag %d (%s)", exitflag, output.message));
    return
  end

  kkt = lsqKktResiduals(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, x, lambda);
  if ~(kkt.max <= tol.kkt)
    failures(end+1,1) = fail(sprintf("KKT residual %.1e (stat %.1e, primal %.1e, sign %.1e, compl %.1e, absent %.1e)", ...
      kkt.max, kkt.stationarity, kkt.primal, kkt.dualSign, kkt.complementarity, kkt.absent));
  end

  % The solver's own measures must agree with independent ones computed from the original data.
  finite = isfinite(p.b);
  violation = full(max([0; p.A(finite,:)*x - p.b(finite); abs(p.Aeq*x - p.beq); p.lb - x; x - p.ub]));
  if abs(output.constrviolation - violation) > 1e-12*(1 + violation)
    failures(end+1,1) = fail(sprintf("output.constrviolation %.3e, independent value %.3e", ...
      output.constrviolation, violation));
  end
  gradient = full(p.C.'*(p.C*x - p.d) + p.A.'*lambda.ineqlin + p.Aeq.'*lambda.eqlin - lambda.lower + lambda.upper);
  if abs(output.firstorderopt - norm(gradient, Inf)) > 1e-9*norm(p.C.'*p.d, Inf)
    failures(end+1,1) = fail(sprintf("output.firstorderopt %.3e, independent value %.3e", ...
      output.firstorderopt, norm(gradient, Inf)));
  end

  % resnorm and C*x are unique even when x is not
  if ~(abs(resnorm - p.resnormStar) <= tol.resnorm*p.resnormStar)
    failures(end+1,1) = fail(sprintf("resnorm %.15g, expected %.15g", resnorm, p.resnormStar));
  end
  CxStar = p.C*p.xStar;
  errCx = norm(p.C*x - CxStar)/norm(CxStar);
  if ~(errCx <= tol.Cx)
    failures(end+1,1) = fail(sprintf("relative C*x error %.1e", errCx));
  end

  if p.uniqueX
    % Each element relative to its own size (floored), so small variables are checked too.
    errX = max(abs(x - p.xStar)./max(abs(p.xStar), 1e-3*norm(p.xStar, Inf)));
    if ~(errX <= tol.x)
      failures(end+1,1) = fail(sprintf("relative x error %.1e", errX));
    end
  end

  if p.uniqueLambda
    % Inequality and equality multipliers are compared in the units of their rows scaled to unit norm, so the
    % multipliers of small rows (which are large) do not hide errors in the others.
    rowNormA = sqrt(full(sum(p.A.^2, 2)));
    rowNormAeq = sqrt(full(sum(p.Aeq.^2, 2)));
    star = p.lambdaStar;
    got = [lambda.ineqlin.*rowNormA; lambda.eqlin.*rowNormAeq; lambda.lower; lambda.upper];
    expected = [star.ineqlin.*rowNormA; star.eqlin.*rowNormAeq; star.lower; star.upper];
    errL = norm(got - expected, Inf)/norm(expected, Inf);
    if ~(errL <= tol.lambda)
      failures(end+1,1) = fail(sprintf("relative lambda error %.1e", errL));
    end
  end
end


function p = transformProblem(p, transformation, seed)
  % Applies a change of units and transforms the known solution with it.
  n = size(p.C, 2);
  star = p.lambdaStar;
  rng(1000 + seed, "twister");
  if startsWith(transformation, "scaleCd")
    % min ||k*C*x - k*d||: same x, objective and multipliers times k^2.
    k = str2double(extractAfter(transformation, "scaleCd"));
    p.C = k*p.C;
    p.d = k*p.d;
    p.resnormStar = k^2*p.resnormStar;
    if p.feasible
      for name = ["ineqlin", "eqlin", "lower", "upper"]
        star.(name) = k^2*star.(name);
      end
    end
  elseif transformation == "scaleColumns"
    % New variables xNew = x./scale: columns of C, A, Aeq times scale, bounds divided by scale. Bound multipliers
    % are per unit of xNew, so they are multiplied by scale.
    scale = 10.^(6*rand(n, 1) - 3);
    S = spdiags(scale, 0, n, n);
    p.C = p.C*S;
    p.A = p.A*S;
    p.Aeq = p.Aeq*S;
    p.lb = p.lb./scale;
    p.ub = p.ub./scale;
    if p.feasible
      p.xStar = p.xStar./scale;
      star.lower = star.lower.*scale;
      star.upper = star.upper.*scale;
    end
  elseif transformation == "scaleRows"
    % Each constraint row and its right-hand side times a positive factor: multipliers divided by it.
    scaleA = 10.^(6*rand(size(p.A, 1), 1) - 3);
    scaleAeq = 10.^(6*rand(size(p.Aeq, 1), 1) - 3);
    p.A = spdiags(scaleA, 0, numel(scaleA), numel(scaleA))*p.A;
    p.b = scaleA.*p.b;
    p.Aeq = spdiags(scaleAeq, 0, numel(scaleAeq), numel(scaleAeq))*p.Aeq;
    p.beq = scaleAeq.*p.beq;
    if p.feasible
      star.ineqlin = star.ineqlin./scaleA;
      star.eqlin = star.eqlin./scaleAeq;
    end
  else
    error("test:unknownTransformation", "Unknown transformation %s.", transformation);
  end
  p.lambdaStar = star;
end


function [C, y, A, b] = monotonicGridProblem()
  % regularizeNd fit of non-monotonic data on a 2-D grid with a monotonic constraint along dimension 1.
  rng(20, "twister");
  x = rand(400, 2);
  y = sin(3*x(:,1)) + 0.5*x(:,2) + 0.05*randn(400, 1);
  xGrid = {linspace(0, 1, 15), linspace(0, 1, 12)};
  [Cfidelity, Lreg] = regularizeNdMatrices(x, xGrid, 1e-3, "linear");
  C = vertcat(Cfidelity, Lreg{:});
  [A, b] = monotonicConstraint(xGrid, 1);
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
