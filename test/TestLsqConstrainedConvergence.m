classdef TestLsqConstrainedConvergence < matlab.unittest.TestCase
  % Checks, at every iterate, the invariants that lsqConstrained's convergence guarantee rests on:
  %   s > 0, z > 0;  min(s.*z) >= gamma*mu;  ||r|| <= max(beta*(||r_0||/mu_0)*mu, floor) for each residual block,
  %   with the documented beta = 100 and gamma <= 1e-3;  mu_{k+1} <= (1 - 0.01*alpha_k)*mu_k for every step taken.
  % The iterates are recorded through the lsqConstrainedObserverFn hook, including phase-1 iterates. The bounds
  % are recomputed here from the first iterate of each phase, not read from the solver.

  properties (TestParameter)
    variant = {"strict", "degenerate", "duplicateRows", "impliedEquality", "badlyScaled", "rankDeficientC", ...
      "fixedVariables", "infiniteRows", "infeasible"};
    useMehrotra = {true, false};
    residualBlock = {"dual", "primal", "equality"};
  end

  methods (TestMethodSetup)
    function clearHooks(testCase)
      internal.clearRegularizeNdHooks();
      testCase.addTeardown(@internal.clearRegularizeNdHooks);
    end
  end

  methods (Test)
    function iteratesStayInNeighborhood(testCase, variant, useMehrotra)
      failures = strings(0,1);
      for seed = 1:10
        store = newStore();
        hooks = struct("lsqConstrainedObserverFn", @(state) record(store, state), ...
          "lsqConstrainedUseMehrotra", useMehrotra);
        internal.setRegularizeNdHooks(hooks);

        p = knownAnswerLsqProblem(variant, seed);
        lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);

        states = store("states");
        testCase.assertNotEmpty(states);
        failures = [failures; checkInvariants(states, seed, 1)]; %#ok<AGROW>
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function safeguardedStepsAloneSolveKnownAnswers(testCase, variant)
      % The safeguarded step is the part the convergence proof covers, so it must solve problems on its own.
      internal.setRegularizeNdHooks(struct("lsqConstrainedUseMehrotra", false));
      failures = strings(0,1);
      for seed = 1:10
        p = knownAnswerLsqProblem(variant, seed);
        [x, resnorm, ~, exitflag, output, lambda] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        if ~p.feasible
          if exitflag ~= -2
            failures(end+1,1) = sprintf("seed %d: exitflag %d (%s)", seed, exitflag, output.message); %#ok<AGROW>
          end
          continue
        end
        if exitflag ~= 1
          failures(end+1,1) = sprintf("seed %d: exitflag %d (%s)", seed, exitflag, output.message); %#ok<AGROW>
          continue
        end
        if output.safeguardSteps ~= output.iterations
          failures(end+1,1) = sprintf("seed %d: %d safeguard steps in %d iterations", seed, ...
            output.safeguardSteps, output.iterations); %#ok<AGROW>
        end
        kkt = lsqKktResiduals(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub, x, lambda);
        if kkt.max > 1e-6 || abs(resnorm - p.resnormStar) > 1e-4*p.resnormStar
          failures(end+1,1) = sprintf("seed %d: KKT %.1e, resnorm %.12g vs %.12g", seed, kkt.max, resnorm, ...
            p.resnormStar); %#ok<AGROW>
        end
      end
      testCase.verifyEmpty(failures, join(failures, newline));
    end

    function invariantCheckerDetectsViolations(testCase)
      % Negative control: force full steps that ignore the neighborhood. The checker must report violations,
      % which shows the passing invariant tests above are not vacuous.
      store = newStore();
      internal.setRegularizeNdHooks(struct("lsqConstrainedObserverFn", @(state) record(store, state), ...
        "lsqConstrainedStepFn", @(alpha, iter) 1));

      p = knownAnswerLsqProblem("strict", 1);
      lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);

      testCase.verifyNotEmpty(checkInvariants(store("states"), 1, 1));
    end

    function invariantCheckerDetectsWrongNeighborhoodConstants(testCase)
      % Negative control for the constants: the checker compares the solver's neighborhood with the documented
      % beta = 100 and gamma = min(1e-3, 0.99*min(s.*z)/mu) at the starting point.
      store = newStore();
      internal.setRegularizeNdHooks(struct("lsqConstrainedObserverFn", @(state) record(store, state)));
      p = knownAnswerLsqProblem("strict", 1);
      lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
      states = store("states");
      testCase.assertEmpty(checkInvariants(states, 1, 1));

      wrongBeta = states;
      wrongGamma = states;
      for k = 1:numel(states)
        wrongBeta{k}.neighborhood.ratioP = 10*states{k}.neighborhood.ratioP;
        wrongGamma{k}.neighborhood.gamma = 1e-6;
      end
      testCase.verifyNotEmpty(checkInvariants(wrongBeta, 1, 1));
      testCase.verifyNotEmpty(checkInvariants(wrongGamma, 1, 1));
    end

    function residualConditionBlocksStepsThatLeaveTheNeighborhood(testCase, residualBlock)
      % Late in a solve (mu small), push one residual block far outside its bound through the iterate hook. From
      % there no step can bring that residual back under beta*(||r_0||/mu_0)*mu, so the solver must refuse to
      % step (alpha = 0) rather than accept an iterate outside the neighborhood. Every step it does take
      % afterwards must still satisfy every invariant.
      p = blockProblem();
      store = newStore();
      store("perturbedAfter") = NaN;
      store("firstMu") = NaN;
      internal.setRegularizeNdHooks(struct("lsqConstrainedObserverFn", @(state) record(store, state), ...
        "lsqConstrainedIterateFn", @(x, s, z, y) perturbOnce(store, residualBlock, p.equalityVariable, x, s, z, y)));

      [~, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);

      states = store("states");
      k = store("perturbedAfter") + 1; % the first recorded iterate that carries the perturbation
      testCase.assertFalse(isnan(k), "The perturbation was never applied.");
      testCase.assertLessThan(k, numel(states), "The solve ended before taking a step from the perturbed iterate.");

      % The perturbed iterate must really be outside the bound of the targeted block (and only that block).
      [~, exceeded] = checkInvariants(states(1:k), 1, k);
      testCase.assertEqual(exceeded, string(residualName(residualBlock)), ...
        "The perturbation must violate exactly the targeted residual bound.");

      failures = checkInvariants(states, 1, k + 1, true);
      testCase.verifyEmpty(failures, join(failures, newline));
      testCase.verifyNotEqual(exitflag, 1, output.message);
    end

    function mehrotraIsUsedWhenItWorks(testCase)
      % On well-posed problems the safeguard should not be needed; it costs an extra solve per iteration.
      for name = ["strict", "fixedVariables", "infiniteRows"]
        p = knownAnswerLsqProblem(name, 1);
        [~, ~, ~, exitflag, output] = lsqConstrained(p.C, p.d, p.A, p.b, p.Aeq, p.beq, p.lb, p.ub);
        testCase.verifyEqual(exitflag, 1);
        testCase.verifyEqual(output.safeguardSteps, 0, name);
        testCase.verifyLessThanOrEqual(output.iterations, 25, name);
      end
    end
  end
