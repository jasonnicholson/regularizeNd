function [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub, ~, options)
% lsqConstrained solves sparse linear least squares problems with linear constraints. ::
%
%   x = lsqConstrained(C, d, A, b)
%   x = lsqConstrained(C, d, A, b, Aeq, beq)
%   x = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub)
%   x = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub, x0)
%   x = lsqConstrained(C, d, A, b, Aeq, beq, lb, ub, x0, options)
%   x = lsqConstrained(problem)
%   [x, resnorm, residual, exitflag, output, lambda] = lsqConstrained(___)
%
%% Inputs
%   **C**: Multiplier matrix, M-by-N. Sparse is recommended for large problems.
%
%   **d**: Constant vector with M elements.
%
%   **A**, **b**: Linear inequality constraints :math:`Ax \leq b`. A is Mineq-by-N. Rows with b = Inf are ignored. Pass []
%   when there are none.
%
%   **Aeq**, **beq**: Linear equality constraints :math:`A_{eq}x = b_{eq}`. Aeq is Meq-by-N. Pass [] when there are none.
%
%   **lb**, **ub**: Bounds :math:`lb \leq x \leq ub`. Use -Inf/Inf for unbounded elements, or pass [] for no bounds.
%   Elements with lb == ub are fixed and removed from the problem. A scalar is expanded to all N elements; note that
%   lsqlin instead applies a scalar bound to x(1) only.
%
%   All of C, d, A, b, Aeq, beq, lb, ub must be real numeric or logical; single and integer types are converted to
%   double. Complex values are rejected.
%
%   **x0**: Ignored. Accepted for compatibility with lsqlin; the interior-point method picks its own starting point.
%
%   **options**: An lsqConstrainedOptions object, for example lsqConstrainedOptions(MaxIterations=500), or [] for
%   the defaults. Its properties are validated when they are set:
%
%   - OptimalityTolerance (default=1e-8): Tolerance on the dual residual and the complementarity gap.
%   - ConstraintTolerance (default=1e-8): Tolerance on the constraint violation of each row.
%   - MaxIterations (default=200): Maximum interior-point iterations.
%   - Display (default="off"): "off"/"none", "final", or "iter". "-detailed" suffixes are accepted.
%
%   Any other kind of options argument is rejected. Settings written for lsqlin carry over by name: set the
%   properties with the same names.
%
%   Tolerances apply to the internally scaled problem described below, so they are relative: each constraint's violation
%   is compared with 1 + abs(its right-hand side), and the dual residual and the gap with the size of the solution's own
%   terms (``C'*C*x`` and ``x'*C'*C*x`` in scaled units), not with ``C'*d`` or the multipliers' forces, which can be far
%   larger and cancel at the solution. Meeting them is necessary for exitflag 1 but not sufficient: it bounds the
%   residuals, not the error in x, which on an ill-conditioned problem can be far larger. Exitflag 1 also needs the
%   verified, polished point described under Polishing, whose estimated error meets the error tolerance of every
%   variable. That tolerance is per variable, as in ODE solvers, in the units of x as given:
%
%   :math:`|x_i - x^*_i| \leq \text{rtol}\,|x_i| + \text{atol}`, with :math:`\text{rtol} = 100 \cdot`
%   OptimalityTolerance (1e-6 at the default) and :math:`\text{atol} = 10^{-3}\,\text{rtol}\,\max_j |x_j|`
%
%   (the maximum over the variables not fixed by lb == ub; atol/rtol is the ratio of ode45's defaults; rtol is at
%   least 1e3*eps). A variable within 1e-3 of the largest is held to rtol of its own size, which holds in any units of
%   the variables; a bound on the largest error relative to the largest variable would depend on the units. A
%   solution far smaller than the data suggest (below about sqrt(eps) of the size of the unconstrained-like solution,
%   when the data nearly cancel) cannot be resolved relative to its own size; it is held only in absolute terms, to
%   about rtol*sqrt(eps) of that size. This is usually reported as exitflag 2 ("verified only in absolute terms"),
%   but not always (see docs/lsqConstrained_spec.md, Known gaps).
%
%   **problem**: Struct with fields C, d, Aineq, bineq, Aeq, beq, lb, ub, x0, options (the fields of the lsqlin
%   problem struct; options is an lsqConstrainedOptions object or []). Missing fields are treated as empty.
%
%% Outputs
%   **x**: Solution, N-by-1. On exitflag -2, x is NaN when the infeasibility is evident from the data alone (for
%   example lb > ub or an all-zero row with a negative right-hand side); otherwise it is the best iterate of the
%   solve.
%
%   **resnorm**: Squared 2-norm of the residual, :math:`\lVert Cx - d \rVert_2^2`.
%
%   **residual**: :math:`Cx - d`.
%
%   **exitflag**:
%
%   - 1: Converged, and x verified: x is an exact optimality point of its active set (feasible, nonnegative
%     multipliers), and its estimated error meets the error tolerance of every variable (see options). When ``C'*C`` is
%     singular on the directions the active constraints leave free, x is one of the minimizers; the message says so
%     when the singularity shows in the error estimate (a column of zeros in C, for example, does not show).
%   - 2: The tolerances were met, or the iterations stopped at the limit of numerical precision with the
%     constraints satisfied, but x could not be verified to that accuracy. x is the most accurate point found. The
%     message gives the error estimate, when there is one, and the cause: C ill-conditioned on the free directions
%     (with a condition estimate), rounding from a residual or multipliers far larger than the solution's own terms,
%     an active set that could not be identified, or a solution so small that it was verified only in absolute terms.
%     Exitflag 2 is positive, but only exitflag 1 means verified: test exitflag == 1, not exitflag > 0.
%   - 0: Maximum iterations reached.
%   - -2: Problem is infeasible (see Infeasibility below).
%   - -8: Stopped without converging: numerical failure, or no further progress. The message gives the measures
%     reached and, where known, the reason (rounding, or what the phase-1 problem found about feasibility).
%
%   **output**: Struct with fields iterations, constrviolation (in the original units), firstorderopt,
%   algorithm, safeguardSteps (the number of iterations that used the safeguarded step instead of Mehrotra's), and
%   message (char).
%
%   **lambda**: Lagrange multipliers in a struct with fields ineqlin, eqlin, lower, and upper, using the same sign
%   convention as lsqlin: :math:`C^T(Cx-d) + A^T\lambda_{ineqlin} + A_{eq}^T\lambda_{eqlin} - \lambda_{lower} +
%   \lambda_{upper} = 0`. For a fixed variable (lb == ub) only lower - upper is unique; it is split so both are
%   nonnegative (lsqlin may instead return a signed value in either field).
%
%% Description
%   Solves:
%
%   :math:`\min\limits_{x} \frac{1}{2} \lVert Cx - d \rVert_2^2` subject to :math:`Ax \leq b`, :math:`A_{eq}x = b_{eq}`,
%   :math:`lb \leq x \leq ub`
%
%   lsqConstrained is the constrained solver provided with regularizeNd. If you have the Optimization Toolbox, lsqlin
%   is an industrial-grade general solver for the same problem; lsqConstrained aims to be competitive with it on
%   regularizeNd problems, without guarantees. Its argument order and outputs match lsqlin, so most lsqlin calls port
%   directly; the differences are the options (an lsqConstrainedOptions object), scalar bounds (above), and the
%   char/struct details of output. It is designed for the matrices produced by regularizeNdMatrices and
%   monotonicConstraint.
%
%   **Scaling.** The problem is solved in scaled units: each column of C is scaled to unit 2-norm (columns of zeros
%   are left alone), the data are divided by :math:`\tau = \lVert \tilde{C}^T d \rVert_\infty`, and every constraint
%   row is scaled to unit 2-norm. The scaled problem is the same for any rescaling of C, d, the rows of A and Aeq, or
%   the individual variables, so the iterations do not depend on those choices. The accuracy of x is still checked
%   in the units of x as given (see options).
%
%   **Units.** Because of that scaling, the interior-point iterates do not depend on the units of the variables. The
%   accuracy test of exitflag 1 does, for small variables, so the exitflag (1 or 2) and the number of iterations can
%   change with the units. Units change what the accuracy of exitflag 1 means for small variables: a variable within
%   1e-3 of the largest is held to ``100*OptimalityTolerance`` of its own size in any units, but a smaller one only to
%   1e-3 of that times the largest variable, and "largest" compares numbers in different units when the variables
%   have different units. With x = [speed in rpm (about 10000); angle in rad (about 0.1)], the angle is held only to
%   1e-5 rad, 1e-4 of its own size. When the variables have different units, rescale them to comparable magnitudes
%   before calling (Examples/a08_example_lsqConstrained_units.m shows how). regularizeNd's grid values share units
%   and need nothing. Constraint rows behave alike: a row whose right-hand side is far below 1 in its units
%   effectively has an absolute tolerance, since violations are compared with 1 + abs(rhs).
%
%   The iterations also run in units where the solution has size of order one, so that the "1 +" in the tolerances and
%   the loosening of the constraints (see Algorithm) are small compared with it. The size is first estimated from the
%   unconstrained-like starting point. That estimate is far too large when C is ill-conditioned or the constraints
%   hold the solution far from the unconstrained minimizer (by 1e5 to 1e9 in the tests, where it gave errors of 200
%   times the solution). So a pass that meets the tolerances with x below 1e-3 of the estimate, unverified, ends
%   there; a pass that ends unverified with x below half of it, or verified but only in absolute terms (x below
%   sqrt(eps) of it), is followed by another pass in the units of the x found, restarted from that x with fresh
%   slacks and with multipliers of the size of the gradient they must balance. At most five passes run, within
%   MaxIterations in total; the best result is returned (exitflag 1 over 2 over 0 over -8, the later pass on ties).
%
%   **Algorithm.** An infeasible-start primal-dual path-following interior-point method. Each iteration factors one
%   sparse symmetric matrix with the sparsity of :math:`C^TC + A^TA`: a Cholesky factorization without equality
%   constraints, an LDL factorization of the regularized KKT system with them. Every iterate stays in the neighborhood
%
%   :math:`\mathcal{N}(\gamma,\beta) = \{ s, z > 0,\; s_i z_i \geq \gamma\mu,\; \lVert r \rVert \leq \beta
%   (\lVert r_0 \rVert / \mu_0)\, \mu \}`, with :math:`\beta = 100` and :math:`\gamma \leq 10^{-3}`,
%
%   applied separately to the dual, inequality, and equality residuals r, and every step satisfies the sufficient
%   decrease condition :math:`\mu(\alpha) \leq (1 - 0.01\alpha)\mu`. Mehrotra's predictor-corrector direction is used
%   when it satisfies these conditions with a step of at least 0.1. Otherwise a safeguarded Newton step with centering
%   :math:`\sigma \in [0.05, 0.5]` is taken, with the longest step (by backtracking) that satisfies them.
%   output.safeguardSteps counts these.
%
%   The inequalities are loosened by half the ConstraintTolerance (at most 5e-7, relative to 1 + abs(h)) during the
%   iterations, so that constraint sets with no strict interior (an equality also written as two inequalities, a
%   slab narrower than the tolerance) have one; the loosened rows are met to within the rest of the tolerance.
%
%   **Polishing.** Every iterate that meets the tolerances is polished. A guessed active set (rows with
%   :math:`z_i > s_i`, then two other splits) is held as equalities and the equality-constrained problem is solved for
%   the change from the iterate, which picks the nearest solution and multipliers where they are not unique
%   (singular ``C'*C``, duplicated or dependent rows). Rows that the result violates beyond rounding are added and rows
%   with negative multipliers dropped, up to ten rounds; a row whose multiplier is negative only at the rounding level
%   is kept if releasing it moves x by less than the accuracy target (a degenerate row). The solve uses ``C'*C``, which
%   loses the directions where C is small compared with its largest singular value, so the result is refined against
%   C itself (the corrected seminormal equations of Bjorck: the residual :math:`C^T(Cx - d)` from C, corrected with
%   the ``C'*C`` factorization). The error estimate of each variable is the larger of what the refinement's corrections
%   leave and ten times the effect of perturbations of the size of the rounding in its residuals (eps times the
%   2-norm of the products each entry sums, the largest response over three pseudo-random sign patterns),
%   propagated through the same factorization. A polished point that is feasible, has nonnegative multipliers, and
%   meets the error tolerance of every variable gives exitflag 1; complementarity is then exact and the multipliers
%   of inactive constraints are exactly zero. Problems with only equality constraints are solved once and refined the
%   same way. Exact duplicate constraint rows are
%   removed before the solve and get zero multipliers.
%
%   **Convergence guarantee.** In exact arithmetic, if the problem is feasible then :math:`\mu_k \to 0` at least
%   linearly and the residuals go to zero at the same rate, so every tolerance is reached in finitely many iterations.
%   The argument: a feasible problem always has a solution (its objective is a convex quadratic bounded below on a
%   nonempty polyhedron), and its optimality conditions form a monotone linear complementarity problem. For such
%   problems, the safeguarded step stays in the neighborhood for every step length up to a positive constant that
%   depends on the problem, the starting point, and the parameters above, so every iteration reduces :math:`\mu` by a
%   fixed factor. Accepted Mehrotra steps reduce it by at least the factor 0.999. See S. J. Wright, Primal-Dual
%   Interior-Point Methods, SIAM, 1997 (the infeasible path-following algorithm and its extension to monotone LCPs and
%   convex QP), and Y. Zhang, SIAM J. Optim. 4 (1994), on infeasible methods for horizontal LCPs.
%
%   Not covered by the guarantee:
%
%   - Floating-point error, and the small regularization and iterative refinement in the linear solves. A residual
%     that already meets its tolerance never blocks a step, which absorbs this error. The accuracy of x is what the
%     polishing estimate certifies (exitflag 1) or reports (exitflag 2); with refinement against C it is typically
%     within a few times that of a backward-stable QR solve given the true active set.
%   - Active constraints whose multipliers are at the rounding level of the gradient, which happens when the residual
%     is very large compared with the solution's own terms: double precision cannot decide whether they are active,
%     and x can be wrong by the distance to the other choice. This is a known way to get an inaccurate exitflag 1
%     (measured: an error of 2e-3 on a problem whose residual was 1e12 times the solution's terms, where the reference
%     solve itself had an error of 1.5e-5). The specification (docs/lsqConstrained_spec.md, Known gaps) records
%     another, accepted as a deviation.
%   - The change of units between passes, and the choice among the passes' results.
%   - The stopping rules. The solve also stops when the progress measure has not improved by 10% in 10 iterations,
%     and at MaxIterations, both of which can end a run the theory says would converge (exitflag 2, -8, or 0).
%   - When the safeguarded step itself fails to find a step (only possible through rounding), a shorter Mehrotra
%     step is taken if one exists.
%   - The iteration count. The polynomial bounds in the references need a specific starting point that this code does
%     not use; the guarantee here is linear convergence with a problem-dependent rate.
%
%   **Infeasibility.** When the constraints cannot be satisfied, lsqConstrained solves a phase-1 problem that minimizes
%   the 2-norm of the constraint violations, each divided by 1 + abs(its right-hand side) (in the scaled units). That
%   problem is always feasible, so the guarantee above applies to it. By weak duality, its objective minus its
%   duality gap is a lower bound on its optimum. Near the tolerance the optimum is tiny (an infeasibility of 1e-6
%   has an optimum near 1e-12) and smaller than the gap left at the default tolerance, so phase 1 is solved again,
%   up to three more times, with a gap tolerance 1000 times below its objective. Exitflag -2 is returned only when
%   the bound exceeds
%   :math:`\text{tol} \cdot \sqrt{M_{ineq} + M_{eq} + N_{bounds}}`. A point satisfying every row to within
%   ConstraintTolerance would stay below it, so this proves, up to the dual residual of the phase-1 solve, that no
%   such point exists. Weighting each row by its own tolerance means one row with a huge right-hand side cannot
%   hide the infeasibility of the others. With only equality constraints, the least-squares violation from
%   lsqminnorm is used instead. On exitflag -2, lambda holds the multipliers of the main solve's best iterate, not
%   a certificate. When phase 1 cannot decide, the exitflag -8 message says what it found: a point within the
%   tolerance (so the problem is feasible and the main solve failed), or a violation above it that it could not
%   prove.
%
%% Example
%   ::
%
%    [Cfidelity, Lreg] = regularizeNdMatrices(x, xGrid, smoothness);
%    C = vertcat(Cfidelity, Lreg{:});
%    d = [y; zeros(size(C,1) - numel(y), 1)];
%    [A, b] = monotonicConstraint(xGrid);
%    yGrid = lsqConstrained(C, d, A, b, [], [], 0, Inf);   % monotonic and nonnegative
%
% See Also
%   lsqConstrainedOptions, lsqlin, lsqConstrainedAlternative, regularizeNdMatrices, monotonicConstraint

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root

  %% Parse and validate inputs
  if nargin == 1 && isstruct(C)
    if ~isscalar(C)
      error("lsqConstrained:invalidInput", "problem must be a scalar struct.");
    end
    [C, d, A, b, Aeq, beq, lb, ub, options] = unpackProblem(C);
  else
    if nargin < 2
      error("lsqConstrained:notEnoughInputs", "lsqConstrained requires at least C and d.");
    end
    if nargin < 3, A = []; end
    if nargin < 4, b = []; end
    if nargin < 5, Aeq = []; end
    if nargin < 6, beq = []; end
    if nargin < 7, lb = []; end
    if nargin < 8, ub = []; end
    if nargin < 10, options = []; end
  end

  C = validateMatrix(C, "C");
  if isempty(C)
    error("lsqConstrained:invalidC", "C must be a nonempty numeric matrix.");
  end
  [mC, n] = size(C);
  d = validateVector(d, "d");
  if numel(d) ~= mC
    error("lsqConstrained:sizeMismatch", "d must have size(C,1) = %d elements.", mC);
  end
  [A, b] = normalizeLinear(A, b, n, "A", "b");
  [Aeq, beq] = normalizeLinear(Aeq, beq, n, "Aeq", "beq");
  lb = normalizeBound(lb, n, -Inf, "lb");
  ub = normalizeBound(ub, n, Inf, "ub");
  opts = parseOptions(options);
  opts = addTestHooks(opts);

  if any(~isfinite(d)) || any(isnan(b)) || any(~isfinite(beq)) || any(isnan(lb)) || any(isnan(ub)) || ...
      any(~isfinite(nonzeros(C))) || any(~isfinite(nonzeros(A))) || any(~isfinite(nonzeros(Aeq)))
    error("lsqConstrained:nonFiniteData", "C, d, A, Aeq, and beq must be finite; b, lb, ub must not be NaN.");
  end

  lambda = struct("ineqlin", zeros(size(A,1),1), "eqlin", zeros(size(Aeq,1),1), ...
    "lower", zeros(n,1), "upper", zeros(n,1));

  %% Trivially infeasible data
  if any(lb > ub) || any(lb == Inf) || any(ub == -Inf) || any(b == -Inf)
    x = NaN(n,1);
    [resnorm, residual, exitflag, output] = infeasibleReturn(d, "Bounds or b are inconsistent (lb > ub, lb = Inf, ub = -Inf, or b = -Inf).", opts);
    return
  end

  %% Remove fixed variables (lb == ub)
  isFixed = lb == ub;
  free = reshape(find(~isFixed), [], 1);
  fixed = reshape(find(isFixed), [], 1);
  xFixed = reshape(lb(fixed), [], 1);
  nFree = numel(free);
  df = d - C(:, fixed)*xFixed;
  ineqRows = reshape(find(b < Inf), [], 1); % rows with b = Inf impose nothing
  bk = b(ineqRows) - A(ineqRows, fixed)*xFixed;
  ek = beq - Aeq(:, fixed)*xFixed;

  %% Scale to units where the solve is invariant to the scaling of C, d, A, and the variables
  % Columns: x(free) = D.*xc, so every column of C*diag(D) has unit 2-norm (columns of zeros keep D = 1).
  colNorm = safeNorms(C(:, free), 1);
  D = ones(nFree, 1);
  D(colNorm > 0) = 1./colNorm(colNorm > 0);
  Dm = spdiags(D, 0, nFree, nFree);
  Cs = C(:, free)*Dm;
  % Data: xc = tau*xs with tau = ||Cs'*df||_inf, the size of the unconstrained solution in these units, so the
  % scaled data, gradient, and solution are of order one.
  tau = norm(Cs.'*df, Inf);
  if ~(tau > 0) || ~isfinite(tau)
    tau = 1;
  end

  % Inequalities and equalities in scaled units, rows normalized to unit 2-norm. All-zero rows are dropped after
  % checking that each is satisfied on its own (0 <= b_i, or 0 == beq_i, to within ConstraintTolerance).
  [Ak, bk, rowScaleA, ineqRows, ok] = scaleRows(A(ineqRows, free)*Dm, bk/tau, ineqRows, false, opts.ConstraintTolerance);
  if ~ok
    x = NaN(n,1);
    [resnorm, residual, exitflag, output] = infeasibleReturn(d, "An inequality row is all zeros (after removing fixed variables) and has a negative right-hand side.", opts);
    return
  end
  eqRows = (1:size(Aeq,1)).';
  [Ek, ek, rowScaleE, eqRows, ok] = scaleRows(Aeq(:, free)*Dm, ek/tau, eqRows, true, opts.ConstraintTolerance);
  if ~ok
    x = NaN(n,1);
    [resnorm, residual, exitflag, output] = infeasibleReturn(d, "An equality row is all zeros (after removing fixed variables) and has a nonzero right-hand side.", opts);
    return
  end

  % Bounds become rows of G*xs <= h
  lbs = lb(free)./(tau*D);
  ubs = ub(free)./(tau*D);
  lbIdx = find(isfinite(lbs));
  ubIdx = find(isfinite(ubs));
  I = speye(nFree);
  G = [Ak; -I(lbIdx,:); I(ubIdx,:)];
  h = [bk; -lbs(lbIdx); ubs(ubIdx)];
  mA = numel(bk);
  mL = numel(lbIdx);

  % The error tolerance of each variable is stated in the caller's units (componentTolerance); the solve works in
  % units where x(free) = tau*D.*xs (times kappa, see interiorPoint).
  opts.unitScale = tau*D;

  ds = df/tau;
  H = sparse(Cs.'*Cs);
  H = (H + H.')/2;
  c = full(Cs.'*ds);

  %% Solve
  if nFree > 0
    % Rows that repeat another row exactly (after scaling) are redundant: only the tightest copy can be active, and
    % the multipliers of identical active rows are not unique, which defeats polishing. Solve without them and give
    % them zero multipliers.
    kept = nonDuplicateRows(G, h);
    [xs, zKept, y, info] = interiorPoint(H, c, ds.'*ds, G(kept, :), h(kept), Ek, ek, opts, Cs, ds);
    z = zeros(size(G, 1), 1);
    z(kept) = zKept;
  else
    xs = zeros(0,1); z = zeros(size(G,1),1); y = zeros(size(Ek,1),1);
    info = struct("exitflag", 1, "iterations", 0, "message", "All variables are fixed by lb == ub.", ...
      "safeguardSteps", 0, "complementarity", 0);
  end

  %% Map back to the original problem
  % x = tau*D.*xs. The objective is tau^2 times the scaled one, so every multiplier is tau times the scaled one,
  % divided by its row scale (general rows) or by D (bounds).
  x = zeros(n,1);
  x(free) = tau*(D.*xs);
  x(fixed) = xFixed;

  residual = full(C*x - d);
  resnorm = residual.'*residual;

  lambda.ineqlin(ineqRows) = tau*z(1:mA)./rowScaleA;
  lambda.lower(free(lbIdx)) = tau*z(mA + (1:mL))./D(lbIdx);
  lambda.upper(free(ubIdx)) = tau*z(mA + mL + 1:end)./D(ubIdx);
  lambda.eqlin(eqRows) = tau*y./rowScaleE;

  gradient = full(C.'*residual + A.'*lambda.ineqlin + Aeq.'*lambda.eqlin);
  if ~isempty(fixed)
    % Fixed variables carry the multiplier that balances the gradient, split so both are nonnegative.
    lambda.lower(fixed) = max(gradient(fixed), 0);
    lambda.upper(fixed) = max(-gradient(fixed), 0);
  end
  gradient = gradient - lambda.lower + lambda.upper;

  constrviolation = max([0; A*x - b; abs(Aeq*x - beq); lb - x; x - ub]);
  exitflag = info.exitflag;

  output = struct( ...
    "iterations", info.iterations, ...
    "constrviolation", full(constrviolation), ...
    "firstorderopt", norm(gradient, Inf), ...
    "algorithm", 'interior-point (lsqConstrained)', ...
    "safeguardSteps", info.safeguardSteps, ...
    "message", char(info.message));

  if opts.Display ~= "off"
    fprintf("lsqConstrained: %s\n", info.message);
  end
end


function [x, z, y, info] = interiorPoint(H, c, dd, G, h, E, e, opts, C, d)
  % Infeasible-start primal-dual path-following method, safeguarded Mehrotra predictor-corrector, for
  %   min 1/2 x'Hx - c'x   s.t.  Gx + s = h, s >= 0,  Ex = e
  % When the problem is least squares (H = C'*C, c = C'*d), C and d are given too: polishing then computes the
  % stationarity residual from C itself, which keeps the accuracy that forming C'*C loses (see polishAttempt).
  % Stationarity: Hx - c + G'z + E'y = 0, z >= 0, s.*z = 0. See the Description in the help text for the
  % neighborhood, step rules, and the convergence guarantee they provide.
  n = size(H,1);
  m = size(G,1);
  p = size(E,1);
  dd = full(dd); % phase 1 passes e'*W*e with a sparse W; a sparse scalar breaks sprintf in the messages

  normC = norm(c, Inf);
  % Equality residuals are measured row by row relative to each row's own right-hand side (rows have unit norm).
  rowTolE = 1 + abs(e);
  % The data are scaled so H has a unit diagonal (zero for columns of zeros) and the gradient is of order one, so
  % these regularizations are relative. Iterative refinement against the unregularized matrix removes their bias.
  deltaP = 1e-14;
  deltaE = 1e-14;

  if nargin < 10
    C = [];
    d = [];
  end

  info = struct("exitflag", 0, "iterations", 0, "message", "", "safeguardSteps", 0, "complementarity", 0);
  opts.kappa = 1; % units of the iterations relative to the scaled problem (see the starting point)

  %% No inequalities: one KKT solve
  if m == 0
    failure = "";
    try
      solve = opts.factorFn(H, E, deltaP, deltaE);
      sol = solve([c; e]);
    catch err
      sol = NaN(n + p, 1);
      failure = " " + string(err.message);
    end
    x = reshape(sol(1:n), [], 1);
    y = reshape(sol(n+1:end), [], 1);
    z = zeros(0,1);
    re = E*x - e;
    rd = H*x - c + E.'*y;
    primRes = max([0; abs(re)./rowTolE]);
    if ~all(isfinite(sol), "all")
      info.exitflag = -8;
      info.message = "Numerical failure solving the KKT system." + failure;
    elseif primRes > opts.ConstraintTolerance
      % Decide by the least achievable violation, not by the accuracy of this solve.
      violation = norm(E*lsqminnorm(E, e) - e);
      threshold = opts.ConstraintTolerance*norm(rowTolE);
      if violation > threshold
        info.exitflag = -2;
        info.message = sprintf("Equality constraints are inconsistent: the least violation achievable is " + ...
          "%.3e (2-norm), above the %.3e allowed by ConstraintTolerance.", violation, threshold);
      else
        info.exitflag = -8;
        info.message = "The equality constraints are consistent, but the KKT system could not be solved accurately.";
      end
    else
      % That solve used C'*C, which squares the condition number of C (measured: a 1.6e-4 error at cond(C) = 3e5,
      % where C itself determines x to 1e-11). Refine against C and estimate the error, as polishing does with no
      % inequalities (polishAttempt).
      accuracy = accuracyTarget(opts, dd);
      result = polishSolution(H, c, G, h, E, e, x, z, y, false(0, 1), opts, deltaP, deltaE, accuracy, C, d);
      if isempty(result)
        info.exitflag = -8;
        info.message = sprintf("The KKT system could not be solved accurately, which points to an " + ...
          "ill-conditioned problem: refinement against C did not give a point that satisfies the equalities to " + ...
          "rounding with a converged error estimate; the direct solve leaves a stationarity residual of %.1e " + ...
          "relative to the gradient (OptimalityTolerance %.0e).", norm(rd, Inf)/(1 + normC), ...
          opts.OptimalityTolerance);
      elseif result.errEst <= accuracy.target || result.singular
        [x, z, y, info] = acceptResult(result, info);
        info.message = replace(info.message, "Converged in 0 iterations (solution polished).", ...
          "Converged (equality-constrained least squares).");
      else
        [x, z, y, info] = finishLimited(result, info, opts);
      end
    end
    return
  end

  %% Starting point
  % x0 minimizes 1/2*x'Hx - c'x + START_PENALTY/2*||W0*(G*x - h)||^2 subject to E*x = e, with W0 = 1/max(1, |h|).
  % The penalty only keeps the solve well posed where H is singular and the constraints are not; it must stay far
  % below the curvature of the problem, because on a bound it acts as a ridge penalty toward the bound. (A weight of
  % 1e-4 pulled x0 of strongly smoothed monotone regularizeNd fits almost to zero, and the iterations then stalled
  % with exitflag -8 on the example in this help text.)
  START_PENALTY = 1e-10;
  w0 = 1./max(1, abs(h));
  W0 = START_PENALTY*spdiags(w0.^2, 0, m, m);
  try
    solve = opts.factorFn(H + G.'*W0*G, E, deltaP, deltaE);
    sol = solve([c + G.'*(W0*h); e]);
  catch err
    sol = NaN(n + p, 1);
    info.message = "Factorization failed computing the starting point: " + string(err.message);
  end
  if ~all(isfinite(sol), "all")
    x = NaN(n,1); z = NaN(m,1); y = NaN(p,1);
    info.exitflag = -8;
    if info.message == ""
      info.message = "Numerical failure computing the starting point.";
    end
    return
  end
  x = reshape(sol(1:n), [], 1);
  y = reshape(sol(n+1:end), [], 1);

  % Change units so the starting point has size of order one: x = kappa*u. The objective divides by kappa^2, the
  % constraint right-hand sides by kappa, and the multipliers come back multiplied by kappa. The size is estimated by
  % x0 and by the right-hand sides of the rows x0 violates (those must become active, so they bound the solution);
  % satisfied rows are ignored, so loose rows with huge right-hand sides do not distort it. The estimate can be far
  % from the size of the solution (by 1e10 in the tests); that is harmless, because the error bound that decides
  % convergence (finalizeIterate) is relative to the solution found.
  violated = h - G*x < 0;
  kappa = max([norm(x, Inf); abs(h(violated))]);
  if ~(kappa > 0) || ~isfinite(kappa)
    kappa = 1;
  end
  % When the solution is much smaller than kappa (C ill-conditioned, or the constraints holding the solution far
  % from the unconstrained minimizer), the iterations work in units where the solution is tiny, and every absolute
  % part of the tolerances (the 1 in 1 + |h|, the loosening relax) is huge compared with it: the iterations can meet
  % the tolerances with x wrong by far more than its own size, and polishing cannot identify the active set from
  % them. (Measured: starting points 1e5 to 1e9 times the solution, errors up to 200 times the solution with
  % exitflag 2, and 8e-2 with exitflag 1.) Then the units are changed to the size of the solution found and the
  % iterations continue, up to MAX_PASSES times:
  %   - a pass without a verified result restarts from its last interior iterate that met the tolerances, rescaled
  %     (pathFollowing ends such a pass as soon as it sees the solution is tiny, see RESCALE_EARLY);
  %   - a verified result smaller than the accuracy floor (accuracyTarget: such a solution is resolved only in
  %     absolute terms) restarts from that result in its own units, unless it is exactly zero.
  % Exitflag 1 in units of the solution ends the solve; otherwise the result with the best exitflag (order 1, 2, 0,
  % -8, -2; the later pass on ties) is kept.
  RESCALE_BELOW = 0.5;   % solution size, in units of kappa, below which an unverified pass changes the units
  MIN_RATIO = eps^2;     % smaller sizes are treated as zero (the rounding left of x = 0 with zero data: 6e-38)
  MAX_PASSES = 5;
  interior = [];
  xk = x/kappa;
  yk = y/kappa;
  chosen = [];
  absoluteOnly = []; % set when the chosen result is verified only in absolute terms (see below)
  for pass = 1:MAX_PASSES
    opts.mayRescale = pass < MAX_PASSES;
    opts.kappa = kappa;
    [xk, zk, yk, info] = pathFollowing(H, c/kappa, dd/kappa^2, G, h/kappa, E, e/kappa, opts, xk, yk, info, ...
      deltaP, deltaE, C, d/kappa, interior);
    result = info;
    result.complementarity = kappa^2*info.complementarity;
    candidate = struct("x", kappa*xk, "z", kappa*zk, "y", kappa*yk, "info", result);
    rank = @(flag) find([1 2 0 -8 -2] == flag, 1);
    % Ties go to the later pass (in better units), except over a result verified in absolute terms, which an
    % unverified later pass does not improve on.
    if isempty(chosen) || rank(candidate.info.exitflag) < rank(chosen.info.exitflag) ...
        || (rank(candidate.info.exitflag) == rank(chosen.info.exitflag) && isempty(absoluteOnly))
      chosen = candidate;
      absoluteOnly = [];
    end
    chosen.info.iterations = info.iterations;
    chosen.info.safeguardSteps = info.safeguardSteps;
    if info.iterations >= opts.MaxIterations
      break
    end
    if info.exitflag == 1
      ratio = norm(xk, Inf);
      target = accuracyTarget(opts, 0);
      % The solution is x = 0 when every row with a positive multiplier, and every equality, has right-hand side
      % exactly zero: x is then the rounding left of 0 (measured: 1e-17 to 1e-30), and rescaling by it made a
      % verified zero end with exitflag 2. Size alone does not tell: a solution of 2e-16 times the start on rows
      % with tiny nonzero right-hand sides is a real one (treating it as zero gave exitflag 1 with violations of
      % 8e-3).
      isZero = ~(ratio > MIN_RATIO) || (all(h(zk > 0) == 0) && all(e == 0));
      if ~(ratio < target.floor) || isZero || ~isfield(info, "errContract") ...
          || info.errContract <= target.target
        break % verified against the tolerance of x itself, or the solution is zero
      end
      % Verified only in absolute terms. Unless a pass in the units of x verifies it, report it as such (the
      % message is written after the last pass, with the final iteration count).
      chosen.info.exitflag = 2;
      absoluteOnly = struct("ratio", ratio, "factor", info.errContract/target.target, "target", target.target);
      interior = []; % restart from the verified point: its interior iterate can be far larger (the loosening)
      xk = xk/ratio;
      yk = yk/ratio;
    else
      if isempty(info.interior)
        break
      end
      ratio = norm(info.interior.x, Inf);
      if ~(ratio < RESCALE_BELOW) || ~(ratio > MIN_RATIO)
        break % already in the units of the solution, or the solution is zero
      end
      % Restart from the last interior iterate, rescaled, with fresh slacks and multipliers: its slacks belong to
      % the old loosened rows, which in the new units are violated by about relax/ratio (100 times the solution,
      % measured), so continuing from them failed.
      xk = info.interior.x/ratio;
      yk = info.interior.y/ratio;
    end
    kappa = kappa*ratio;
  end
  x = chosen.x;
  z = chosen.z;
  y = chosen.y;
  info = chosen.info;
  if ~isempty(absoluteOnly)
    info.message = sprintf("Stopped after %d iterations with x verified only in absolute terms: x is %.1e " + ...
      "times the size of the unconstrained-like starting point, and its error estimate is %.1f times its " + ...
      "tolerance (%s). Rounding limits the attainable accuracy: the constraints hold the solution far from the " + ...
      "unconstrained minimizer, so the residual and the multipliers are large compared with the solution's own " + ...
      "terms. Data in which the solution is not tiny compared with the unconstrained minimizer would help.", ...
      info.iterations, absoluteOnly.ratio, absoluteOnly.factor, toleranceText(absoluteOnly.target));
  end
  if isfield(info, "interior")
    info = rmfield(info, "interior");
  end
end


function [x, z, y, info] = pathFollowing(H, c, dd, G, h, E, e, opts, x, y, info, deltaP, deltaE, C, d, interior)
  % The interior-point iterations from the starting point x, y; the slacks and multipliers are set here, or taken
  % from interior (a continued pass in new units, see interiorPoint). On return, info.interior is the last interior
  % iterate that met the tolerances ([] if none did), for a continued pass.
  NEIGHBORHOOD_BETA = 100;  % residual-to-mu ratio may grow by at most this factor (beta >= 1)
  MEHROTRA_MIN_STEP = 0.1;  % shorter Mehrotra steps are replaced by a safeguarded step
  SIGMA_MIN = 0.05;         % centering of the safeguarded step is clamped to [SIGMA_MIN, SIGMA_MAX] in (0, 1)
  SIGMA_MAX = 0.5;
  STALL_WINDOW = 10;        % stop when the progress measure has not improved by 10% over this many iterations
  RESCALE_EARLY = 1e-3;     % an unverified iterate smaller than this ends the pass when interiorPoint may rescale
  n = size(H,1);
  m = size(G,1);
  normC = norm(c, Inf);
  tolC = opts.ConstraintTolerance;
  tolO = opts.OptimalityTolerance;
  rowTolH = 1 + abs(h);
  rowTolE = 1 + abs(e);
  % The iterations work with every inequality loosened by relax = half its tolerance, at most 5e-7 (relative to
  % 1 + |h|, so loose tolerances do not distort the problem). Constraint sets with no strict interior (an equality
  % also written as two opposing inequalities, a slab narrower than the tolerance) then have one; without it the two
  % slacks of such a pair are driven to zero with the residual, z./s overflows, and the iterations stall (measured:
  % most such problems with cond(C) >= 30 stopped with exitflag -8). The loosened rows must be met to within
  % primLimit = tolC - relax, so the original rows are met to within the tolerance; polishing uses the original rows.
  [primLimit, relax] = primalLimit(tolC);
  hIter = h + relax*rowTolH;
  % Start that dominates the solution scale (Wright's zeta start, adapted): zeta covers the largest violation at
  % x0, slacks are at least zeta, and every product s.*z equals zeta^2, so the start is perfectly centered.
  if isempty(interior)
    % The multipliers start at the size of the gradient they must balance when that is larger: after a change of
    % units the multipliers can be 1e5 times the solution (constraints holding it far from the unconstrained
    % minimizer), and from multipliers of size one the iterations stalled (measured: exitflag -8).
    s = hIter - G*x;
    zeta = max([1; -s]);
    s = max(s, zeta);
    zetaZ = max(zeta, norm(H*x - c + E.'*y, Inf));
    z = zeta*zetaZ./s;
  else
    % Continue from an interior iterate. The neighborhood below is set up afresh around it, so the convergence
    % argument applies from here as from any interior start.
    s = max(interior.s, realmin);
    z = max(interior.z, realmin);
  end
  accuracy = accuracyTarget(opts, dd);
  info.interior = [];

  if opts.Display == "iter"
    fprintf("\n%5s %14s %11s %11s %11s %9s %5s\n", "Iter", "Resnorm", "Primal inf", "Dual inf", "Compl gap", "Step", "Type");
  end

  % Neighborhood N(gamma, beta) of the infeasible-start path-following method (Wright 1997, ch. 6):
  %   s, z > 0,   s.*z >= gamma*mu,   ||r_k|| <= beta*(||r_0||/mu_0)*mu_k  for each residual block.
  % Every accepted step stays in N and satisfies mu(alpha) <= (1 - 0.01*alpha)*mu.
  mu0 = (s.'*z)/m;
  nb.gamma = min(1e-3, 0.99*min(s.*z)/mu0);
  nb.ratioD = NEIGHBORHOOD_BETA*norm(H*x - c + G.'*z + E.'*y)/mu0;
  nb.ratioP = NEIGHBORHOOD_BETA*norm(G*x + s - hIter)/mu0;
  nb.ratioE = NEIGHBORHOOD_BETA*norm(E*x - e)/mu0;
  % A residual that already meets its convergence tolerance never blocks a step. These floors absorb the error of
  % the regularized linear algebra, which the exact-arithmetic theory does not model.
  nb.floorP = primLimit*norm(rowTolH);
  nb.floorE = tolC*norm(rowTolE);
  stepType = "";
  prevMu = NaN;
  best = struct("merit", Inf, "x", x, "s", s, "z", z, "y", y, "primRes", Inf, "dualRes", Inf, "gapRes", Inf, ...
    "roundoff", 0);
  % Progress is measured by the tolerances until they are met, then by the error bound on x (finalizeIterate):
  % meeting the tolerances does not by itself make x accurate, so the iterations continue while the bound improves.
  final = []; % the most accurate point that met the tolerances, when the error bound has not been met yet
  firstIter = info.iterations; % a continued pass continues the iteration count
  lastProgress = firstIter;
  progressMerit = Inf;
  progressErr = Inf;
  progressMu = Inf;
  alpha = NaN;
  for iter = firstIter:opts.MaxIterations
    Hx = H*x;
    Gz = G.'*z;
    Ey = E.'*y;
    rd = Hx - c + Gz + Ey;
    rp = G*x + s - hIter;
    re = E*x - e;
    mu = (s.'*z)/m;
    fval = 0.5*(x.'*Hx) - c.'*x + 0.5*dd;
    [primRes, dualRes, gapRes, roundoff] = residualMeasures(rp, re, rd, s, z, x, Hx, Gz, Ey, ...
      max(normC, accuracy.normD), rowTolH, rowTolE);
    nb.floorD = tolO*(1 + norm(Hx, Inf));

    if opts.Display == "iter"
      fprintf("%5d %14.6e %11.3e %11.3e %11.3e %9.2e %5s\n", iter, 2*fval, primRes, dualRes, gapRes, alpha, stepType);
    end
    opts.observerFn(struct("iter", iter, "s", s, "z", z, "mu", mu, "prevMu", prevMu, "alpha", alpha, ...
      "stepType", stepType, "normRd", norm(rd), "normRp", norm(rp), "normRe", norm(re), "neighborhood", nb, ...
      "isPhaseOne", opts.isPhaseOne));

    info.iterations = iter;
    if ~all(isfinite([x; s; z; y]))
      [x, z, y, info] = finishWithBest(best, info, -8, "Numerical failure: iterates became non-finite.", final);
      return
    end

    solve = [];
    metTolerances = primRes <= primLimit && dualRes <= tolO && gapRes <= tolO;
    if metTolerances && opts.isPhaseOne
      % Phase 1 needs its objective and duality gap (for the infeasibility bound), not an accurate x.
      info.exitflag = 1;
      info.message = sprintf("Converged in %d iterations.", iter);
      info.complementarity = s.'*z;
      return
    end
    if metTolerances
      info.interior = struct("x", x, "s", s, "z", z, "y", y);
      [solve, failure] = factorIteration(H, G, E, s, z, m, opts, deltaP, deltaE);
      if isempty(solve)
        [x, z, y, info] = finishWithBest(best, info, -8, "Factorization failed: " + failure, final);
        return
      end
      result = finalizeIterate(H, c, G, h, E, e, x, s, z, y, rd, solve, opts, deltaP, deltaE, accuracy, C, d);
      if result.accepted
        [x, z, y, info] = acceptResult(result, info);
        return
      end
      if opts.mayRescale && norm(x, Inf) < RESCALE_EARLY
        % The solution is tiny in these units, so the absolute parts of the tolerances hide errors larger than it,
        % and further iterations only solve the loosened problem more precisely (measured: 35 more iterations, mu
        % down to 1e-48, polishing still failing). interiorPoint changes the units and restarts from here.
        [x, z, y, info] = finishLimited(result, info, opts);
        return
      end
      if isempty(final)
        % From here on, progress means a more accurate point: a smaller error estimate of a polished point, or a
        % smaller complementarity gap (from which polishing can identify the active set).
        lastProgress = iter;
        progressErr = Inf;
        progressMu = mu;
      end
      if isempty(final) || result.errEst < final.errEst || (~final.polished && result.polished)
        final = result;
      end
    end

    % Progress measure, and the best iterate for a stop before the tolerances are met. Near machine precision the
    % residuals stop improving and can drift upward.
    merit = max([primRes/primLimit; dualRes/tolO; gapRes/tolO]);
    if merit < best.merit
      best = struct("merit", merit, "x", x, "s", s, "z", z, "y", y, ...
        "primRes", primRes, "dualRes", dualRes, "gapRes", gapRes, "roundoff", roundoff);
    end
    if isempty(final)
      if merit < 0.9*progressMerit
        progressMerit = merit;
        lastProgress = iter;
      end
    elseif metTolerances
      if result.polished && result.errEst < 0.9*progressErr
        progressErr = result.errEst;
        lastProgress = iter;
      end
      if mu < 0.9*progressMu && gapRes > eps
        % (Below a relative gap of eps, a smaller mu changes nothing that polishing can use: measured, 150
        % iterations taking mu to 1e-56.)
        progressMu = mu;
        lastProgress = iter;
      end
    end
    if iter - lastProgress >= STALL_WINDOW
      if ~isempty(final)
        [x, z, y, info] = finishLimited(final, info, opts);
        return
      end
      [x, z, y, info] = finishStalled(best, info, opts, primLimit);
      if best.primRes <= primLimit
        % The tolerances were not met, but the constraints are: rounding in the Newton directions can stop the
        % iterations with the active set already clear. Polishing solves for that active set directly.
        [solveBest, ~] = factorIteration(H, G, E, best.s, best.z, m, opts, deltaP, deltaE);
        if ~isempty(solveBest)
          rdBest = H*best.x - c + G.'*best.z + E.'*best.y;
          result = finalizeIterate(H, c, G, h, E, e, best.x, best.s, best.z, best.y, rdBest, solveBest, opts, ...
            deltaP, deltaE, accuracy, C, d);
          if result.accepted
            [x, z, y, info] = acceptResult(result, info);
          elseif info.exitflag == 2
            [x, z, y] = deal(result.x, result.z, result.y);
            info.complementarity = result.complementarity;
            info.message = info.message + " " + limitCause(result);
          end
        end
      end
      info = confirmInfeasibility(info, best, G, h, E, e, opts);
      return
    end
    if iter == opts.MaxIterations
      break
    end

    %% Factor the reduced KKT matrix (unless done above for the error bound)
    if isempty(solve)
      [solve, failure] = factorIteration(H, G, E, s, z, m, opts, deltaP, deltaE);
      if isempty(solve)
        [x, z, y, info] = finishWithBest(best, info, -8, "Factorization failed: " + failure, final);
        return
      end
    end

    residuals = struct("d", rd, "p", rp, "e", re);
    alpha = 0;
    stepType = "none";

    %% Affine-scaling predictor: estimates how much centering is needed
    [~, ~, dsA, dzA] = newtonStep(solve, G, s, z, rd, rp, re, s.*z, n);
    alphaA = min(maxStep(s, dsA), maxStep(z, dzA));
    muAff = ((s + alphaA*dsA).'*(z + alphaA*dzA))/m;
    sigma = (muAff/mu)^3;

    %% Mehrotra predictor-corrector direction, accepted only if it takes a long step inside N
    if opts.useMehrotra
      rc = s.*z + dsA.*dzA - sigma*mu;
      [dx, dy, ds, dz] = newtonStep(solve, G, s, z, rd, rp, re, rc, n);
      if ~all(isfinite([dx; dy; ds; dz]))
        [x, z, y, info] = finishWithBest(best, info, -8, "Numerical failure computing the search direction.", final);
        return
      end
      alpha = neighborhoodStep(H, G, E, s, z, dx, dy, ds, dz, residuals, mu, m, nb);
      stepType = "M";
    end

    %% Safeguard: the path-following (Newton) direction with centering sigma in [SIGMA_MIN, SIGMA_MAX], whose
    %% step length inside N is bounded below by a positive constant (Wright 1997, ch. 6)
    if alpha < MEHROTRA_MIN_STEP
      sigmaSafe = min(max(sigma, SIGMA_MIN), SIGMA_MAX); % max/min ignore NaN, giving SIGMA_MIN
      [dxS, dyS, dsS, dzS] = newtonStep(solve, G, s, z, rd, rp, re, s.*z - sigmaSafe*mu, n);
      if ~all(isfinite([dxS; dyS; dsS; dzS]))
        [x, z, y, info] = finishWithBest(best, info, -8, "Numerical failure computing the search direction.", final);
        return
      end
      alphaS = neighborhoodStep(H, G, E, s, z, dxS, dyS, dsS, dzS, residuals, mu, m, nb);
      if alphaS > 0 || alpha == 0
        [dx, dy, ds, dz, alpha] = deal(dxS, dyS, dsS, dzS, alphaS);
        stepType = "S";
        info.safeguardSteps = info.safeguardSteps + 1;
      end
    end
    alpha = opts.stepFn(alpha, iter);
    prevMu = mu;

    x = x + alpha*dx;
    y = y + alpha*dy;
    s = s + alpha*ds;
    z = z + alpha*dz;
    [x, s, z, y] = opts.iterateFn(x, s, z, y);
    % Tiny steps need no separate check: they cannot improve the progress measure by 10%, so the stall test above
    % stops the loop.
  end

  if ~isempty(final)
    [x, z, y, info] = finishLimited(final, info, opts);
    info.message = sprintf("Maximum iterations (%d) reached. ", opts.MaxIterations) + info.message;
    return
  end
  [x, z, y, info] = finishWithBest(best, info, 0, sprintf( ...
    "Maximum iterations (%d) reached. Primal inf %.2e, dual inf %.2e, gap %.2e (tolerances: constraints %.0e, " + ...
    "optimality %.0e). Increase MaxIterations, or loosen the tolerances.", opts.MaxIterations, best.primRes, ...
    best.dualRes, best.gapRes, tolC, tolO));
  info = confirmInfeasibility(info, best, G, h, E, e, opts);
end


function accuracy = accuracyTarget(opts, dd)
  % What exitflag 1 promises about x, in the iteration units (H has a unit diagonal, x0 has size of order one):
  %   target  rtol: 100 times the OptimalityTolerance (1e-6 at the default), and never below what double precision
  %           can show; the error tolerance of each variable is componentTolerance
  %   floor   x is measured relative to max(||x||_inf, floor): a solution smaller than sqrt(eps) times the starting
  %           estimate is treated as zero, and resolved to target*floor in absolute terms
  %   normD   ||d||, whose cancellation in forming c = C'*d limits the attainable accuracy
  %   weights the caller's units of each variable per iteration unit ([] when the units are the iteration units)
  accuracy = struct("target", relativeTolerance(opts), "floor", sqrt(eps), "normD", sqrt(max(dd, 0)), ...
    "weights", []);
  if isfield(opts, "unitScale") && ~isempty(opts.unitScale)
    accuracy.weights = opts.unitScale*opts.kappa;
  end
end


function rtol = relativeTolerance(opts)
  % The relative error tolerance of x for exitflag 1: 100 times the OptimalityTolerance (1e-6 at the default), and
  % never below what double precision can show.
  rtol = max(1e3*eps, 100*opts.OptimalityTolerance);
end


function text = toleranceText(rtol)
  % How the error tolerance of x is described in messages.
  text = sprintf("%.0e of each variable's size (100 times OptimalityTolerance), or %.0e of the largest variable " + ...
    "for variables near zero", rtol, 1e-3*rtol);
end


function [tol, contract] = componentTolerance(x, accuracy)
  % Error tolerance of each variable, in iteration units: the sum form of ODE solvers,
  %   |error(i)| <= rtol*|x(i)| + atol,   atol = ABS_FRACTION*rtol*max(|x|)   in the caller's units,
  % which is relative far from zero and absolute near zero; equivalently, the error of x(i) relative to
  % |x(i)| + ABS_FRACTION*max(|x|). A bound that holds for every variable holds in any units of the variables (for
  % those that rtol governs), which a bound on the largest error relative to the largest variable does not.
  % ABS_FRACTION is the ratio of ode45's defaults: a variable within 1e-3 of the largest is resolved to rtol of its
  % own size, a smaller one to rtol*1e-3 of the largest. contract is that tolerance; tol adds, for a solution
  % smaller than accuracy.floor in the iteration units (treated as zero, see accuracyTarget), rtol*floor, which
  % interiorPoint resolves by a change of units.
  ABS_FRACTION = 1e-3;
  x = abs(x);
  if isempty(accuracy.weights)
    absPart = ABS_FRACTION*accuracy.target*max([x; 0]);
  else
    absPart = ABS_FRACTION*accuracy.target*max([accuracy.weights.*x; 0])./accuracy.weights;
  end
  contract = accuracy.target*x + absPart;
  tol = contract;
  if ~(max([x; 0]) >= accuracy.floor)
    tol = tol + accuracy.target*accuracy.floor;
  end
end


function ratio = weightedError(err, tol)
  % Largest error relative to its tolerance (an error of zero meets a tolerance of zero).
  r = err./tol;
  r(err == 0) = 0;
  ratio = max([r(:); 0]);
end


function [solve, failure] = factorIteration(H, G, E, s, z, m, opts, deltaP, deltaE)
  % Factors the reduced KKT matrix H + G'*diag(z./s)*G (with the equalities). Returns [] and the message on failure.
  failure = "";
  try
    solve = opts.factorFn(H + G.'*spdiags(z./s, 0, m, m)*G, E, deltaP, deltaE);
  catch err
    solve = [];
    failure = string(err.message);
  end
end


function result = finalizeIterate(H, c, G, h, E, e, x, s, z, y, rd, solve, opts, deltaP, deltaE, accuracy, C, d)
  % Decides whether an iterate that meets the tolerances gives an accurate x. Meeting the tolerances bounds the
  % residuals, but not the error in x: a constraint with a tiny multiplier and a small slack is invisible to the gap
  % test, and the error is the residual amplified by the inverse curvature on the directions the active constraints
  % leave free. So exitflag 1 needs a polished point (polishSolution): an exact KKT point for a guessed active set,
  % checked for feasibility and multiplier signs, whose iterative refinement converged to within the target.
  % Otherwise result.accepted is false and result describes the best point found and what limited it. When the
  % curvature on the free directions is at the level of the regularization (numerically singular), x is not
  % unique: any minimizer is a solution, and a polished point is accepted with a note.
  n = size(H, 1);
  p = size(E, 1);
  normH = max(norm(H, 1), realmin);
  scale = max(norm(x, Inf), accuracy.floor);
  slack = abs(h - G*x);
  nuIp = inverseNorm(solve, n, p);
  floorIp = roundingFloor(accuracy.normD, c, H*x, G.'*z, E.'*y);
  % A rough bound for the unpolished iterate, used only to describe a failure: residual forces times the inverse
  % curvature, and for each row the smaller of its slack and the displacement its multiplier causes.
  errIp = max([norm(rd, Inf)*nuIp; min(slack, z*nuIp); floorIp*nuIp])/scale;
  result = struct("accepted", false, "x", x, "z", z, "y", y, "complementarity", s.'*z, "polished", false, ...
    "errEst", errIp, "errContract", errIp, "floorPart", floorIp*nuIp/scale, "condEst", nuIp*normH, ...
    "singular", false);
  guesses = {z > s, z*nuIp > slack, z > 1e4*s};
  disagreement = 0;
  for k = 1:numel(guesses)
    if any(cellfun(@(g) isequal(g, guesses{k}), guesses(1:k-1)))
      continue
    end
    [polished, disagreement] = polishSolution(H, c, G, h, E, e, x, z, y, guesses{k}, opts, deltaP, deltaE, ...
      accuracy, C, d, disagreement);
    if isempty(polished)
      continue
    end
    if polished.errEst <= accuracy.target || polished.singular
      polished.accepted = true;
      result = polished;
      return
    end
    if ~result.polished || polished.errEst < result.errEst
      result = polished;
    end
  end
end


function [x, z, y, info] = acceptResult(result, info)
  x = result.x;
  z = result.z;
  y = result.y;
  info.exitflag = 1;
  info.complementarity = result.complementarity;
  info.errEst = result.errEst;
  info.errContract = result.errContract;
  note = "";
  if result.polished
    note = " (solution polished)";
  end
  info.message = sprintf("Converged in %d iterations%s.", info.iterations, note);
  if result.singular
    info.message = info.message + sprintf(" x is not unique: C'*C is singular (condition estimate %.1e) on " + ...
      "the directions the active constraints leave free, so x is one of the minimizers; C*x, the residual, and " + ...
      "the objective are unique.", result.condEst);
  end
end


function [x, z, y, info] = finishLimited(result, info, opts)
  % The tolerances were met, but the error bound on x was not, and further iterations did not improve it. Exitflag 2,
  % with the bound and its cause.
  x = result.x;
  z = result.z;
  y = result.y;
  info.exitflag = 2;
  info.complementarity = result.complementarity;
  accuracy = relativeTolerance(opts);
  if result.polished
    info.message = sprintf("Met the tolerances in %d iterations, but x is determined only to about %.1f " + ...
      "times its error tolerance (estimate; the tolerance is %s), so its relative accuracy is about %.1e. ", ...
      info.iterations, result.errEst/accuracy, toleranceText(accuracy), result.errEst) + limitCause(result);
  else
    info.message = sprintf("Met the tolerances in %d iterations, but the accuracy of x could not be verified: " + ...
      "polishing could not split the constraints near the solution into active and inactive ones consistently " + ...
      "(nearly active constraints with nearly zero multipliers, nearly dependent constraint rows, or C so " + ...
      "ill-conditioned that the iterates do not show the active set). x is the last interior iterate, and its " + ...
      "error is not known: meeting the tolerances bounds the residuals, not the error in x, which can be large " + ...
      "when C is ill-conditioned. Tightening OptimalityTolerance may help.", info.iterations);
  end
end


function message = limitCause(result)
  % Plain-language cause of an error bound on x that could not be met.
  WELL_CONDITIONED = 1e6; % condition estimate of C'*C below which C (about 1e3) is not the cause
  if result.floorPart >= 0.1*result.errEst && result.condEst < WELL_CONDITIONED
    message = sprintf("Cause: Rounding limits the attainable accuracy. C is well conditioned on the " + ...
      "directions the active constraints leave free (C'*C condition estimate %.1e), but the residual or the " + ...
      "multipliers are large compared with the solution's own terms, and their rounding in double precision moves " + ...
      "x by that much. Data in which the constraints do not hold the solution far from the unconstrained " + ...
      "minimizer would help.", result.condEst);
  elseif result.floorPart >= 0.1*result.errEst
    message = sprintf("Cause: the problem is ill-conditioned. C'*C restricted to the directions the " + ...
      "active constraints leave free has condition number about %.1e (so C about %.1e), and rounding error in " + ...
      "double precision is amplified by that much; large residuals or multipliers compared with the solution add " + ...
      "to it. Better-posed data helps: stronger regularization (smoothness), or removing nearly redundant " + ...
      "variables.", result.condEst, sqrt(result.condEst));
  else
    message = sprintf("Cause: the active set could not be pinned down. Some constraints are nearly " + ...
      "active with multipliers too small to identify them, and C'*C is ill-conditioned on the directions they " + ...
      "leave free (condition estimate %.1e), so their remaining slack moves x. A tighter OptimalityTolerance " + ...
      "may help.", result.condEst);
  end
end


function [nu, direction] = inverseNorm(solve, n, p)
  % Estimate of ||M11||_1, where M11 is the leading n-by-n block of the inverse of the factored KKT matrix: the
  % largest displacement of x (infinity norm) per unit force, i.e. 1/(smallest curvature on the free directions).
  % M11 is symmetric, so the 1- and infinity-norms agree. Higham's estimator (normest1) needs a few solves.
  % direction is M11 times the estimator's maximizing vector: a direction of near-least curvature.
  direction = zeros(n, 1);
  if n == 0
    nu = 0;
    return
  end
  function Y = apply(flag, X)
    switch flag
      case "dim"
        Y = n;
      case "real"
        Y = 1;
      otherwise
        Y = zeros(n, size(X, 2));
        for col = 1:size(X, 2)
          sol = solve([X(:, col); zeros(p, 1)]);
          Y(:, col) = sol(1:n);
        end
    end
  end
  state = warning("off", "all");
  restore = onCleanup(@() warning(state));
  try
    [nu, ~, direction] = normest1(@apply, 2);
  catch
    nu = Inf;
  end
  if ~isfinite(nu)
    nu = Inf;
  end
end


function floorValue = roundingFloor(normD, c, Hx, Gz, Ey)
  % Absolute rounding floor of the stationarity residual: eps times the largest term it is computed from (including
  % ||d||, whose cancellation in forming c = C'*d is lost before the solve starts).
  floorValue = eps*max([normD; norm(c, Inf); norm(Hx, Inf); norm(Gz, Inf); norm(Ey, Inf)]);
end


function [result, disagreement] = polishSolution(H, c, G, h, E, e, x, z, y, active, opts, deltaP, deltaE, ...
    accuracy, C, d, disagreement)
  % Solution polishing (as in OSQP), with active-set refinement: hold the guessed active set as equalities and solve
  % the equality-constrained problem (polishAttempt); then add rows it violates and drop rows with negative
  % multipliers, and solve again, up to MAX_ROUNDS times. The result is a KKT point within the tolerances (primal
  % feasible, nonnegative multipliers, small dual residual), so complementarity is exact and inactive multipliers
  % are exactly zero, together with the error estimate from its refinement. Returns [] when no round gives one.
  MAX_ROUNDS = 10;
  n = size(H, 1);
  rowTolH = 1 + abs(h);
  rowTolE = 1 + abs(e);
  absG = abs(G);
  absE = abs(E);
  rowNormG = full(sum(absG, 2));
  rowNormE = full(sum(absE, 2));
  % Opposite rows (G(j,:) = -G(i,:): a slab, or both bounds of one variable) are never held together: when the slab
  % is narrower than the tolerance both look active, and holding both makes the solve inconsistent (measured:
  % multipliers of 1e7 and errors of 2e-3). The side with the larger interior-point multiplier is held. Its
  % partner's violation then counts only beyond the tolerance (relative to its own terms), so constraints that are
  % inconsistent by less than the tolerance still converge.
  m = size(G, 1);
  opposite = oppositeRows(G);
  hasOpposite = opposite > 0;
  partner = false(m, 1); % released because its opposite row is held
  % disagreement: half the shift of a failed release test, here or in an earlier guess at the same iterate; a floor
  % on the error of whatever is accepted after it.
  if nargin < 17
    disagreement = 0;
  end
  result = [];
  tried = {};
  for attemptNo = 1:MAX_ROUNDS
    both = false(m, 1);
    both(hasOpposite) = active(hasOpposite) & active(opposite(hasOpposite));
    if any(both)
      index = (1:m).';
      zOpposite = zeros(m, 1);
      zOpposite(hasOpposite) = z(opposite(hasOpposite));
      release = both & (z < zOpposite | (z == zOpposite & index > opposite));
      active(release) = false;
      partner = partner | release;
    end
    heldPartner = false(m, 1);
    heldPartner(hasOpposite) = partner(hasOpposite) & active(opposite(hasOpposite));
    if any(cellfun(@(t) isequal(t, active), tried))
      return % the refinement is cycling
    end
    tried{end+1} = active; %#ok<AGROW>
    attempt = polishAttempt(H, c, G, h, E, e, active, opts, deltaP, deltaE, rowTolH, rowTolE, x, [y; z(active)], ...
      C, d, accuracy);
    if isempty(attempt)
      return
    end
    % A polished point is an exact KKT point of its active set, so any row it violates beyond rounding belongs in
    % the active set (a violation just under ConstraintTolerance can still move x by far more, through the inverse
    % curvature). Rounding is measured by the terms G*x - h is computed from, not by 1 + |h|: in units where the
    % solution is tiny, the 1 would hide violations as large as the solution itself (measured: the wrong active set,
    % and an 8e-2 error with exitflag 1).
    negative = active & attempt.zRaw < 0;
    % Each row's terms include the size of the solution itself (its largest component, times the row's 1-norm):
    % a row with h = 0 whose own variables are zero at the solution has terms of rounding size, and the rounding in
    % x would count as a violation of it (measured: one equality x1 = 0 ended with exitflag -8).
    % A row's value is also known only to within its 1-norm times the absolute error estimate of x (at an exact zero
    % solution x is rounding noise of about 1e-30, and its held rows miss by as much).
    xScale = norm(attempt.x, Inf);
    rowTerms = absG*abs(attempt.x) + abs(h) + rowNormG*xScale;
    % Capped at the accuracy target: a larger error estimate (an ill-conditioned problem) must not excuse rows
    % violated by that much (measured: exitflag 1 with constraint violations of 1e-2 at cond(C) 1e12).
    xUncertainty = 0;
    if isfinite(attempt.errAbs)
      xUncertainty = min(attempt.errAbs, accuracy.target*max(xScale, accuracy.floor));
    end
    roundTol = max(1e3*eps*rowTerms, rowNormG*xUncertainty);
    violated = ~active & attempt.violation > roundTol ...
      & ~(heldPartner & attempt.violation <= opts.ConstraintTolerance*rowTerms);
    % The held rows and the equalities must hold to rounding too. A guess can hold rows that cannot all hold (both
    % sides of a slab narrower than the tolerance, or the lower and upper bound of one variable, when the iterates
    % do not show which side is active); the regularized solve then splits the difference, and in units where the
    % solution is tiny the 1 + |h| of the tolerances hid it (measured: a 1% inconsistency accepted with exitflag 1,
    % error 6e-2). They may miss by ConstraintTolerance relative to their own terms, with no "1 +" (so constraints
    % that are inconsistent by less than the tolerance still converge). Held rows that miss by more are released,
    % and the next round adds back the side that is violated; equalities that miss by more end the polishing.
    termsE = absE*abs(attempt.x) + abs(e) + rowNormE*xScale;
    if any(abs(E*attempt.x - e) > max(max(1e3*eps, opts.ConstraintTolerance)*termsE, rowNormE*xUncertainty))
      return
    end
    heldTol = max(roundTol, opts.ConstraintTolerance*rowTerms);
    heldOff = active & abs(attempt.violation) > heldTol;
    if any(heldOff)
      active = active & ~heldOff;
      continue
    end
    if attempt.ok && ~any(negative) && ~any(violated)
      attempt.errVec = max(attempt.errVec, disagreement);
      attempt.errVec = max([attempt.errVec, heldMissError(attempt, E, e, active, ...
        1e3*eps*[termsE; rowTerms(active)]), attempt.moreRounding()], [], 2);
      result = polishedResult(attempt, H, c, E, active, n, deltaP, accuracy, C);
      return
    end
    if ~any(negative) && ~any(violated)
      return
    end
    noisy = negative & attempt.zRaw >= -attempt.multiplierTol;
    if attempt.ok && ~any(violated) && isequal(negative, noisy)
      % Only multipliers at rounding level are negative: rows that are degenerate (zero multiplier in exact
      % arithmetic), or rows whose sign double precision cannot decide. Release them and see whether x moves. If it
      % moves less than the target, or less than twice the released point's own error estimate (the released problem
      % can be far worse conditioned: measured, 3.5e-5 against 4e-15 held, on a problem whose solution is also the
      % unconstrained minimizer), the sign does not matter for x and the held point stands. (Tolerating the
      % rounding level without this test accepted wrong active sets, with errors up to 0.5.)
      released = polishAttempt(H, c, G, h, E, e, active & ~noisy, opts, deltaP, deltaE, rowTolH, rowTolE, x, ...
        [y; z(active & ~noisy)], C, d, accuracy);
      if ~isempty(released) && isfinite(released.errAbs) && isfinite(attempt.errAbs)
        shiftVec = abs(released.x - attempt.x);
        shift = max([shiftVec; 0]);
        withinOwnError = all(shiftVec <= 2*released.errVec);
        if all(shiftVec <= componentTolerance(attempt.x, accuracy)) || withinOwnError
          if ~withinOwnError
            attempt.errVec = max(attempt.errVec, shiftVec);
          end
          attempt.errVec = max(attempt.errVec, disagreement);
          attempt.errVec = max([attempt.errVec, attempt.moreRounding(), heldMissError(attempt, E, e, active, ...
            1e3*eps*[termsE; rowTerms(active)])], [], 2);
          attempt.zRaw = max(attempt.zRaw, 0);
          result = polishedResult(attempt, H, c, E, active, n, deltaP, accuracy, C);
          return
        end
        % The held and released points are the same point in exact arithmetic (the rows are degenerate) or not
        % (wrong signs); either way, one of them is wrong by at least half the shift, which their own estimates did
        % not show (measured: estimates of 1e-10 and 1e-8, shift 1.3e-6). Whatever is accepted later carries it.
        disagreement = max(disagreement, shift/2);
      end
    end
    active = (active & ~negative) | violated;
  end
end


function err = heldMissError(attempt, E, e, active, rounding)
  % Displacement of each variable caused by the amount the held rows and the equalities miss at the polished point.
  % They are allowed to miss by up to ConstraintTolerance relative to their own terms (polishSolution), and that
  % moves x through the inverse of the held rows, which the refinement does not see (measured: rows with zero
  % multipliers missed by 1.2e-8, moving a variable of 0.012 by 1.4e-8, 1e-6 of its size, with an estimate of 8e-7).
  n = numel(attempt.x);
  miss = [E*attempt.x - e; attempt.violation(active)];
  err = zeros(n, 1);
  if isempty(miss) || all(abs(miss) <= rounding)
    return % missed by rounding only: the refinement and rounding estimates cover it
  end
  sol = attempt.solve([zeros(n, 1); miss]);
  err = abs(sol(1:n));
  if ~all(isfinite(err))
    err = Inf(n, 1);
  end
end


function result = polishedResult(attempt, H, c, E, active, n, deltaP, accuracy, C)
  % The polished point of an attempt that passed the checks, with its error estimate (relative to x). When the
  % estimate misses the target, the inverse curvature on the free directions, from the polishing factorization,
  % gives the condition estimate for the message; curvature at the level of the regularization means the problem is
  % numerically singular there (x not unique).
  % errEst is the largest error relative to its variable's tolerance, times rtol (so errEst <= rtol is the test,
  % and for variables governed by rtol it is their relative error); errContract the same without the allowance
  % for a solution that is zero in the iteration units (componentTolerance).
  [tol, contract] = componentTolerance(attempt.x, accuracy);
  errEst = accuracy.target*weightedError(attempt.errVec, tol);
  errContract = accuracy.target*weightedError(attempt.errVec, contract);
  normH = max(norm(H, 1), realmin);
  nu = NaN;
  singular = false;
  floorPart = 0;
  if errEst > accuracy.target
    [nu, direction] = inverseNorm(attempt.solve, n, size(E, 1) + nnz(active));
    % Singular (x not unique) only when C itself annihilates that direction to rounding. Curvature at the level of
    % the regularization alone is not enough: a full-rank C with cond(C) = 3e7 has cond(C'*C) = 1e15, and calling it
    % singular accepted errors up to 1.3 with exitflag 1 (where a QR solve gets 1e-8).
    singular = nu >= 0.1/deltaP && annihilated(H, C, direction, normH);
    floorAbs = roundingFloor(accuracy.normD, c, attempt.Hx, attempt.Gz, attempt.Ey)*nu;
    floorPart = accuracy.target*weightedError(repmat(floorAbs, n, 1), tol);
  end
  result = struct("accepted", false, "x", attempt.x, "z", max(attempt.zRaw, 0), "y", attempt.y, ...
    "complementarity", 0, "polished", true, "errEst", errEst, "errContract", errContract, ...
    "floorPart", floorPart, "condEst", nu*normH, "singular", singular);
end


function tf = annihilated(H, C, v, normH)
  % True when the problem has no curvature along v beyond rounding: ||C*v|| (or sqrt(v'*H*v) without C) at most
  % 1e4*eps times ||C|| ||v||, with ||C|| estimated by sqrt(||H||_1).
  normV = norm(v);
  if ~(normV > 0) || ~all(isfinite(v))
    tf = false;
    return
  end
  if isempty(C)
    curvature = sqrt(max(v.'*(H*v), 0));
  else
    curvature = norm(C*v);
  end
  tf = curvature <= 1e4*eps*sqrt(normH)*normV;
end


function attempt = polishAttempt(H, c, G, h, E, e, active, opts, deltaP, deltaE, rowTolH, rowTolE, x0, w0, C, d, ...
    accuracy)
  % One polishing solve with the rows in active held as equalities, followed by iterative refinement.
  %
  % Base point. The solve is for the change from the interior-point iterate x0 and its multipliers w0 of the held
  % rows. Where the answer is not unique, the regularized solve picks the smallest change, so it stays near the
  % interior iterate: x when C'*C is singular on the free directions (x then stays inside the set of minimizers,
  % instead of moving along it into inactive constraints), and the multipliers when the held rows are linearly
  % dependent (duplicate rows, an equality also written as two inequalities; the least-norm split can be negative,
  % the one closest to w0 is not). With a unique answer the base point makes no difference.
  %
  % Accuracy. The solve uses C'*C, and forming C'*C rounds away directions where C has small singular values
  % relative to its largest: for a strongly smoothed regularizeNd fit, the low-frequency directions (measured: a
  % relative curvature of 1e-13 along the constant vector, so a 4e-3 error after one solve). Refinement computes the
  % stationarity residual from C itself, C'*(C*x - d), which does not lose those directions, and corrects x with the
  % same factorization (the corrected seminormal equations of Bjorck). Each step reduces the error by about the
  % factor that forming C'*C lost, so a few steps recover the accuracy C supports. The size of the corrections, and
  % how fast they shrink, give the error estimate errAbs (absolute, infinity norm): a correction far below the
  % accuracy target ends the refinement; a contracting sequence leaves about the next correction; corrections that
  % stagnate are the noise left in x; corrections that grow above the target give errAbs = Inf.
  % Returns [] if the solve fails.
  REFINE_STEPS = 6;
  ROUND_SAFETY = 10;
  n = size(H, 1);
  m = size(G, 1);
  p = size(E, 1);
  attempt = [];
  EA = [E; G(active, :)];
  eA = [e; h(active)];
  gradient = @(x) stationarityGradient(H, c, C, d, x);
  try
    solve = opts.factorFn(H, EA, deltaP, deltaE);
    sol = solve([-(gradient(x0) + EA.'*w0); eA - EA*x0]);
  catch
    return
  end
  if ~all(isfinite(sol), "all")
    return
  end
  xP = x0 + reshape(sol(1:n), [], 1);
  multipliers = w0 + reshape(sol(n+1:end), [], 1);
  % The estimate is per variable (errVec), against each variable's own tolerance (componentTolerance); the sizes
  % and ratios that steer it are measured relative to those tolerances. A per-variable estimate uses the larger of
  % the last two corrections, so that one component that happens to be small in one correction is not trusted.
  errVec = Inf(n, 1);
  previous = Inf;
  previousVec = Inf(n, 1);
  previousRatio = 0; % the initial solve counts as contracting
  multiplierNoise = Inf;
  for step = 1:REFINE_STEPS
    correction = solve([-(gradient(xP) + EA.'*multipliers); eA - EA*xP]);
    if ~all(isfinite(correction))
      errVec = Inf(n, 1);
      break
    end
    xP = xP + correction(1:n);
    multipliers = multipliers + correction(n+1:end);
    multiplierNoise = norm(correction(n+p+1:end), Inf);
    correctionVec = abs(correction(1:n));
    tolP = componentTolerance(xP, accuracy);
    size_ = weightedError(correctionVec, tolP);
    recentVec = correctionVec;
    if isfinite(previous)
      recentVec = max(correctionVec, previousVec);
    end
    if size_ <= 1e-3
      errVec = correctionVec; % far below what is asked for
      if previousRatio >= 0.5 && isfinite(previous)
        errVec = 10*recentVec; % unless it follows corrections that did not contract (see below)
      end
      break
    end
    ratio = size_/previous;
    stepRatio = ratio;
    if ratio < 0.5 && previousRatio < 0.5
      ratio = max(ratio, previousRatio);
      errVec = max(correctionVec, ratio*previousVec)*ratio/(1 - ratio); % what is left after contracting steps
    elseif ratio < 0.5
      % One small correction after corrections that did not contract is the noise they had, not convergence
      % (measured: corrections of 1e-6, then one of 1e-8 by chance, an estimate of 1e-8 for an error of 1e-6).
      errVec = 10*recentVec;
    elseif ratio > 2 && size_ > 1
      errVec = Inf(n, 1); % growing, and above the tolerance: diverging
      break
    else
      errVec = 10*max(correctionVec, min(previousVec, 2*correctionVec)); % stagnating: the noise left in x
    end
    previous = size_;
    previousVec = correctionVec;
    previousRatio = stepRatio;
  end
  % Active rows on a single variable (bounds, and rows that act as one) hold exactly: x = x0 + dx carries the
  % rounding of x0, which sits on the loosened rows and can be far larger than the solution (measured: a held lower
  % bound violated by 4e-7 of the solution).
  heldBounds = find(active & (sum(G ~= 0, 2) == 1));
  if ~isempty(heldBounds)
    [row, col, value] = find(G(heldBounds, :));
    xP(col) = h(heldBounds(row))./value;
    % Such a variable is exact (up to the rounding of the bound) when the active set is right.
    errVec(col) = min(errVec(col), eps*abs(xP(col)));
  end
  % Rounding. A converged refinement can still be biased by the rounding in the gradient it drives to zero, and
  % its corrections do not show that (measured: estimates of 6e-7 with errors of 5e-5 when the residual is large).
  % Propagate a perturbation of the size of that rounding, with fixed pseudo-random signs, through the same
  % factorization: eps times the terms of r = C*x - d, mapped by C' (which damps it on the directions where C is
  % small, as it damps the real rounding there), plus eps times the terms of C'*r and of the multipliers' forces.
  % Ten times the result bounds the error from rounding in practice; it enters errAbs when larger.
  % The same solve gives the rounding level of the held rows' multipliers: a multiplier of a degenerate row (zero
  % in exact arithmetic) comes out as rounding of either sign, and dropping it for that sign makes the refinement
  % cycle (measured: -1e-12 against a largest multiplier of 0.3). polishSolution tests such rows by releasing them.
  multiplierTol = 0;
  moreRounding = @() Inf(n, 1);
  if all(isfinite(errVec))
    [errRound, multRound] = roundingError(H, c, C, d, EA, eA, xP, multipliers, solve, 1);
    errVec = max(errVec, ROUND_SAFETY*errRound);
    moreRounding = @() ROUND_SAFETY*roundingError(H, c, C, d, EA, eA, xP, multipliers, solve, [2 3]);
    multiplierTol = ROUND_SAFETY*max(multRound, multiplierNoise);
  else
    errVec = Inf(n, 1);
  end
  errAbs = max([errVec; 0]);
  yP = reshape(multipliers(1:p), [], 1);
  zP = zeros(m, 1);
  zP(active) = reshape(multipliers(p+1:end), [], 1);
  HxP = H*xP;
  GzP = G.'*zP;
  EyP = E.'*yP;
  % Same measures as the interior-point iterations (see residualMeasures); a negative multiplier is a force on x of
  % that size, so it is measured like the dual residual.
  absDual = norm(gradient(xP) + GzP + EyP, Inf);
  dualRes = absDual/(1 + norm(HxP, Inf));
  violation = G*xP - h;
  primRes = max([0; max(violation, 0)./rowTolH; abs(E*xP - e)./rowTolE]);
  signRes = max([0; -zP])/(1 + norm(HxP, Inf));
  attempt = struct("x", xP, "y", yP, "zRaw", zP, "violation", violation, "Hx", HxP, "Gz", GzP, "Ey", EyP, ...
    "errAbs", errAbs, "errVec", errVec, "moreRounding", moreRounding, "multiplierTol", multiplierTol, ...
    "solve", solve, ...
    "ok", primRes <= opts.ConstraintTolerance && dualRes <= opts.OptimalityTolerance ...
      && signRes <= opts.OptimalityTolerance);
end


function [err, errMultipliers] = roundingError(H, c, C, d, EA, eA, x, w, solve, patterns)
  % Size of the error in each variable that rounding in the refinement residuals causes (see polishAttempt), from
  % solves with a perturbation of that size and fixed pseudo-random signs: the stationarity residual, and the
  % residual of the held rows, eA - EA*x, whose rounding the inverse of the held rows amplifies (at a vertex it
  % alone fixes x; measured: a 4e-3 error from nearly dependent held rows, with the stationarity part alone
  % estimating 1e-14).
  % One sign pattern can leave the response small by cancellation, for one variable or for all of them (measured:
  % one pattern accepted points with errors of 1.0e-6 and 8e-7 of the tolerance's size that three patterns
  % rejected, in a 2e4-problem campaign), so the estimate of each variable is the largest over three patterns
  % (polishAttempt solves pattern 1 for every attempt and patterns 2 and 3 only for a point that is about to be
  % accepted: all three for every attempt added 13% to a 250x250 regularizeNd fit). No floor from the other
  % variables: errors are not uniform in any units (measured: a floor of a tenth of the largest, in the scaled
  % units, was 1e4 times the error of a variable whose column of C was 1e-4 of the others').
  SAMPLES = numel(patterns);
  n = numel(x);
  constants = [0.6180339887498949, 0.4142135623730951, 0.7320508075688772]; % frac of golden ratio, sqrt 2, sqrt 3
  % Each residual entry is a sum of products; its rounding is modelled as eps times the 2-norm of the products (the
  % random-walk model of rounding, Higham and Mary 2019), not their 1-norm, the worst case (measured: the 1-norm
  % overestimated the error of single variables 100-fold, so per-variable tolerances failed on accurate points).
  sq = @(M) M.^2;
  forces = sq(EA).'*sq(w(:)); % w(:): with no held rows w can be 0-by-0, and the product would be 1-by-0
  if isempty(C)
    termsG = eps*sqrt(sq(H)*sq(x) + sq(c) + forces);
  else
    r = C*x - d;
    termsR = eps*sqrt(sq(C)*sq(x) + sq(d));
    termsG = eps*sqrt(sq(C).'*sq(r) + forces);
  end
  termsE = eps*sqrt(sq(EA)*sq(x) + sq(eA(:)));
  rhs = zeros(n + numel(eA), SAMPLES);
  for k = 1:SAMPLES
    signs = @(len) 1 - 2*(mod((1:len).'*constants(patterns(k)), 1) < 0.5);
    if isempty(C)
      dg = termsG.*signs(n);
    else
      dg = C.'*(termsR.*signs(numel(d))) + termsG.*signs(n);
    end
    rhs(:, k) = [full(dg); full(termsE.*signs(numel(eA)))];
  end
  if nargin(solve) >= 2
    sol = solve(rhs, false); % one solve for all patterns, unrefined
  else
    sol = zeros(size(rhs)); % a solver from a test hook: one column at a time
    for k = 1:SAMPLES
      sol(:, k) = solve(rhs(:, k));
    end
  end
  err = max(abs(sol(1:n, :)), [], 2);
  errMultipliers = max([0; reshape(abs(sol(n+1:end, :)), [], 1)]);
  if ~all(isfinite(err)) || ~isfinite(errMultipliers)
    err = Inf(n, 1);
    errMultipliers = Inf;
  end
end


function g = stationarityGradient(H, c, C, d, x)
  % Gradient of the objective, H*x - c; from C and d when available (C'*(C*x - d)), which avoids the rounding of
  % C'*C.
  if isempty(C)
    g = H*x - c;
  else
    g = C.'*(C*x - d);
  end
end


function limited = atPrecisionLimit(primRes, dualRes, gapRes, roundoff, tolC, tolO)
  % Exitflag 2: the constraints satisfied, and the dual residual and gap within 1000 times the larger of their
  % tolerance and the rounding floor of the dual residual.
  % The rounding floor counts up to 1e-5, so the measures stay below 1e-2: with a floor near 1 (measured: dual
  % residual 4) nothing is left to call a precision limit.
  floorO = max(tolO, min(roundoff, 1e-5));
  limited = primRes <= tolC && dualRes <= 1e3*floorO && gapRes <= 1e3*floorO;
end


function message = precisionMessage(iterations, primRes, dualRes, gapRes, roundoff, tolO)
  message = sprintf("Stopped at the limit of numerical precision after %d iterations; constraints satisfied. " + ...
    "Primal inf %.2e, dual inf %.2e, gap %.2e.", iterations, primRes, dualRes, gapRes) + roundoffNote(roundoff, tolO);
end


function note = roundoffNote(roundoff, tolO)
  % Explains a precision limit: the stationarity residual cannot be computed more accurately than rounding in its
  % largest term allows.
  note = "";
  if roundoff > 1e-3*tolO
    note = sprintf(" Rounding limits the attainable accuracy: the data and constraint-force terms (||d||, C'*d, " + ...
      "the multipliers) are %.1e times larger than C'*C*x, because the residual or the multipliers are large " + ...
      "compared with the solution. The dual residual cannot fall much below %.1e.", roundoff/eps, roundoff);
  end
end


function [primLimit, relax] = primalLimit(tolC)
  % The iterations loosen every inequality by relax (relative to 1 + |h|; see pathFollowing), so the loosened rows
  % must be met to within primLimit for the original rows to be met to within tolC.
  relax = 0.5*min(tolC, 1e-6);
  primLimit = tolC - relax;
end


function info = confirmInfeasibility(info, best, G, h, E, e, opts)
  % When the solve ends with the constraints unsatisfied, decide feasibility with the phase-1 problem.
  if opts.isPhaseOne || best.primRes <= primalLimit(opts.ConstraintTolerance)
    return
  end
  [confirmed, message] = phaseOneInfeasible(G, h, E, e, opts);
  if confirmed
    info.exitflag = -2;
    info.message = message;
  else
    info.message = info.message + message; % what phase 1 found, when it could not decide
  end
end


function [infeasible, message] = phaseOneInfeasible(G, h, E, e, opts)
  % Phase-1 least squares problem over v = [x; t], with each violation weighted by its own row tolerance
  % wH = 1./(1 + |h|), wE = 1./(1 + |e|):
  %   min 1/2*||wH.*t||^2 + 1/2*||wE.*(E*x - e)||^2   s.t.  G*x - t <= h
  % It is always feasible with a strict interior. At its optimum, z = wH.^2.*t >= 0 and y = wE.^2.*(E*x - e) satisfy
  %   G'*z + E'*y = 0   and   h'*z + e'*y = -(||wH.*t||^2 + ||wE.*(E*x - e)||^2),
  % a Farkas certificate whenever the optimum is nonzero. A point violating every row by at most tol times its row
  % tolerance has objective <= (m + p)*tol^2/2, so a larger optimum proves infeasibility. The weights keep one row
  % with a huge right-hand side from loosening the test for the others.
  [m, n] = size(G);
  p = size(E, 1);
  wH = 1./(1 + abs(h));
  wE = 1./(1 + abs(e));
  WE2 = spdiags(wE.^2, 0, p, p);
  H1 = blkdiag(E.'*WE2*E, spdiags(wH.^2, 0, m, m));
  c1 = [E.'*(WE2*e); zeros(m, 1)];
  G1 = [G, -speye(m)];
  opts1 = opts;
  opts1.isPhaseOne = true;
  opts1.Display = "off";
  opts1.unitScale = []; % the phase-1 variables are [x; t], in iteration units
  threshold = opts.ConstraintTolerance*sqrt(m + p);
  infeasible = false;
  % The phase-1 optimum can be far smaller than the duality gap left at the default OptimalityTolerance (an
  % infeasibility of 1e-6 has an optimum near 1e-12), and then the bound below proves nothing; the objective itself
  % only approaches the optimum as the gap closes. So when the objective is above the threshold but the bound is
  % not, solve again with a gap tolerance 1000 times below the objective, up to MAX_ATTEMPTS times.
  MAX_ATTEMPTS = 4;
  for attempt = 1:MAX_ATTEMPTS
    [v, ~, ~, info1] = interiorPoint(H1, c1, e.'*WE2*e, G1, h, sparse(0, n + m), zeros(0, 1), opts1);
    if ~ismember(info1.exitflag, [1 2])
      message = " Phase 1 (least constraint violation) did not converge, so feasibility is undecided.";
      return
    end
    x = v(1:n);
    t = v(n+1:end);
    y = E*x - e;
    objective = 0.5*(norm(wH.*t)^2 + norm(wE.*y)^2);
    % Weak duality: the phase-1 optimum is at least the objective here minus the duality gap s'*z, so this is a
    % lower bound that a loosely converged phase-1 solve cannot inflate.
    lowerBound = objective - info1.complementarity;
    if lowerBound > 0.5*threshold^2
      infeasible = true;
      message = sprintf("Problem is infeasible: the least weighted violation achievable is at least %.3e " + ...
        "(2-norm, each row relative to 1 + |its right-hand side|), above the %.3e allowed by " + ...
        "ConstraintTolerance.", sqrt(2*lowerBound), threshold);
      return
    end
    if objective <= 0.5*threshold^2
      message = sprintf(" Phase 1 found a point violating the constraints by only %.3e (weighted 2-norm), " + ...
        "within the %.3e allowed, so the problem is feasible; the main solve failed to converge.", ...
        sqrt(2*objective), threshold);
      return
    end
    % Gap measure of phase 1: s'*z/(1 + v'*H1*v), with v'*H1*v = 2*objective.
    opts1.OptimalityTolerance = max(eps, 1e-3*objective/(1 + 2*objective));
  end
  message = sprintf(" The constraints appear infeasible (least weighted violation about %.3e, above the %.3e " + ...
    "allowed), but phase 1 could not prove it: its duality gap stayed at %.1e.", sqrt(2*objective), threshold, ...
    info1.complementarity);
end


function [x, z, y, info] = finishWithBest(best, info, exitflag, message, final)
  % Returns the best iterate or, when a point already met the tolerances (final), that point.
  x = best.x;
  z = best.z;
  y = best.y;
  info.complementarity = best.s.'*best.z;
  if nargin >= 5 && ~isempty(final)
    x = final.x;
    z = final.z;
    y = final.y;
    info.complementarity = final.complementarity;
    message = message + sprintf(" Returned the last point that met the tolerances (error bound on x about %.1e).", ...
      final.errEst);
  end
  info.exitflag = exitflag;
  info.message = message;
end


function [x, z, y, info] = finishStalled(best, info, opts, primLimit)
  % No further progress before the tolerances were met. Return the best iterate. Exitflag 2 only if it is within
  % 1000x of the tolerances (or of the rounding floor, when that is larger), which is what the precision of the
  % linear algebra produces; anything worse is reported as not converged.
  tolC = opts.ConstraintTolerance;
  tolO = opts.OptimalityTolerance;
  if atPrecisionLimit(best.primRes, best.dualRes, best.gapRes, best.roundoff, primLimit, tolO)
    exitflag = 2;
    message = precisionMessage(info.iterations, best.primRes, best.dualRes, best.gapRes, best.roundoff, tolO);
  else
    exitflag = -8;
    if best.primRes > primLimit
      reason = "Stopped making progress with constraints unsatisfied. ";
    else
      reason = "Stopped making progress before converging. ";
    end
    message = sprintf(reason + "Primal inf %.2e, dual inf %.2e, gap %.2e (tolerances: constraints %.0e, " + ...
      "optimality %.0e).", best.primRes, best.dualRes, best.gapRes, tolC, tolO) + roundoffNote(best.roundoff, tolO);
  end
  if min(tolC, tolO) < 1e3*eps
    message = message + sprintf(" The tolerances requested (%.0e) are close to or below the precision of double " + ...
      "arithmetic (eps = %.1e) and may not be reachable.", min(tolC, tolO), eps);
  end
  [x, z, y, info] = finishWithBest(best, info, exitflag, message);
end


function [primRes, dualRes, gapRes, roundoff] = residualMeasures(rp, re, rd, s, z, x, Hx, Gz, Ey, normC, ...
    rowTolH, rowTolE)
  % Convergence measures in the current (scaled) units, where H has a unit diagonal and x is of order one:
  %   primRes  largest constraint violation, each row relative to 1 + |its right-hand side|
  %   dualRes  stationarity residual relative to 1 + ||H*x||, the size of the curvature term at the solution: an
  %            error of dualRes in the gradient moves x by about dualRes/(smallest curvature), relative to x
  %   gapRes   duality gap s'*z relative to 1 + x'*H*x, the size of the solution's own objective term
  %   roundoff the precision floor of dualRes: eps times the largest term that rd is computed from
  solutionScale = 1 + norm(Hx, Inf);
  primRes = max([0; abs(rp)./rowTolH; abs(re)./rowTolE]);
  dualRes = norm(rd, Inf)/solutionScale;
  gapRes = (s.'*z)/(1 + abs(x.'*Hx));
  roundoff = eps*max([normC; norm(Hx, Inf); norm(Gz, Inf); norm(Ey, Inf)])/solutionScale;
  [primRes, dualRes, gapRes, roundoff] = deal(full(primRes), full(dualRes), full(gapRes), full(roundoff));
end


function [dx, dy, ds, dz] = newtonStep(solve, G, s, z, rd, rp, re, rc, n)
  % Solves the linearized KKT system with s and z eliminated:
  %   (H + G'*W*G) dx + E'dy = -rd - G'*((z.*rp - rc)./s),   E dx = -re
  rhs = [-rd - G.'*((z.*rp - rc)./s); -re];
  sol = solve(rhs);
  dx = reshape(sol(1:n), [], 1);
  dy = reshape(sol(n+1:end), [], 1);
  ds = -rp - G*dx;
  dz = (-rc - z.*ds)./s;
end


function alpha = neighborhoodStep(H, G, E, s, z, dx, dy, ds, dz, r, mu, m, nb)
  % Largest step (by backtracking) that keeps the iterate in the neighborhood N(gamma, beta) and gives
  % sufficient decrease mu(alpha) <= (1 - 0.01*alpha)*mu. Residuals are linear in alpha, r(alpha) = r + alpha*J,
  % where J is evaluated from the computed direction, so the checks use the actual (not idealized) residuals.
  % Returns 0 if no step of at least 1e-12 qualifies.
  J.d = H*dx + G.'*dz + E.'*dy;
  J.p = G*dx + ds;
  J.e = E*dx;
  alpha = min(1, 0.995*min(maxStep(s, ds), maxStep(z, dz)));
  while alpha >= 1e-12
    sa = s + alpha*ds;
    za = z + alpha*dz;
    muA = (sa.'*za)/m;
    if all(sa > 0) && all(za > 0) ...
        && muA <= (1 - 0.01*alpha)*mu ...
        && min(sa.*za) >= nb.gamma*muA ...
        && norm(r.d + alpha*J.d) <= max(nb.ratioD*muA, nb.floorD) ...
        && norm(r.p + alpha*J.p) <= max(nb.ratioP*muA, nb.floorP) ...
        && norm(r.e + alpha*J.e) <= max(nb.ratioE*muA, nb.floorE)
      return
    end
    alpha = 0.9*alpha;
  end
  alpha = 0;
end


function alpha = maxStep(v, dv)
  idx = dv < 0;
  if any(idx)
    alpha = min(1, min(-v(idx)./dv(idx)));
  else
    alpha = 1;
  end
end


function opposite = oppositeRows(G)
  % opposite(i) = j when G(j,:) = -G(i,:) to within 1e-12 (rows have unit norm): a slab, or both bounds of a
  % variable. The two sides of a slab can be scaled differently in the data, and the scaling to unit norm then
  % rounds them differently (measured: entries differing in the last digit). Candidates by a hash of each row (two
  % fixed pseudo-random projections, oriented so that a row and its opposite get nearly the same key), sorted, then
  % compared with their neighbors within the key tolerance: O(nnz(G)) plus a sort, whatever the rows' overlap.
  ROW_TOL = 1e-12;
  m = size(G, 1);
  opposite = zeros(m, 1);
  if m < 2
    return
  end
  n = size(G, 2);
  probe = [sin((1:n).'*0.7368 + 0.25), cos((1:n).'*1.3519 + 0.5)];
  keyTol = ROW_TOL*sum(abs(probe), 1); % largest key change from a change of ROW_TOL in each entry
  keys = full(G*probe);
  flip = keys(:, 1) < 0 | (keys(:, 1) == 0 & keys(:, 2) < 0);
  oriented = keys;
  oriented(flip, :) = -oriented(flip, :);
  [~, order] = sort(oriented(:, 1));
  sortedKeys = oriented(order, :);
  for a = 1:m - 1
    i = order(a);
    for b = a + 1:m
      if sortedKeys(b, 1) - sortedKeys(a, 1) > 2*keyTol(1)
        break
      end
      j = order(b);
      if flip(i) ~= flip(j) && opposite(i) == 0 && opposite(j) == 0 ...
          && abs(sortedKeys(b, 2) - sortedKeys(a, 2)) <= 2*keyTol(2) ...
          && norm(G(i, :) + G(j, :), Inf) <= ROW_TOL
        opposite(i) = j;
        opposite(j) = i;
      end
    end
  end
end


function kept = nonDuplicateRows(G, h)
  % Logical index of the rows of G*x <= h to keep: of each group of identical rows of G (rows are already scaled to
  % unit norm, so identical means the same constraint direction), only the one with the smallest h.
  m = size(G, 1);
  kept = true(m, 1);
  if m < 2
    return
  end
  % Candidate groups by a hash of each row (two fixed pseudo-random projections), then exact comparison.
  n = size(G, 2);
  probe = [sin((1:n).'*0.7368 + 0.25), cos((1:n).'*1.3519 + 0.5)];
  keys = full(G*probe);
  [~, order] = sortrows([keys, h]);
  sortedKeys = keys(order, :);
  first = 1;
  for k = 2:m + 1
    if k <= m && isequal(sortedKeys(k, :), sortedKeys(first, :))
      continue
    end
    if k - first > 1
      group = order(first:k-1); % sorted by h within equal keys, so group(1) has the smallest h
      for j = 2:numel(group)
        if isequal(G(group(j), :), G(group(1), :))
          kept(group(j)) = false;
        end
      end
    end
    first = k;
  end
end


function solve = factorKkt(K, E, deltaP, deltaE)
  % Factors [K E'; E 0] with small regularization and returns a solver with iterative refinement against the
  % unregularized matrix. If the factorization fails, or a solve with it fails or is not finite (K can be singular,
  % e.g. along directions with no curvature and no constraints; the rows of E can be linearly dependent), the
  % regularization is increased relative to the largest diagonal entry of K and the solve is repeated; refinement
  % removes most of the resulting bias.
  n = size(K,1);
  p = size(E,1);
  K = (K + K.')/2; % G'*W*G is symmetric only up to rounding
  scale = max([1; full(abs(diag(K)))]);
  levelsP = [deltaP, 1e-12*scale, 1e-8*scale];
  levelsE = [deltaE, 1e2*deltaE, 1e6*deltaE];
  if p == 0
    M = K;
  else
    M = [K, E.'; E, sparse(p,p)];
  end
  probe = ones(n + p, 1);
  level = 0;
  F = [];
  nextLevel();
  solve = @solveKkt;

  function nextLevel()
    % Factor at the next regularization level that factors and passes a probe solve; F = [] when none is left.
    F = [];
    while isempty(F) && level < numel(levelsP)
      level = level + 1;
      if p == 0
        Mreg = K + levelsP(level)*speye(n);
        types = ["chol", "ldl"];
      else
        Mreg = [K + levelsP(level)*speye(n), E.'; E, -levelsE(level)*speye(p)];
        types = "ldl";
      end
      for type = types
        try
          candidate = decomposition(Mreg, type, "CheckCondition", false);
          if all(isfinite(candidate\probe))
            F = candidate;
            return
          end
        catch
          % try the next type or regularization level
        end
      end
    end
  end

  function sol = solveKkt(rhs, refine)
    % refine = false skips iterative refinement (for estimates that do not need full accuracy).
    while ~isempty(F)
      try
        if nargin > 1 && ~refine
          sol = F\rhs;
        else
          sol = refinedSolve(F, M, rhs);
        end
        if all(isfinite(sol), "all")
          return
        end
      catch
        % the solve failed with this factorization; escalate
      end
      nextLevel();
    end
    sol = NaN(size(rhs));
  end
end


function sol = refinedSolve(F, M, rhs)
  % rhs can have several columns (roundingError); the residual is measured by its largest entry.
  largest = @(v) max(abs(v), [], "all");
  sol = F\rhs;
  res = rhs - M*sol;
  resNorm = largest(res);
  target = 1e-14*(1 + largest(rhs));
  for k = 1:10
    if resNorm <= target
      break
    end
    candidate = sol + F\res;
    candidateRes = rhs - M*candidate;
    candidateNorm = largest(candidateRes);
    if candidateNorm >= resNorm
      break
    end
    sol = candidate;
    res = candidateRes;
    resNorm = candidateNorm;
  end
end


function [M, v, scale, rows, ok] = scaleRows(M, v, rows, isEquality, tol)
  % Scales rows to unit 2-norm and removes all-zero rows, checking each one is satisfied on its own:
  % 0 <= v_i for inequalities, |v_i| <= tol for equalities (v is in scaled units).
  scale = safeNorms(M, 2);
  zeroRow = scale == 0;
  if isEquality
    ok = all(abs(v(zeroRow)) <= tol);
  else
    ok = all(v(zeroRow) >= -tol);
  end
  M = M(~zeroRow, :);
  v = v(~zeroRow);
  rows = rows(~zeroRow);
  scale = scale(~zeroRow);
  if isempty(scale)
    M = sparse(0, size(M,2));
    v = zeros(0,1);
    return
  end
  M = spdiags(1./scale, 0, numel(scale), numel(scale))*sparse(M);
  v = v./scale;
end


function norms = safeNorms(M, dim)
  % 2-norms of the columns (dim = 1) or rows (dim = 2) of M, without overflow or underflow.
  if isempty(M)
    norms = zeros(size(M, 3 - dim), 1);
    return
  end
  biggest = full(max(abs(M), [], dim));
  biggest = biggest(:);
  safe = biggest;
  safe(safe == 0) = 1;
  if dim == 1
    scaled = M*spdiags(1./safe, 0, numel(safe), numel(safe));
  else
    scaled = spdiags(1./safe, 0, numel(safe), numel(safe))*M;
  end
  sums = full(sum(scaled.^2, dim));
  norms = biggest.*sqrt(sums(:));
end


function [M, v] = normalizeLinear(M, v, n, nameM, nameV)
  M = validateMatrix(M, nameM);
  v = validateVector(v, nameV);
  if isequal(size(M), [0 0]) && isempty(v)
    M = sparse(0, n);
    return
  end
  if size(M,2) ~= n
    error("lsqConstrained:sizeMismatch", "%s must have size(C,2) = %d columns.", nameM, n);
  end
  if numel(v) ~= size(M,1)
    error("lsqConstrained:sizeMismatch", "%s must have size(%s,1) = %d elements.", nameV, nameM, size(M,1));
  end
  M = sparse(M);
end


function v = normalizeBound(v, n, default, name)
  v = validateVector(v, name);
  if isempty(v)
    v = repmat(default, n, 1);
  elseif isscalar(v)
    v = repmat(v, n, 1);
  elseif numel(v) ~= n
    error("lsqConstrained:sizeMismatch", "%s must be empty, scalar, or have size(C,2) = %d elements.", name, n);
  end
end


function M = validateMatrix(M, name)
  % Real numeric or logical 2-D array, returned as double (sparsity preserved).
  if ~(isnumeric(M) || islogical(M)) || ~ismatrix(M)
    error("lsqConstrained:invalidInput", "%s must be a real numeric 2-D matrix.", name);
  end
  if ~isreal(M)
    error("lsqConstrained:invalidInput", "%s must be real; complex values are not supported.", name);
  end
  M = double(M);
end


function v = validateVector(v, name)
  % Real numeric or logical vector (or empty), returned as a full double column.
  v = validateMatrix(v, name);
  if ~isempty(v) && ~isvector(v)
    error("lsqConstrained:invalidInput", "%s must be a vector.", name);
  end
  v = reshape(full(v), [], 1);
end


function opts = addTestHooks(opts)
  % Optional fault-injection hooks for deterministic unit tests. See internal.setRegularizeNdHooks.
  opts.isPhaseOne = false;
  opts.factorFn = @factorKkt;
  opts.stepFn = @(alpha, iter) alpha;
  opts.iterateFn = @(x, s, z, y) deal(x, s, z, y);
  opts.observerFn = @(state) [];
  opts.useMehrotra = true;
  hooks = internal.getRegularizeNdHooks();
  names = ["lsqConstrainedFactorFn", "factorFn"; "lsqConstrainedStepFn", "stepFn"; ...
    "lsqConstrainedIterateFn", "iterateFn"; "lsqConstrainedObserverFn", "observerFn"; ...
    "lsqConstrainedUseMehrotra", "useMehrotra"];
  for k = 1:size(names, 1)
    if isfield(hooks, names(k,1))
      opts.(names(k,2)) = hooks.(names(k,1));
    end
  end
end


function opts = parseOptions(options)
  % The options as a struct of plain values, from an lsqConstrainedOptions object (which validated them) or [].
  if isempty(options) && ~isobject(options)
    options = lsqConstrainedOptions();
  end
  if ~(isa(options, "lsqConstrainedOptions") && isscalar(options))
    error("lsqConstrained:invalidOptions", "options must be an lsqConstrainedOptions object, for example " + ...
      "lsqConstrainedOptions(MaxIterations=500), or []. Settings written for lsqlin carry over by setting the " + ...
      "properties with the same names.");
  end
  opts = struct("OptimalityTolerance", options.OptimalityTolerance, "ConstraintTolerance", ...
    options.ConstraintTolerance, "MaxIterations", options.MaxIterations, "Display", options.Display);
end


function [C, d, A, b, Aeq, beq, lb, ub, options] = unpackProblem(problem)
  get = @(name) getFieldOrEmpty(problem, name);
  C = get("C");
  d = get("d");
  A = get("Aineq");
  b = get("bineq");
  Aeq = get("Aeq");
  beq = get("beq");
  lb = get("lb");
  ub = get("ub");
  options = get("options");
end


function v = getFieldOrEmpty(s, name)
  if isfield(s, name)
    v = s.(name);
  else
    v = [];
  end
end


function [resnorm, residual, exitflag, output] = infeasibleReturn(d, message, opts)
  residual = NaN(size(d));
  resnorm = NaN;
  exitflag = -2;
  output = struct("iterations", 0, "constrviolation", Inf, "firstorderopt", NaN, ...
    "algorithm", 'interior-point (lsqConstrained)', "safeguardSteps", 0, "message", char(message));
  if opts.Display ~= "off"
    fprintf("lsqConstrained: %s\n", message);
  end
end
