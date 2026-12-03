classdef TestLsqConstrained < matlab.unittest.TestCase
  % Tests for lsqConstrained. Comparisons against lsqlin run only when the Optimization Toolbox is available.

  properties (TestParameter)
    constraintSet = {"bounds", "inequality", "equality", "inequalityAndEquality", "all", "fixedVariables", ...
      "infiniteRowsAndBounds"};
    seed = {1, 2, 3};
    dataSize = {1, 1e3, 1e-3};
    width = {1e-2, 1e-6, 1e-10, 0};
    objectiveScale = {1e-8, 1e-6, 1e-3, 1e3, 1e4, 1e8};
    distance = {2, 10, 30, 1e3, 1e6};
  end

  methods (TestMethodSetup)
    function clearHooks(testCase)
      % Hooks are global state; a test class that failed mid-test elsewhere must not affect these tests.
      internal.clearRegularizeNdHooks();
      testCase.addTeardown(@internal.clearRegularizeNdHooks);
    end
  end

  methods (Test)
    %% Comparisons against lsqlin
    function matchesLsqlin(testCase, constraintSet, seed)
      testCase.assumeTrue(hasLsqlin(), "Optimization Toolbox not available.");
      p = randomProblem(constraintSet, seed);

      opts = optimset("Display", "off", "TolFun", 1e-12, "TolCon", 1e-12); % lsqlin takes optimset settings
      [xRef, resnormRef, ~, flagRef, ~, lambdaRef] = lsqlin(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], opts);
      testCase.assumeEqual(flagRef, 1, "lsqlin did not converge on this problem.");

      % Tight tolerances: exitflag 2 (stopped at numerical precision) is acceptable here.
      tight = lsqConstrainedOptions("OptimalityTolerance", 1e-12, "ConstraintTolerance", 1e-12);
      [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], tight);

      % The limits below are set by the accuracy of the reference: lsqlin's interior-point solution agrees
      % with the exact one to roughly 1e-9 in x and 1e-8 in the multipliers on these problems. lsqConstrained's
      % own accuracy is tested much more tightly against known answers in TestLsqConstrainedKnownAnswer.
      testCase.verifyTrue(ismember(exitflag, [1 2]), output.message);
      testCase.verifyEqual(x, xRef, "AbsTol", 1e-6);
      testCase.verifyEqual(resnorm, resnormRef, "RelTol", 1e-8);
      testCase.verifyEqual(residual, p.C*x - p.d, "AbsTol", 1e-12);
      testCase.verifyLessThanOrEqual(output.constrviolation, 1e-10);
      testCase.verifyEqual(lambda.ineqlin, lambdaRef.ineqlin, "AbsTol", 1e-5);
      testCase.verifyEqual(lambda.eqlin, lambdaRef.eqlin, "AbsTol", 1e-5);
      % For fixed variables (lb == ub) only lower - upper is unique, and lsqlin's split is inconsistent.
      testCase.verifyEqual(lambda.lower - lambda.upper, lambdaRef.lower - lambdaRef.upper, "AbsTol", 1e-5);
      n = size(p.C, 2);
      isFixed = false(n, 1);
      if ~isempty(p.lb)
        isFixed = p.lb == p.ub;
      end
      testCase.verifySize(lambda.lower, [n 1]);
      testCase.verifySize(lambda.upper, [n 1]);
      testCase.verifyEqual(lambda.lower(~isFixed), lambdaRef.lower(~isFixed), "AbsTol", 1e-5);
      testCase.verifyEqual(lambda.upper(~isFixed), lambdaRef.upper(~isFixed), "AbsTol", 1e-5);

      % Default tolerances (1e-8) must converge cleanly.
      [xDefault, ~, ~, exitflagDefault, outputDefault] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
      testCase.verifyEqual(exitflagDefault, 1, outputDefault.message);
      testCase.verifyEqual(xDefault, xRef, "AbsTol", 1e-6);
    end

    function matchesLsqlinOnMonotonicRegularizeNdProblem(testCase)
      testCase.assumeTrue(hasLsqlin(), "Optimization Toolbox not available.");
      [C, d, A, b, xGrid] = monotonicGridProblem();
      lb = 0;
      ub = Inf;

      opts = optimset("Display", "off", "TolFun", 1e-12, "TolCon", 1e-12); % lsqlin takes optimset settings
      [xRef, resnormRef] = lsqlin(C, d, A, b, [], [], zeros(size(C,2),1), [], [], opts);
      [x, resnorm, ~, exitflag, output] = lsqConstrained(C, d, A, b, [], [], lb, ub);

      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(resnorm, resnormRef, "RelTol", 1e-7);
      testCase.verifyEqual(x, xRef, "AbsTol", 1e-5*max(abs(xRef)));
      testCase.verifyLessThanOrEqual(max(A*x - b), 1e-8);
      testCase.verifySize(reshape(x, cellfun(@numel, xGrid)), cellfun(@numel, xGrid));
    end

    %% Problems with known answers (no toolbox needed)
    function unconstrainedMatchesBackslash(testCase)
      rng(10);
      C = sprandn(50, 20, 0.3) + speye(50, 20);
      d = randn(50, 1);

      [x, ~, ~, exitflag] = lsqConstrained(C, d);

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, C\d, "AbsTol", 1e-10);
    end

    function boxProjection(testCase)
      d = [-2; -0.5; 0; 0.7; 3];
      lb = -1;
      ub = 1;

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(speye(5), d, [], [], [], [], lb, ub);

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, min(max(d, lb), ub), "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.lower, max(lb - d, 0), "AbsTol", 1e-7);
      testCase.verifyEqual(lambda.upper, max(d - ub, 0), "AbsTol", 1e-7);
    end

    function projectionOntoHyperplane(testCase)
      d = [0.3; -1.2; 2.5; 0.1];
      n = numel(d);
      Aeq = ones(1, n);
      beq = 1;

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(eye(n), d, [], [], Aeq, beq);

      shift = (sum(d) - beq)/n;
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, d - shift, "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.eqlin, shift, "AbsTol", 1e-10);
    end

    function projectionOntoHalfspace(testCase)
      d = [2; 2];
      A = [1, 1];
      b = 1;

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(eye(2), d, A, b);

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.ineqlin, 1.5, "AbsTol", 1e-7);
    end

    function kktConditionsHoldOnMonotonicProblem(testCase)
      [C, d, A, b] = monotonicGridProblem();
      n = size(C, 2);
      Aeq = sparse(1, 1, 1, 1, n);
      beq = 0.5;
      lb = zeros(n, 1);
      ub = 10*ones(n, 1);

      [x, ~, residual, exitflag, ~, lambda] = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub);

      testCase.verifyEqual(exitflag, 1);
      stationarity = C.'*residual + A.'*lambda.ineqlin + Aeq.'*lambda.eqlin - lambda.lower + lambda.upper;
      testCase.verifyLessThanOrEqual(norm(stationarity, Inf), 1e-6*(1 + norm(C.'*d, Inf)));
      testCase.verifyGreaterThanOrEqual(min([lambda.ineqlin; lambda.lower; lambda.upper]), 0);
      testCase.verifyLessThanOrEqual(max(abs(lambda.ineqlin.*(A*x - b))), 1e-6);
      testCase.verifyEqual(x(1), 0.5, "AbsTol", 1e-8);
      testCase.verifyLessThanOrEqual(max(A*x - b), 1e-8);
      testCase.verifyGreaterThanOrEqual(min(x), -1e-8);
    end

    function denseInputsWork(testCase)
      rng(11);
      C = randn(30, 8);
      d = randn(30, 1);
      A = randn(3, 8);
      b = rand(3, 1);

      [x, ~, ~, exitflag] = lsqConstrained(C, d, A, b, [], [], -ones(8,1), ones(8,1));

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyLessThanOrEqual(max(A*x - b), 1e-8);
      testCase.verifyLessThanOrEqual(max(abs(x)), 1 + 1e-8);
    end

    function allVariablesFixed(testCase)
      C = eye(3);
      d = [1; 2; 3];
      lb = [0; 1; 2];

      [x, resnorm, ~, exitflag, ~, lambda] = lsqConstrained(C, d, [], [], [], [], lb, lb);

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, lb);
      testCase.verifyEqual(resnorm, 3, "AbsTol", 1e-12);
      testCase.verifyEqual(lambda.lower - lambda.upper, lb - d, "AbsTol", 1e-12);
      testCase.verifyGreaterThanOrEqual([lambda.lower; lambda.upper], 0);
    end

    %% Infeasible problems
    function infeasibleBounds(testCase)
      [x, ~, ~, exitflag] = lsqConstrained(eye(2), [1; 1], [], [], [], [], [0; 2], [1; 1]);
      testCase.verifyEqual(exitflag, -2);
      testCase.verifyTrue(all(isnan(x)));
    end

    function infeasibleInequalities(testCase)
      A = [1, 0; -1, 0];
      b = [-1; -1]; % x1 <= -1 and x1 >= 1
      [~, ~, ~, exitflag] = lsqConstrained(eye(2), [0; 0], A, b);
      testCase.verifyEqual(exitflag, -2);
    end

    function inconsistentEqualities(testCase)
      Aeq = [1, 1, 0; 1, 1, 0];
      beq = [1; 2];
      [~, ~, ~, exitflag] = lsqConstrained(eye(3), zeros(3,1), [], [], Aeq, beq);
      testCase.verifyEqual(exitflag, -2);
    end

    function inconsistentEqualitiesWithAnInequalityNeedFactorizationEscalation(testCase)
      % Regression: the phase-1 problem here has a direction with no curvature and no constraints (everything
      % involves only x1 + x2), so its KKT matrix is singular. Without the regularization escalation in
      % factorKkt, phase 1 fails with a non-finite direction and the result is -8 instead of -2.
      C = [1 2; 3 4; 5 7];
      d = [1; 2; 4];
      [~, ~, ~, exitflag, output] = lsqConstrained(C, d, [1 1], 1, [1 1; 1 1], [1; 2]);
      testCase.verifyEqual(exitflag, -2, output.message);
      testCase.verifySubstring(output.message, "infeasible");
    end

    function equalityConflictsWithBounds(testCase)
      Aeq = [1, 1];
      beq = 5;
      [~, ~, ~, exitflag] = lsqConstrained(eye(2), [0; 0], [], [], Aeq, beq, [0; 0], [1; 1]);
      testCase.verifyEqual(exitflag, -2);
    end

    function zeroRowWithNegativeRightHandSide(testCase)
      [~, ~, ~, exitflag] = lsqConstrained(eye(2), [0; 0], [0, 0], -1);
      testCase.verifyEqual(exitflag, -2);
    end

    %% Interface
    function problemStructAndOptions(testCase)
      p = randomProblem("all", 4);
      problem = struct("C", p.C, "d", p.d, "Aineq", p.A, "bineq", p.b, "Aeq", p.Aeq, "beq", p.beq, ...
        "lb", p.lb, "ub", p.ub, "x0", [], "solver", "lsqlin", ...
        "options", lsqConstrainedOptions(Display="off", MaxIterations=100));

      xStruct = lsqConstrained(problem);
      xArgs = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, zeros(size(p.C,2),1), lsqConstrainedOptions("Display", "none"));

      testCase.verifyEqual(xStruct, xArgs, "AbsTol", 1e-12);
    end

    function maxIterationsReturnsZeroFlag(testCase)
      p = randomProblem("all", 5);
      [~, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], ...
        lsqConstrainedOptions("MaxIterations", 2));
      testCase.verifyEqual(exitflag, 0);
      testCase.verifyEqual(output.iterations, 2);
    end

    function displayIterPrints(testCase)
      out = evalc("lsqConstrained(eye(2), [2; 2], [1 1], 1, [], [], [], [], [], lsqConstrainedOptions(""Display"", ""iter""))");
      testCase.verifySubstring(out, "Primal inf");
      testCase.verifySubstring(out, "Converged");
    end

    function validatesInputs(testCase)
      testCase.verifyError(@() lsqConstrained(eye(2)), "lsqConstrained:notEnoughInputs");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2; 3]), "lsqConstrained:sizeMismatch");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], ones(1,3), 1), "lsqConstrained:sizeMismatch");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [0 0 0]), "lsqConstrained:sizeMismatch");
      testCase.verifyError(@() lsqConstrained(eye(2), [NaN; 2]), "lsqConstrained:nonFiniteData");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [], [], [], lsqConstrainedOptions("Display", "loud")), ...
        "lsqConstrained:invalidOptions");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [1 1], [1; 2]), "lsqConstrained:sizeMismatch");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [], [], [], 5), ...
        "lsqConstrained:invalidOptions");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [], [], [], ...
        lsqConstrainedOptions("OptimalityTolerance", 0)), "lsqConstrained:invalidOptions");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [], [], [], ...
        lsqConstrainedOptions("ConstraintTolerance", NaN)), "lsqConstrained:invalidOptions");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [], [], [], ...
        lsqConstrainedOptions("MaxIterations", -1)), "lsqConstrained:invalidOptions");
      testCase.verifyError(@() lsqConstrained(eye(2), [1; 2], [], [], [], [], [], [], [], ...
        lsqConstrainedOptions("MaxIterations", 2.5)), "lsqConstrained:invalidOptions");
      testCase.verifyError(@() lsqConstrained(zeros(0,2), zeros(0,1)), "lsqConstrained:invalidC");
    end

    function smallVariableIsAccurateInItsOwnUnits(testCase)
      % One variable is 3e-3 of the others and its column of C is 1e-4 of theirs, so in the column-scaled units of
      % the solve it is 1e-7 of the others. Exitflag 1 promises RelTol of its own size (not of the largest
      % variable's), and must not be refused because the other variables' errors are larger in those units
      % (measured: a floor taken from them was 1e4 times this variable's error, exitflag 2 on 3 of 20 seeds).
      xStar = [1; -2; 1.5; 0.7; -1.2; 3e-3];
      for trial = 1:20
        rng(trial);
        C = randn(12, 6);
        C(:, 6) = 1e-4*C(:, 6);
        a = randn(1, 6);
        d = C*xStar - pinv(C.')*(-0.5*a.'); % multiplier 0.5 on the active row a*x <= a*xStar
        [x, ~, ~, exitflag, output] = lsqConstrained(C, d, a, a*xStar);
        label = sprintf("trial %d: %s", trial, output.message);
        testCase.verifyEqual(exitflag, 1, label);
        testCase.verifyLessThanOrEqual(abs(x - xStar), 1e-6*(abs(xStar) + 1e-3*max(abs(xStar))), label);
      end
    end

    function optimalityToleranceSetsTheAccuracyOfExitflagOne(testCase)
      % Exitflag 1 promises each variable to 100 times OptimalityTolerance of its own size (with the lsqlin option
      % names; no options of its own). Multipliers 1e8 times the curvature limit every variable to about 3e-6 of its
      % size: the default (1e-6) cannot be verified (exitflag 2, saying why), and OptimalityTolerance = 1e-6 can.
      p = stressedLsqProblem(3, Distance=1e8);
      solve = @(options) lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], options);
      [~, ~, ~, exitflag, output] = solve([]);
      testCase.verifyEqual(exitflag, 2);
      testCase.verifySubstring(output.message, "of each variable's size (100 times OptimalityTolerance)");
      [x, ~, ~, exitflag, output] = solve(lsqConstrainedOptions("OptimalityTolerance", 1e-6));
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyLessThanOrEqual(p.contractErrFn(x), 1e-4);
    end

    function zeroEqualityRowWithNonzeroRightHandSide(testCase)
      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [0; 0], [], [], [0, 0], 1);
      testCase.verifyEqual(exitflag, -2);
      testCase.verifySubstring(output.message, "equality row is all zeros");
      testCase.verifyTrue(all(isnan(x)));
    end

    function zeroEqualityRowWithZeroRightHandSideIsIgnored(testCase)
      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(eye(2), [1; 2], [], [], [0, 0; 1, 1], [0; 1]);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [0; 1], "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.eqlin(1), 0);
    end

    function allVariablesFixedButLinearConstraintsViolated(testCase)
      lb = [1; 1];
      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [0; 0], [1, 1], 1, [], [], lb, lb);
      % Removing the fixed variables leaves A as an all-zero row with a negative right-hand side.
      testCase.verifyEqual(exitflag, -2);
      testCase.verifySubstring(output.message, "after removing fixed variables");
      testCase.verifyTrue(all(isnan(x)));
    end

    function displayFinalOnEarlyReturn(testCase)
      out = evalc("lsqConstrained(eye(2), [1; 1], [], [], [], [], [1; 1], [0; 0], [], lsqConstrainedOptions(""Display"", ""final""))");
      testCase.verifySubstring(out, "inconsistent");
    end

    function displayFinalOnSuccess(testCase)
      out = evalc("lsqConstrained(eye(2), [2; 2], [1 1], 1, [], [], [], [], [], lsqConstrainedOptions(""Display"", ""final-detailed""))");
      testCase.verifySubstring(out, "Converged");
    end

    function problemStructWithMissingFields(testCase)
      problem = struct("C", eye(2), "d", [2; 2], "Aineq", [1 1], "bineq", 1);
      [x, ~, ~, exitflag] = lsqConstrained(problem);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-8);
    end

    %% Fixed variables, b = Inf rows, zero rows (no toolbox needed)
    function fixedVariableEntersObjectiveAndConstraints(testCase)
      % x3 is fixed at 1 and appears in C, A, and Aeq, so removing it must adjust d, b, and beq.
      C = [1 0 1; 0 1 1; 0 0 1];
      d = [4; 3; 3];
      A = [0 1 1];   % x2 + x3 <= 2  ->  x2 <= 1 (active)
      b = 2;
      Aeq = [1 0 1]; % x1 + x3 = 2   ->  x1 = 1
      beq = 2;
      lb = [-Inf; -Inf; 1];
      ub = [Inf; Inf; 1];

      [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub);

      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [1; 1; 1], "AbsTol", 1e-10);
      testCase.verifyEqual(residual, [-2; -1; -2], "AbsTol", 1e-10);
      testCase.verifyEqual(resnorm, 9, "AbsTol", 1e-9);
      testCase.verifyEqual(lambda.eqlin, 2, "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.ineqlin, 1, "AbsTol", 1e-8);
      % Stationarity for x3: -5 + 2 + 1 - lower + upper = 0, so lower - upper = -2, split as (0, 2).
      testCase.verifyEqual(lambda.lower, [0; 0; 0], "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.upper, [0; 0; 2], "AbsTol", 1e-8);
      testCase.verifyEqual(output.constrviolation, 0, "AbsTol", 1e-10);
      testCase.verifyEqual(output.firstorderopt, 0, "AbsTol", 1e-8);
    end

    function fixedVariableWithPositiveMultiplierGoesToLower(testCase)
      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(eye(2), [0; 5], [], [], [], [], [1; -10], [1; 10]);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [1; 5], "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.lower, [1; 0], "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.upper, [0; 0], "AbsTol", 1e-10);
    end

    function infiniteRightHandSideRowsAreIgnored(testCase)
      % Row 1 has b = Inf. The multiplier of row 2 must be reported in position 2.
      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(eye(2), [2; 2], [1 0; 1 1], [Inf; 1]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.ineqlin, [0; 1.5], "AbsTol", 1e-8);
      testCase.verifyEqual(output.constrviolation, 0, "AbsTol", 1e-10);

      % All rows infinite: the unconstrained solution.
      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(eye(2), [2; 2], [1 0; 1 1], [Inf; Inf]);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [2; 2], "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.ineqlin, [0; 0]);
    end

    function zeroInequalityRowWithNonnegativeRightHandSideIsIgnored(testCase)
      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(eye(2), [2; 2], [0 0; 1 1], [0; 1]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.ineqlin, [0; 1.5], "AbsTol", 1e-8);
    end

    function zeroRowToleranceIsRelativeToTheData(testCase, dataSize)
      % An all-zero row is satisfied on its own when its right-hand side, in the scaled units (divided by
      % tau = ||C'*d||_inf for unit columns), is within ConstraintTolerance = 1e-8 of feasible.
      C = eye(2);
      d = [dataSize; 0];
      within = 0.5e-8*dataSize;
      beyond = 3e-8*dataSize;
      flag = @(varargin) exitflagOf(C, d, varargin{:});

      testCase.verifyEqual(flag([0 0], -within), 1, "inequality, within tolerance");
      testCase.verifyEqual(flag([0 0], -beyond), -2, "inequality, beyond tolerance");
      testCase.verifyEqual(flag([0 0], 0), 1, "inequality, zero right-hand side");
      testCase.verifyEqual(flag([0 0], 5*dataSize), 1, "inequality, positive right-hand side");
      testCase.verifyEqual(flag([], [], [0 0], within), 1, "equality, within tolerance");
      testCase.verifyEqual(flag([], [], [0 0], -within), 1, "equality, within tolerance (negative)");
      testCase.verifyEqual(flag([], [], [0 0], beyond), -2, "equality, beyond tolerance");
      testCase.verifyEqual(flag([], [], [0 0], -beyond), -2, "equality, beyond tolerance (negative)");
    end

    function inconsistentDataIsInfeasibleWithoutSolving(testCase)
      cases = { ...
        {eye(2), [1; 1], [1 0], -Inf}, "b = -Inf"; ...
        {eye(2), [1; 1], [], [], [], [], [Inf; 0], [Inf; 1]}, "lb = Inf"; ...
        {eye(2), [1; 1], [], [], [], [], [-Inf; 0], [-Inf; 1]}, "ub = -Inf"; ...
        {eye(2), [1; 1], [], [], [], [], [2; 0], [1; 1]}, "lb > ub"};
      for k = 1:size(cases, 1)
        [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(cases{k,1}{:});
        testCase.verifyEqual(exitflag, -2, cases{k,2});
        testCase.verifyTrue(all(isnan(x)) && isnan(resnorm) && all(isnan(residual)), cases{k,2});
        testCase.verifyEqual(output.iterations, 0);
        testCase.verifyEqual(output.constrviolation, Inf);
        testCase.verifySubstring(output.message, "inconsistent");
        testCase.verifyEqual(lambda.lower, [0; 0]);
      end
    end

    %% Infeasibility decisions near their thresholds
    function phaseOneThresholdSeparatesProvableFromUnprovableInfeasibility(testCase)
      % x1 <= 0 and x1 >= g conflict by g; the least 2-norm violation is g/sqrt(2) (the solution has size one,
      % so the scaled units are the units written here). With fifty inactive bound rows there are 52 rows and
      % the threshold is tol*sqrt(52) = 7.2*tol. A conflict of 4*tol exceeds the per-row tolerance (the solve
      % cannot converge) but cannot be proven infeasible; a conflict of 40*tol (violation 28*tol) can.
      tol = 1e-4;
      n = 27;
      C = speye(n);
      d = [1; zeros(n-1, 1)];
      A = sparse([1 2], [1 1], [1 -1], 2, n);
      lb = [-Inf; -ones(25, 1); -Inf];
      ub = [Inf; ones(25, 1); Inf];
      opts = lsqConstrainedOptions("ConstraintTolerance", tol);

      [~, ~, ~, exitflag, output] = lsqConstrained(C, d, A, [0; -4*tol], [], [], lb, ub, [], opts);
      testCase.verifyEqual(exitflag, -8, output.message);
      testCase.verifySubstring(output.message, "constraints unsatisfied");

      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, A, [0; -40*tol], [], [], lb, ub, [], opts);
      testCase.verifyEqual(exitflag, -2, output.message);
      testCase.verifySubstring(output.message, "violation achievable");
      testCase.verifyTrue(all(isfinite(x)), "Infeasibility found by the solve returns the best iterate, not NaN.");
    end

    function hugeLooseRowDoesNotHideInfeasibility(testCase)
      % x1 <= 0 and x1 >= 1 conflict; the third row is satisfied by everything nearby and has a huge right-hand
      % side. Each row is judged relative to its own right-hand side, so the conflict is still proven.
      [~, ~, ~, exitflag, output] = lsqConstrained(eye(2), [1; 1], [1 0; -1 0; 0 1], [0; -1; 1e9]);
      testCase.verifyEqual(exitflag, -2, output.message);

      [~, ~, ~, exitflag, output] = lsqConstrained(eye(2), [1; 1], [1 0; -1 0], [0; -1], [], [], [], [Inf; 1e9]);
      testCase.verifyEqual(exitflag, -2, output.message);
    end

    function equalityViolationAloneIsDetectedByPhaseOne(testCase)
      % The equalities conflict; the bound on x3 is inactive and only routes the problem through the
      % interior-point path, where phase 1 must count the equality violation.
      Aeq = [1 1 0; 1 1 0];
      beq = [1; 2];
      [~, ~, ~, exitflag, output] = lsqConstrained(eye(3), zeros(3,1), [], [], Aeq, beq, [-Inf; -Inf; -5], [Inf; Inf; 5]);
      testCase.verifyEqual(exitflag, -2, output.message);

      [~, ~, ~, exitflag, output] = lsqConstrained(eye(3), zeros(3,1), [1 0 0], 1, Aeq, beq);
      testCase.verifyEqual(exitflag, -2, output.message);
    end

    function equalityOnlyThresholdSeparatesProvableFromUnprovableInfeasibility(testCase)
      % Rows x1 + x2 = 1 and x1 + x2 = 1 + g have least-squares violation g/2 after row scaling. Thirty other
      % equalities raise the threshold tol*||1 + |e||| to 8.6*tol. g = 9*tol exceeds the per-row tolerance but
      % is below the threshold (not provably infeasible: -8); g = 60*tol is above it (-2).
      tol = 1e-4;
      n = 34;
      C = speye(n);
      d = zeros(n, 1);
      d(3) = 1; % tau = 1 and unit columns, so the scaled problem is the problem as written
      Aeq = [sparse([1 1 2 2], [1 2 1 2], 1, 2, n); sparse(1:30, 4:33, 1, 30, n)];
      beq = @(g) [1; 1 + g; 0.5*ones(30, 1)];
      opts = lsqConstrainedOptions("ConstraintTolerance", tol);

      [~, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], Aeq, beq(9*tol), [], [], [], opts);
      testCase.verifyEqual(exitflag, -8, output.message);

      [~, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], Aeq, beq(60*tol), [], [], [], opts);
      testCase.verifyEqual(exitflag, -2, output.message);
      testCase.verifySubstring(output.message, "inconsistent");
    end

    function thinFeasibleRegionsAreNotInfeasible(testCase, width)
      % 0 <= x1 <= width written as two inequalities; the target wants x1 = 1, so x1 = width.
      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [1; 1], [1 0; -1 0], [width; 0]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [width; 1], "AbsTol", 1e-8);
    end

    function primalToleranceIsPerRow(testCase)
      % One loose row with a huge right-hand side must not loosen the tolerance of the other rows: the reported
      % primal infeasibility of the starting point is the same for b = 1e3 and b = 1e6 on the loose row.
      message = strings(1, 2);
      loose = [1e3, 1e6];
      for k = 1:2
        [~, ~, ~, exitflag, output] = lsqConstrained(eye(3), [1; 0.5; 0.2], [1 0 0; 0 0 1], [0.5; loose(k)], ...
          [], [], [], [], [], lsqConstrainedOptions("MaxIterations", 0));
        testCase.verifyEqual(exitflag, 0);
        message(k) = extractBetween(string(output.message), "Primal inf ", ",");
      end
      testCase.verifyGreaterThan(str2double(message(1)), 1e-3);
      testCase.verifyEqual(message(2), message(1));
    end

    %% Regressions from the API and numerical reviews
    function singleVariableProblems(testCase)
      [x, ~, ~, exitflag] = lsqConstrained(2, 4);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, 2, "AbsTol", 1e-12);

      C = [1; 2; 3];
      d = [1; 2; 4];
      unconstrained = C\d; % 17/14

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(C, d, 1, 1);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, 1, "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.ineqlin, 14*(unconstrained - 1), "AbsTol", 1e-8);

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(C, d, [], [], 2, 1);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, 0.5, "AbsTol", 1e-12);
      testCase.verifyEqual(lambda.eqlin, 14*(unconstrained - 0.5)/2, "AbsTol", 1e-10);

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(C, d, [], [], [], [], 0, 1);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, 1, "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.upper, 14*(unconstrained - 1), "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.lower, 0, "AbsTol", 1e-8);
    end

    function oneFreeVariable(testCase)
      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(eye(3), [1; 2; 3], [], [], [], [], [1; 2; -5], [1; 2; 5]);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [1; 2; 3], "AbsTol", 1e-10);
      testCase.verifySize(lambda.lower, [3 1]);
    end

    function smallColumnIsSolvedInItsOwnUnits(testCase)
      C = [1 0; 0 1e-6];
      d = [1; 1e-6];
      [x, ~, ~, exitflag] = lsqConstrained(C, d);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [1; 1], "RelTol", 1e-10);

      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], [], [], -10, 10);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [1; 1], "RelTol", 1e-8);
    end

    function scalingObjectiveLeavesSolutionUnchanged(testCase, objectiveScale)
      k = objectiveScale;
      C = [1 2; 3 4; 5 7];
      d = [1; 2; 4];

      % C and d together: same x, multipliers times k^2.
      [xReference, ~, ~, ~, ~, lambdaReference] = lsqConstrained(C, d, [1 1], 0.3);
      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(k*C, k*d, [1 1], 0.3);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, xReference, "RelTol", 1e-9);
      testCase.verifyEqual(lambda.ineqlin, k^2*lambdaReference.ineqlin, "RelTol", 1e-8);
      testCase.verifyGreaterThan(lambdaReference.ineqlin, 0.1);

      % C alone, with the bound in the new units: x divided by k.
      xReference = lsqConstrained(C, d, [], [], [], [], [], [0.2; 0.2]);
      [x, ~, ~, exitflag, output] = lsqConstrained(k*C, d, [], [], [], [], [], [0.2; 0.2]/k);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, xReference/k, "RelTol", 1e-9);

      % Box family: 10*eye(2), 10*[1; 1], ub = 0.5 and its rescalings.
      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(k*eye(2), k*[1; 1], [], [], [], [], [], [0.5; 0.5]);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [0.5; 0.5], "RelTol", 1e-10);
      testCase.verifyEqual(lambda.upper, k^2*[0.5; 0.5], "RelTol", 1e-8);

      % Equality-constrained projection.
      dProjection = [0.3; -1.2; 2.5; 0.1];
      shift = (sum(dProjection) - 1)/4;
      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(k*eye(4), k*dProjection, [], [], ones(1, 4), 1);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, dProjection - shift, "AbsTol", 1e-10);
      testCase.verifyEqual(lambda.eqlin, k^2*shift, "RelTol", 1e-8);
    end

    function zeroRowWithNegativeRightHandSideBesideHugeRow(testCase)
      [x, ~, ~, exitflag] = lsqConstrained(eye(2), [0; 0], [0 0; 1 1], [-1; 1e9]);
      testCase.verifyEqual(exitflag, -2);
      testCase.verifyTrue(all(isnan(x)));
    end

    function looseRowsWithHugeRightHandSides(testCase)
      C = [1 2; 3 4; 5 7];
      d = [1; 2; 4];
      expected = [1/14; 0.5];

      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(C, d, [1 1; -1 2; 0 1], [1e6; 1; 5]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, expected, "AbsTol", 1e-9);
      testCase.verifyEqual(lambda.ineqlin(1), 0);
      testCase.verifyLessThanOrEqual(output.iterations, 20);

      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [1 1; 1 -1], [1e6; 1e6]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, C\d, "AbsTol", 1e-9);
      testCase.verifyLessThanOrEqual(output.iterations, 20);
    end

    function activeConstraintsFarFromUnconstrainedSolution(testCase, distance)
      % The unconstrained solution is [1; 1]; the active constraint sits far from it.
      r = distance;
      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(eye(2), [1; 1], [], [], [], [], [r; -Inf], []);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [r; 1], "RelTol", 1e-9);
      testCase.verifyEqual(lambda.lower, [r - 1; 0], "AbsTol", 1e-7*r);

      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [1; 1], [], [], [], [], [], [-r; Inf]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [-r; 1], "RelTol", 1e-9);

      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(eye(2), [1; 1], [-1 -1], -r);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [r; r]/2, "RelTol", 1e-9);
      testCase.verifyEqual(lambda.ineqlin, r/2 - 1, "AbsTol", 1e-7*r);
      testCase.verifyLessThanOrEqual(output.iterations, 30);
    end

    function zeroDataWithConstraints(testCase)
      % Minimum-norm problems: C'*d = 0, so the data give no scale.
      [x, ~, ~, exitflag, output, lambda] = lsqConstrained(eye(2), [0; 0], [-1 -1], -1);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-9);
      testCase.verifyEqual(lambda.ineqlin, 0.5, "AbsTol", 1e-8);

      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [0; 0], [], [], [], [], [1; 2], []);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [1; 2], "AbsTol", 1e-9);

      [x, resnorm, ~, exitflag, output] = lsqConstrained([1 0; 0 1; 0 0], [0; 0; 3], [-1 -1], -1);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-9);
      testCase.verifyEqual(resnorm, 9.5, "AbsTol", 1e-8);

      [x, ~, ~, exitflag] = lsqConstrained(eye(2), [0; 0], [], [], [1 1], 1);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-12);

      [x, ~, ~, exitflag] = lsqConstrained(eye(2), 1e-3*[1; 1], [-1 -1], -1);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, [0.5; 0.5], "AbsTol", 1e-9);

      % The solution is exactly zero and no constraint is active: nothing gives a scale at all.
      [x, resnorm, ~, exitflag, output, lambda] = lsqConstrained(eye(2), [0; 0], [1 1], 3, [], [], [-1; -1], [1; 1]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0; 0], "AbsTol", 1e-9);
      testCase.verifyEqual(resnorm, 0, "AbsTol", 1e-16);
      testCase.verifyEqual([lambda.ineqlin; lambda.lower; lambda.upper], zeros(5, 1), "AbsTol", 1e-9);

      % The starting point is exactly zero and violates nothing, so the solver has no size to scale by.
      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [0; 0], [], [], [], [], 0, []);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0; 0], "AbsTol", 1e-12);

      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [0; 0], [], [], [], [], [-1; -1], [1; 1]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0; 0], "AbsTol", 1e-9);
    end

    function activeRowWithZeroRightHandSideAndZeroVariables(testCase)
      % A row with h = 0 whose variables are zero at the solution: x there is rounding noise, and must not count as a
      % violation of the row (it once ended with exitflag -8 or 2).
      rng(1);
      C = randn(8, 4);
      d = randn(8, 1);
      xRef = [0; C(:, 2:4)\d];
      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], [1 0 0 0], 0);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, xRef, "AbsTol", 1e-12);
      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [0 0 1 0], 100, [1 0 0 0], 0);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, xRef, "AbsTol", 1e-12);

      [x, ~, ~, exitflag, output] = lsqConstrained(eye(3), [1; 0; 1], [1 1 0; 1 -1 0], [0; 0]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0; 0; 1], "AbsTol", 1e-12);

      [x, ~, ~, exitflag, output] = lsqConstrained(eye(3), [-3; 1; 1], [-1 1 0], 0, [], [], [0 -Inf -Inf], []);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0; 0; 1], "AbsTol", 1e-12);
    end

    function zeroSolutionAtAVertexOfGeneralRows(testCase)
      % x = 0 reached through general rows comes out as rounding noise (1e-17 to 1e-30); it is zero, not a tiny
      % solution to rescale (rescaling by it once ended with exitflag 2 and a dual residual of 4).
      for d = {[1; 1], [3; -1]}
        [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), d{1}, [1 1; 1 -1], [0; 0]);
        testCase.verifyEqual(exitflag, 1, output.message);
        testCase.verifyEqual(x, [0; 0], "AbsTol", 1e-12);
      end
      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [1; 1], [1 1], 0);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [0; 0], "AbsTol", 1e-12);
    end

    function illConditionedFullRankIsNotCalledSingular(testCase)
      % cond(C) = 1e9 makes C'*C numerically singular, but C has full rank and x is unique: exitflag 1 only with an
      % accurate x, and never the "not unique" message (it once returned exitflag 1 with errors near 1).
      for trial = 1:3
        rng(trial);
        n = 12;
        [U, ~] = qr(randn(30, n), 0);
        [V, ~] = qr(randn(n));
        C = U*diag(logspace(0, -9, n))*V.';
        xTrue = randn(n, 1);
        d = C*xTrue;
        [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], ones(1, n), sum(xTrue));
        testCase.verifyFalse(contains(output.message, "not unique"), output.message);
        if exitflag == 1
          testCase.verifyLessThanOrEqual(norm(x - xTrue, Inf)/norm(xTrue, Inf), 1e-6, output.message);
        else
          testCase.verifyEqual(exitflag, 2, output.message);
        end
      end
    end

    function slabWithDifferentlyScaledSides(testCase)
      % The two sides of a slab, scaled differently, are opposite rows only to rounding after scaling to unit norm;
      % they must still be recognized as a slab and not held together.
      C = [eye(2); 1 1];
      d = [3; 1; 2];
      a = [0.886 -0.4635];
      A = [3*a; -7*a];
      b = [3*0.2; -7*(0.2 - 1e-10)];
      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, A, b);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyLessThanOrEqual(max(A*x - b), 1e-9);
    end

    function oppositeRowDetectionScalesWithDenseRows(testCase)
      % Dense constraint rows: finding opposite rows must not form G*G' (6000-by-6000 here, once 3 s of a 4 s solve).
      rng(5);
      n = 50;
      C = randn(200, n);
      xTrue = randn(n, 1);
      d = C*(xTrue + 0.3*randn(n, 1));
      A = randn(6000, n);
      b = A*xTrue + 5*rand(6000, 1);
      tic;
      [~, ~, ~, exitflag, output] = lsqConstrained(C, d, A, b);
      elapsed = toc;
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyLessThan(elapsed, 3);
    end

    function zeroColumnOfC(testCase)
      % x2 does not enter the objective; any value within its bounds is optimal.
      [x, ~, ~, exitflag, output] = lsqConstrained([1 0; 0 0; 1 0], [1; 2; 3], [], [], [], [], [0; 0], [1; 1]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x(1), 1, "AbsTol", 1e-9);
      testCase.verifyGreaterThanOrEqual(x(2), -1e-9);
      testCase.verifyLessThanOrEqual(x(2), 1 + 1e-9);
    end

    function impliedEqualityScaledIsNotInfeasible(testCase)
      p = knownAnswerLsqProblem("impliedEquality", 2);
      [x, ~, ~, exitflag, output] = lsqConstrained(1e3*p.C, 1e3*p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, p.xStar, "AbsTol", 1e-4);

      rng(2, "twister");
      n = 6;
      C = randn(12, n);
      d = randn(12, 1);
      E = randn(2, n);
      x0 = randn(n, 1);
      [x, ~, ~, exitflag, output] = lsqConstrained(1e3*C, 1e3*d, [E; -E], [E*x0; -E*x0]);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(E*x, E*x0, "AbsTol", 1e-7);
      Z = null(E);
      testCase.verifyEqual(x, x0 + Z*((C*Z)\(d - C*x0)), "AbsTol", 1e-5);
    end

    function nearlyDependentConsistentEqualities(testCase)
      rng(12, "twister");
      n = 6;
      C = randn(10, n);
      d = randn(10, 1);
      a1 = randn(1, n);
      a2 = randn(1, n);
      Aeq = [a1; a2; a1 + 1e-6*a2];
      beq = Aeq*randn(n, 1);
      Z = null(Aeq(1:2,:));
      particular = Aeq(1:2,:)\beq(1:2);
      expected = particular + Z*((C*Z)\(d - C*particular));

      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], Aeq, beq);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(Aeq*x, beq, "AbsTol", 1e-10);
      testCase.verifyEqual(x, expected, "AbsTol", 1e-6);

      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], Aeq, beq, -100, 100);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(Aeq*x, beq, "AbsTol", 1e-10);
      testCase.verifyEqual(x, expected, "AbsTol", 1e-6);
    end

    function columnScaledObjectiveMatchesBackslash(testCase)
      rng(11, "twister");
      C = randn(30, 6)*diag([1e3 1 1 1 1 1e-3]);
      d = randn(30, 1);
      expected = C\d;

      [x, ~, ~, exitflag] = lsqConstrained(C, d);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, expected, "RelTol", 1e-8);

      % Inactive bounds send the same problem through the interior-point path.
      testCase.assertLessThan(max(abs(expected)), 1e3);
      [x, ~, ~, exitflag, output] = lsqConstrained(C, d, [], [], [], [], -1e3, 1e3);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, expected, "RelTol", 1e-8);
    end

    function rowNormUnderflow(testCase)
      [x, ~, ~, exitflag, output] = lsqConstrained(eye(2), [1; 1], [1e-170 0], -1e-170);
      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(x, [-1; 1], "AbsTol", 1e-9);
    end

    function regularizeNdBenchmarkNeedsNoSafeguardSteps(testCase)
      % A 60-by-60 monotone, nonnegative regularizeNd fit. Before the starting point was fixed, problems like this
      % needed dozens of safeguarded steps.
      rng(5, "twister");
      x = rand(4000, 2);
      y = exp(1.5*x(:,1)).*(1 + 0.3*sin(4*x(:,2))) - 1.2 + 0.1*randn(4000, 1);
      xGrid = {linspace(0, 1, 60), linspace(0, 1, 60)};
      [Cfidelity, Lreg] = regularizeNdMatrices(x, xGrid, [1e-3, 1e-3], "linear");
      C = vertcat(Cfidelity, Lreg{:});
      d = [y; zeros(size(C,1) - numel(y), 1)];
      [A, b] = monotonicConstraint(xGrid, 1);

      [yGrid, ~, ~, exitflag, output, lambda] = lsqConstrained(C, d, A, b, [], [], 0, Inf);

      testCase.verifyEqual(exitflag, 1, output.message);
      testCase.verifyEqual(output.safeguardSteps, 0);
      testCase.verifyLessThanOrEqual(output.iterations, 40);
      testCase.verifyLessThanOrEqual(max(A*yGrid - b), 1e-9);
      testCase.verifyGreaterThanOrEqual(min(yGrid), -1e-9);
      testCase.verifyGreaterThan(nnz(lambda.ineqlin > 0) + nnz(lambda.lower > 0), 0, "Some constraint must be active.");
      kkt = lsqKktResiduals(C, d, A, b, [], [], 0, Inf, yGrid, lambda);
      testCase.verifyLessThan(kkt.max, 1e-6);
    end

    %% Interface (no toolbox needed)
    function problemStructUsesEveryField(testCase)
      p = knownAnswerLsqProblem("strict", 3);
      problem = struct("C", p.C, "d", p.d, "Aineq", p.A, "bineq", p.b, "Aeq", p.Aeq, "beq", p.beq, ...
        "lb", p.lb, "ub", p.ub, "x0", zeros(size(p.C,2), 1), "solver", "lsqlin", "options", []);

      [x, ~, ~, exitflag, ~, lambda] = lsqConstrained(problem);

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, p.xStar, "AbsTol", 1e-9);
      testCase.verifyEqual(lambda.eqlin, p.lambdaStar.eqlin, "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.upper, p.lambdaStar.upper, "AbsTol", 1e-8);
      testCase.verifyEqual(lambda.lower, p.lambdaStar.lower, "AbsTol", 1e-8);

      problem.options = lsqConstrainedOptions("MaxIterations", 1);
      [~, ~, ~, exitflag, output] = lsqConstrained(problem);
      testCase.verifyEqual(exitflag, 0, "options in the problem struct must be used");
      testCase.verifyEqual(output.iterations, 1);

      testCase.verifyError(@() lsqConstrained([problem, problem]), "lsqConstrained:invalidInput");
    end

    function toleranceOptionsAreHonored(testCase)
      p = randomProblem("all", 5);
      args = {p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, []};

      [~, ~, ~, exitflag, output] = lsqConstrained(args{:}, lsqConstrainedOptions(MaxIterations=1));
      testCase.verifyEqual(exitflag, 0);
      testCase.verifyEqual(output.iterations, 1);

      % A loose solve stops earlier than the default one.
      [~, ~, ~, ~, strict] = lsqConstrained(args{:}, lsqConstrainedOptions(OptimalityTolerance=1e-8));
      [~, ~, ~, flagLoose, loose] = lsqConstrained(args{:}, lsqConstrainedOptions(OptimalityTolerance=1e-1));
      testCase.verifyEqual(flagLoose, 1);
      testCase.verifyLessThan(loose.iterations, strict.iterations);
      [~, ~, ~, flagLoose, loose] = lsqConstrained(args{:}, ...
        lsqConstrainedOptions(OptimalityTolerance=10, ConstraintTolerance=1e-1));
      [~, ~, ~, ~, strictCon] = lsqConstrained(args{:}, ...
        lsqConstrainedOptions(OptimalityTolerance=10, ConstraintTolerance=1e-9));
      testCase.verifyEqual(flagLoose, 1);
      testCase.verifyLessThan(loose.iterations, strictCon.iterations);
    end

    function optionsMustBeAnOptionsObject(testCase)
      % Options are an lsqConstrainedOptions object; structs (including optimset structs) and other objects are
      % rejected with a message saying what to pass.
      p = randomProblem("all", 5);
      args = {p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, []};
      invalidOptions = "lsqConstrained:invalidOptions";
      testCase.verifyError(@() lsqConstrained(args{:}, struct("MaxIterations", 1)), invalidOptions);
      testCase.verifyError(@() lsqConstrained(args{:}, optimset("MaxIter", 1)), invalidOptions);
      testCase.verifyError(@() lsqConstrained(args{:}, 5), invalidOptions);
      testCase.verifyError(@() lsqConstrained(args{:}, [lsqConstrainedOptions(), lsqConstrainedOptions()]), ...
        invalidOptions);
      problem = struct("C", p.C, "d", p.d, "options", struct("MaxIterations", 1));
      testCase.verifyError(@() lsqConstrained(problem), invalidOptions);
    end

    function zeroMaxIterationsReturnsStartingPoint(testCase)
      p = randomProblem("all", 5);
      [x, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, [], ...
        lsqConstrainedOptions("MaxIterations", 0));
      testCase.verifyEqual(exitflag, 0);
      testCase.verifyEqual(output.iterations, 0);
      testCase.verifyTrue(all(isfinite(x)));
    end

    function outputFieldsAndTypes(testCase)
      p = randomProblem("all", 5);
      [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);

      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(sort(string(fieldnames(output))).', ...
        sort(["iterations", "constrviolation", "firstorderopt", "algorithm", "safeguardSteps", "message"]));
      testCase.verifyClass(output.message, "char");
      testCase.verifyClass(output.algorithm, "char");
      testCase.verifySubstring(output.algorithm, "interior-point");
      testCase.verifySize(x, [40 1]);
      testCase.verifySize(residual, [90 1]);
      testCase.verifyFalse(issparse(x) || issparse(residual) || issparse(resnorm));
      testCase.verifyEqual(residual, full(p.C*x - p.d), "AbsTol", 1e-13);
      testCase.verifyEqual(resnorm, residual.'*residual, "RelTol", 1e-13);
      testCase.verifySize(lambda.ineqlin, [15 1]);
      testCase.verifySize(lambda.eqlin, [4 1]);
      testCase.verifySize(lambda.lower, [40 1]);
      testCase.verifySize(lambda.upper, [40 1]);
      testCase.verifyFalse(issparse(lambda.ineqlin) || issparse(lambda.lower) || issparse(output.constrviolation));
    end

    function constraintViolationAndFirstOrderOptimalityAreReportedInOriginalUnits(testCase)
      % The starting point is neither feasible nor optimal, so both measures are nonzero and can be compared
      % with values computed here from the original data. The bounds are violated, not only the linear rows.
      p = randomProblem("all", 5);
      p.lb = p.lb + 0.25; % make the box narrow so the early iterate violates it
      p.ub = p.ub - 0.3;
      scaleC = 1e3;
      [x, ~, residual, exitflag, output, lambda] = lsqConstrained(scaleC*p.C, scaleC*p.d, p.A, p.b, p.Aeq, p.beq, ...
        p.lb, p.ub, [], lsqConstrainedOptions("MaxIterations", 0));
      testCase.assertEqual(exitflag, 0);

      boundViolation = max([p.lb - x; x - p.ub]);
      linearViolation = full(max([p.A*x - p.b; abs(p.Aeq*x - p.beq)]));
      testCase.assertGreaterThan(boundViolation, 1e-6);
      testCase.verifyEqual(output.constrviolation, max(boundViolation, linearViolation), "RelTol", 1e-12);

      gradient = full(scaleC*p.C.'*residual + p.A.'*lambda.ineqlin + p.Aeq.'*lambda.eqlin - lambda.lower + lambda.upper);
      testCase.assertGreaterThan(norm(gradient, Inf), 1e-3);
      testCase.verifyEqual(output.firstorderopt, norm(gradient, Inf), "RelTol", 1e-10);
    end

    function acceptsOtherNumericTypesAndShapes(testCase)
      C = [1 2; 3 4; 5 7];
      d = [1; 2; 4];
      [expected, ~, ~, ~, ~, lambdaExpected] = lsqConstrained(C, d, [1 1; 1 -1], [0.3; 5], [], [], [-1; -1], [1; 1]);

      % Row vectors for every vector argument.
      [x, ~, residual, exitflag, ~, lambda] = lsqConstrained(C, d.', [1 1; 1 -1], [0.3 5], [], [], [-1 -1], [1 1]);
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, expected, "AbsTol", 1e-12);
      testCase.verifySize(residual, [3 1]);
      testCase.verifyEqual(lambda.ineqlin, lambdaExpected.ineqlin, "AbsTol", 1e-10);

      % Scalar bounds apply to every variable.
      x = lsqConstrained(C, d, [1 1; 1 -1], [0.3; 5], [], [], -1, 1);
      testCase.verifyEqual(x, expected, "AbsTol", 1e-12);
      x = lsqConstrained(eye(3), [5; -5; 0.2], [], [], [], [], -1, 1);
      testCase.verifyEqual(x, [1; -1; 0.2], "AbsTol", 1e-9);

      % single, integer, logical, and sparse inputs are converted to double.
      [x, ~, ~, exitflag] = lsqConstrained(single(C), single(d), single([1 1; 1 -1]), single([0.3; 5]), [], [], ...
        single([-1; -1]), single([1; 1]));
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyClass(x, "double");
      testCase.verifyEqual(x, expected, "AbsTol", 1e-6); % single(0.3) is not 0.3
      expectedInteger = lsqConstrained(C, d, [1 1], 1, [], [], -3, 3);
      [x, ~, ~, exitflag] = lsqConstrained(int8(C), int16(d), logical([1 1]), uint8(1), [], [], int8(-3), uint8(3));
      testCase.verifyEqual(exitflag, 1);
      testCase.verifyEqual(x, expectedInteger, "AbsTol", 1e-12);
      x = lsqConstrained(sparse(C), sparse(d), sparse([1 1; 1 -1]), sparse([0.3; 5]), [], [], sparse([-1; -1]), [1; 1]);
      testCase.verifyEqual(x, expected, "AbsTol", 1e-12);
      testCase.verifyFalse(issparse(x));
    end

    function rejectsInvalidData(testCase)
      C = eye(2);
      d = [1; 2];
      invalid = "lsqConstrained:invalidInput";
      testCase.verifyError(@() lsqConstrained(C, [1i; 1]), invalid);
      testCase.verifyError(@() lsqConstrained(C*(1 + 1i), d), invalid);
      testCase.verifyError(@() lsqConstrained(C, d, [1i 1], 1), invalid);
      testCase.verifyError(@() lsqConstrained(C, d, [1 1], 1i), invalid);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [1i 1], 1), invalid);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [1 1], 1i), invalid);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [1i; 0]), invalid);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [], [1i; 0]), invalid);
      testCase.verifyError(@() lsqConstrained("ab", d), invalid);
      testCase.verifyError(@() lsqConstrained(C, {1; 2}), invalid);
      testCase.verifyError(@() lsqConstrained(ones(2, 2, 2), d), invalid);
      testCase.verifyError(@() lsqConstrained(C, eye(2)), invalid);                         % d must be a vector
      testCase.verifyError(@() lsqConstrained(C, d, eye(2), eye(2)), invalid);              % b must be a vector
      testCase.verifyError(@() lsqConstrained(C, d, [], [], eye(2), eye(2)), invalid);      % beq must be a vector
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], eye(2)), invalid);      % lb must be a vector
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [], eye(2)), invalid);  % ub must be a vector

      nonFinite = "lsqConstrained:nonFiniteData";
      testCase.verifyError(@() lsqConstrained([1 Inf; 0 1], d), nonFinite);
      testCase.verifyError(@() lsqConstrained([1 NaN; 0 1], d), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, [Inf; 1]), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [NaN 1], 1), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [Inf 1], 1), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [1 1], NaN), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [NaN 1], 1), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [1 1], NaN), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [1 1], Inf), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [NaN; 0]), nonFinite);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [], [NaN; 0]), nonFinite);

      sizeMismatch = "lsqConstrained:sizeMismatch";
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [1 1 1], 1), sizeMismatch);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [1 1], [1; 2]), sizeMismatch);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [], [0 0 0]), sizeMismatch);
      testCase.verifyError(@() lsqConstrained(C, d, [1 1], []), sizeMismatch);

      invalidOptions = "lsqConstrained:invalidOptions";
      options = @(varargin) lsqConstrained(C, d, [], [], [], [], [], [], [], lsqConstrainedOptions(varargin{:}));
      testCase.verifyError(@() options("Display", 5), invalidOptions);
      testCase.verifyError(@() options("ConstraintTolerance", -1), invalidOptions);
      testCase.verifyError(@() options("OptimalityTolerance", Inf), invalidOptions);
      testCase.verifyError(@() options("OptimalityTolerance", "tight"), invalidOptions);
      testCase.verifyError(@() options("MaxIterations", Inf), invalidOptions);
      testCase.verifyError(@() options("MaxIterations", "many"), invalidOptions);
      testCase.verifyError(@() lsqConstrained(C, d, [], [], [], [], [], [], [], lsqConstrainedOptions("Display", {"off", "iter"})), ...
        invalidOptions);
      testCase.verifyError(@() lsqConstrainedOptions(MaxIterations=2.5), invalidOptions);
    end
  end