end


function store = newStore()
  store = containers.Map("KeyType", "char", "ValueType", "any");
  store("states") = {};
end


function record(store, state)
  states = store("states");
  states{end+1} = state;
  store("states") = states; %#ok<NASGU> containers.Map is a handle; this updates the caller's map
end


function name = residualName(block)
  switch block
    case "dual", name = "normRd";
    case "primal", name = "normRp";
    case "equality", name = "normRe";
  end
end


function p = blockProblem()
  % Variables u (8, with bounds and inequalities) and w (2, with one equality on w(1) and no other constraint),
  % and C = blkdiag(Cu, I). In the solver's scaled variables the w block of C'*C is the identity and the equality
  % row is a unit vector, so the iterate hook can change one residual block without touching the others.
  rng(3, "twister");
  nu = 8;
  Cu = randn(16, nu);
  p.C = sparse(blkdiag(Cu, eye(2)));
  p.d = [randn(16, 1); 0.7; -0.4];
  p.A = [sparse(randn(3, nu)), sparse(3, 2)];
  p.b = [0.2; 0.3; 0.1];
  p.Aeq = sparse(1, nu + 1, 1, 1, nu + 2);
  p.beq = 0.3;
  p.lb = [-0.3*ones(nu, 1); -Inf; -Inf];
  p.ub = [0.3*ones(nu, 1); Inf; Inf];
  p.equalityVariable = nu + 1;
end


function [x, s, z, y] = perturbOnce(store, block, equalityVariable, x, s, z, y)
  % Applies one perturbation, the first time mu has fallen by 1e5 from its first observed value.
  mu = (s.'*z)/numel(s);
  if isnan(store("firstMu"))
    store("firstMu") = mu;
  end
  if ~isnan(store("perturbedAfter")) || mu > 1e-5*store("firstMu")
    return
  end
  store("perturbedAfter") = numel(store("states")); %#ok<NASGU> containers.Map is a handle
  delta = 1;
  switch block
    case "dual"
      % rd = H*x - c + G'*z + E'*y changes by E'*delta; nothing else changes.
      y(1) = y(1) + delta;
    case "primal"
      % rp = G*x + s - h changes by delta in the row whose multiplier is smallest, so mu barely changes.
      [~, row] = min(z);
      s(row) = s(row) + delta;
    case "equality"
      % re = E*x - e changes by delta. H(w,w) = I and E = e_w', so the change of y cancels the change in rd.
      x(equalityVariable) = x(equalityVariable) + delta;
      y(1) = y(1) - delta;
  end
end


function [failures, exceeded] = checkInvariants(states, seed, firstChecked, onlyAfterSteps)
  % Checks states(firstChecked:end). exceeded lists the residual blocks found outside their bound.
  % onlyAfterSteps = true skips iterates the solver did not step to (alpha = 0), which it merely inherited.
  if nargin < 4
    onlyAfterSteps = false;
  end
  BETA = 100;
  failures = strings(0,1);
  exceeded = strings(0,1);
  slack = 1e-9;
  for k = 1:numel(states)
    st = states{k};
    nb = st.neighborhood;
    where = sprintf("seed %d, %s iteration %d", seed, phaseName(st), st.iter);
    if st.iter == 0
      % Start of a phase: the bounds every later iterate of this phase is held to.
      mu0 = st.mu;
      ratio = struct("normRd", BETA*st.normRd/mu0, "normRp", BETA*st.normRp/mu0, "normRe", BETA*st.normRe/mu0);
      gamma = min(1e-3, 0.99*min(st.s.*st.z)/mu0);
    end
    if k < firstChecked || (onlyAfterSteps && st.iter > 0 && st.alpha == 0)
      continue
    end

    % The solver's neighborhood must be the documented one.
    solverRatio = struct("normRd", nb.ratioD, "normRp", nb.ratioP, "normRe", nb.ratioE);
    for name = ["normRd", "normRp", "normRe"]
      if abs(solverRatio.(name) - ratio.(name)) > 1e-9*max(ratio.(name), realmin)
        failures(end+1,1) = where + sprintf(": solver ratio for %s is %.6e, beta = 100 gives %.6e", name, ...
          solverRatio.(name), ratio.(name)); %#ok<AGROW>
      end
    end
    if abs(nb.gamma - gamma) > 1e-12*gamma || nb.gamma > 1e-3 || nb.gamma <= 0
      failures(end+1,1) = where + sprintf(": solver gamma %.3e, expected %.3e", nb.gamma, gamma); %#ok<AGROW>
    end

    if any(st.s <= 0) || any(st.z <= 0)
      failures(end+1,1) = where + ": s or z not strictly positive"; %#ok<AGROW>
    end
    if min(st.s.*st.z) < (1 - slack)*gamma*st.mu
      failures(end+1,1) = where + sprintf(": centrality %.3e < gamma*mu %.3e", min(st.s.*st.z), gamma*st.mu); %#ok<AGROW>
    end

    % Floors are at the level of the convergence tolerances. The dual floor is recomputed each iteration; the
    % step was accepted against the previous one.
    floorD = nb.floorD;
    if k > 1 && states{k-1}.isPhaseOne == st.isPhaseOne && st.iter > 0
      floorD = max(floorD, states{k-1}.neighborhood.floorD);
    end
    floors = struct("normRd", floorD, "normRp", nb.floorP, "normRe", nb.floorE);
    for name = ["normRd", "normRp", "normRe"]
      bound = max(ratio.(name)*st.mu, floors.(name));
      if st.(name) > (1 + 1e-6)*bound + 1e-14
        exceeded(end+1,1) = name; %#ok<AGROW>
        failures(end+1,1) = where + sprintf(": %s %.3e exceeds neighborhood bound %.3e", name, st.(name), bound); %#ok<AGROW>
      end
    end

    if st.iter > 0 && st.alpha > 0 && st.mu > (1 - 0.01*st.alpha)*st.prevMu*(1 + slack)
      failures(end+1,1) = where + sprintf(": mu %.6e not below (1 - 0.01*%.3g)*%.6e", st.mu, st.alpha, st.prevMu); %#ok<AGROW>
    end
  end
  exceeded = unique(exceeded);
end


function name = phaseName(state)
  if state.isPhaseOne
    name = "phase-1";
  else
    name = "main";
  end
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