end


function exitflag = exitflagOf(varargin)
  [~, ~, ~, exitflag] = lsqConstrained(varargin{:});
end


function tf = hasLsqlin()
  tf = ~isempty(which("lsqlin")) && license("test", "Optimization_Toolbox");
end


function p = randomProblem(constraintSet, seed)
  % Well-conditioned random sparse problem with a unique solution and active constraints.
  rng(seed, "twister");
  n = 40;
  m = 90;
  p.C = sprandn(m, n, 0.15) + speye(m, n);
  p.d = randn(m, 1);
  p.A = [];
  p.b = [];
  p.Aeq = [];
  p.beq = [];
  p.lb = [];
  p.ub = [];

  addBounds = @(p) setfield(setfield(p, "lb", -0.3*ones(n,1)), "ub", 0.4*ones(n,1));
  addInequality = @(p) setfield(setfield(p, "A", sprandn(15, n, 0.3)), "b", 0.1*rand(15,1));
  addEquality = @(p) setfield(setfield(p, "Aeq", sprandn(4, n, 0.3)), "beq", 0.1*randn(4,1));

  switch constraintSet
    case "bounds"
      p = addBounds(p);
    case "inequality"
      p = addInequality(p);
    case "equality"
      p = addEquality(p);
    case "inequalityAndEquality"
      p = addEquality(addInequality(p));
    case "all"
      p = addBounds(addEquality(addInequality(p)));
    case "fixedVariables"
      p = addBounds(addEquality(addInequality(p)));
      p.lb([3 11]) = [0.1; -0.2];
      p.ub([3 11]) = [0.1; -0.2];
    case "infiniteRowsAndBounds"
      p = addBounds(addInequality(p));
      p.b(2) = Inf;
      p.lb(1:5) = -Inf;
      p.ub(6:10) = Inf;
  end
end


function [C, d, A, b, xGrid] = monotonicGridProblem()
  % regularizeNd fit of non-monotonic data on a 2-D grid with a monotonic constraint along dimension 1.
  rng(20);
  x = rand(400, 2);
  y = sin(3*x(:,1)) + 0.5*x(:,2) + 0.05*randn(400, 1);
  xGrid = {linspace(0, 1, 15), linspace(0, 1, 12)};
  [Cfidelity, Lreg] = regularizeNdMatrices(x, xGrid, 1e-3, "linear");
  C = vertcat(Cfidelity, Lreg{:});
  d = [y; zeros(size(C,1) - numel(y), 1)];
  [A, b] = monotonicConstraint(xGrid, 1);
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
