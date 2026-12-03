function p = knownAnswerLsqProblem(variant, seed, n)
% knownAnswerLsqProblem builds a constrained least squares problem whose exact solution is known by construction ::
%
%   p = knownAnswerLsqProblem(variant, seed)
%   p = knownAnswerLsqProblem(variant, seed, n)
%
% The problem is   min 1/2*||C*x - d||^2   s.t.  A*x <= b,  Aeq*x = beq,  lb <= x <= ub.
%
% Construction: pick xStar, an active set, and multipliers. Set b, beq, lb, ub so the chosen constraints are active at
% xStar and the rest are strictly inactive. Then choose d so that the KKT stationarity condition
%
%   C'*(C*xStar - d) + A'*lambdaIneq + Aeq'*lambdaEq - lambdaLower + lambdaUpper = 0
%
% holds exactly. The objective is convex and the constraints are linear, so KKT is sufficient and xStar is optimal.
%
% Variants:
%   "strict"         Full column rank C, linearly independent active constraints, strict complementarity. xStar and
%                    all multipliers are unique.
%   "degenerate"     Like "strict", but half the active constraints have zero multipliers (no strict
%                    complementarity). xStar and multipliers are still unique.
%   "duplicateRows"  Active inequality rows are duplicated. xStar is unique; multipliers are not.
%   "impliedEquality" Each equality is also written as two opposing inequalities, so the feasible set has no strict
%                    interior. xStar is unique; multipliers are not.
%   "badlyScaled"    Inequality rows scaled by 1e-6..1e6 (a change of units; multipliers scale inversely) and
%                    columns of C by 1e-1..1e1. xStar and multipliers unique.
%   "rankDeficientC" C has so few rows that null(C) meets the null space of the active constraints: the solution
%                    set is a polytope through xStar with more than one point. C*x, the residual, resnorm, and (by
%                    linear independence of the active constraints) the multipliers are unique; x is not, so only
%                    C*x, resnorm, and the KKT conditions should be checked.
%   "fixedVariables" Like "strict", plus some variables fixed by lb == ub with multipliers of either sign. xStar is
%                    unique. lambdaStar uses the lsqConstrained convention for fixed variables: lower - upper is the
%                    (unique) signed multiplier, split so both parts are nonnegative.
%   "infiniteRows"   Like "strict", plus inequality rows with b = Inf interleaved among the active rows (they impose
%                    nothing and their multipliers are zero). xStar and multipliers unique.
%   "infeasible"     Constraints with a Farkas certificate of infeasibility. No solution exists.
%
% Output struct fields: C, d, A, b, Aeq, beq, lb, ub, xStar, lambdaStar (struct like lsqlin), resnormStar,
% uniqueX, uniqueLambda, feasible.

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root

  arguments
    variant (1,1) string {mustBeMember(variant, ["strict", "degenerate", "duplicateRows", "impliedEquality", ...
      "badlyScaled", "rankDeficientC", "fixedVariables", "infiniteRows", "infeasible"])}
    seed (1,1) double
    n (1,1) double {mustBeInteger, mustBePositive} = 30
  end

  rng(seed, "twister");
  mIneq = round(2*n/3);
  nActiveIneq = round(n/4);
  mEq = max(1, round(n/8));
  nActiveBound = round(n/8); % at each of lower and upper

  p.feasible = variant ~= "infeasible";
  p.uniqueX = ~ismember(variant, ["rankDeficientC", "infeasible"]);
  p.uniqueLambda = ismember(variant, ["strict", "degenerate", "badlyScaled", "fixedVariables", "infiniteRows"]);

  %% Objective matrix
  if variant == "rankDeficientC"
    % With n/4 rows here, n/4 active inequalities, n/8 equalities, and n/4 active bounds, the rows of C and the
    % active constraints together have rank < n, so some direction changes neither C*x nor any active constraint.
    C0 = sprandn(round(n/4), n, 0.5);
  else
    C0 = sprandn(2*n, n, 0.15) + speye(2*n, n);
  end
  if variant == "badlyScaled"
    C0 = C0*spdiags(10.^(2*rand(n,1) - 1), 0, n, n);
  end

  %% Constraint matrices and the solution
  xStar = randn(n, 1);
  A = sprandn(mIneq, n, 0.3) + sparse(1:mIneq, randi(n, mIneq, 1), 1, mIneq, n); % no all-zero rows
  rowScale = ones(mIneq, 1);
  if variant == "badlyScaled"
    % Row scaling is a change of units: it scales b by rowScale and the multipliers by 1./rowScale, leaving the
    % geometry and xStar unchanged. A solver should be invariant to it.
    rowScale = 10.^(12*rand(mIneq,1) - 6);
  end
  Aeq = sprandn(mEq, n, 0.3) + sparse(1:mEq, randi(n, mEq, 1), 1, mEq, n);
  beq = Aeq*xStar;

  % Inequalities: the first nActiveIneq rows are active
  slack = [zeros(nActiveIneq, 1); 0.1 + rand(mIneq - nActiveIneq, 1)];
  b = A*xStar + slack.*max(1, abs(A*xStar));
  lambdaIneq = [0.5 + rand(nActiveIneq, 1); zeros(mIneq - nActiveIneq, 1)];
  A = spdiags(rowScale, 0, mIneq, mIneq)*A;
  b = rowScale.*b;
  lambdaIneq = lambdaIneq./rowScale;
  lambdaEq = randn(mEq, 1);

  % Bounds: some active at lb, some at ub, some infinite, the rest inactive
  perm = randperm(n);
  atLower = perm(1:nActiveBound);
  atUpper = perm(nActiveBound + (1:nActiveBound));
  infinite = perm(2*nActiveBound + (1:nActiveBound));
  lb = xStar - (0.1 + rand(n,1));
  ub = xStar + (0.1 + rand(n,1));
  lb(atLower) = xStar(atLower);
  ub(atUpper) = xStar(atUpper);
  lb(infinite(1:2:end)) = -Inf;
  ub(infinite(2:2:end)) = Inf;
  lambdaLower = zeros(n,1);
  lambdaUpper = zeros(n,1);
  lambdaLower(atLower) = 0.5 + rand(nActiveBound, 1);
  lambdaUpper(atUpper) = 0.5 + rand(nActiveBound, 1);

  if variant == "fixedVariables"
    % Fix some variables that are not at a bound otherwise. The multiplier of a fixed variable can have either sign.
    fixedIdx = perm(3*nActiveBound + (1:max(2, round(n/10))));
    lb(fixedIdx) = xStar(fixedIdx);
    ub(fixedIdx) = xStar(fixedIdx);
    signedMultiplier = (0.5 + rand(numel(fixedIdx), 1)).*sign(randn(numel(fixedIdx), 1));
    lambdaLower(fixedIdx) = max(signedMultiplier, 0);
    lambdaUpper(fixedIdx) = max(-signedMultiplier, 0);
  end

  if variant == "infiniteRows"
    % Insert rows with b = Inf at positions 1, 3, 5, ... so they sit before and between the active rows.
    nInf = max(2, round(nActiveIneq/2));
    extra = sprandn(nInf, n, 0.3) + sparse(1:nInf, randi(n, nInf, 1), 1, nInf, n);
    position = 2*(1:nInf) - 1;
    order = zeros(mIneq + nInf, 1);
    order(position) = mIneq + (1:nInf);
    order(order == 0) = 1:mIneq;
    A = [A; extra];
    b = [b; Inf(nInf, 1)];
    lambdaIneq = [lambdaIneq; zeros(nInf, 1)];
    A = A(order, :);
    b = b(order);
    lambdaIneq = lambdaIneq(order);
  end

  if variant == "degenerate"
    % Active but with zero multiplier: weakly active constraints
    lambdaIneq(1:2:nActiveIneq) = 0;
    lambdaLower(atLower(1:2:end)) = 0;
    lambdaUpper(atUpper(1:2:end)) = 0;
  end

  if variant == "duplicateRows"
    dup = 1:min(3, nActiveIneq);
    A = [A; A(dup,:)];
    b = [b; b(dup)];
    % Split the multiplier between the copies
    lambdaIneq = [lambdaIneq; 0.5*lambdaIneq(dup)];
    lambdaIneq(dup) = 0.5*lambdaIneq(dup);
  end

  if variant == "impliedEquality"
    % Replace Aeq*x = beq with Aeq*x <= beq and -Aeq*x <= -beq
    A = [A; Aeq; -Aeq];
    b = [b; beq; -beq];
    lambdaIneq = [lambdaIneq; max(lambdaEq, 0); max(-lambdaEq, 0)];
    Aeq = sparse(0, n);
    beq = zeros(0,1);
    lambdaEq = zeros(0,1);
  end

  if variant == "infeasible"
    % Farkas: add a row so that [A; aNew]'*[w; 1] + Aeq'*v = 0 while [b; bNew]'*[w; 1] + beq'*v < 0.
    w = [rand(nActiveIneq, 1); zeros(size(A,1) - nActiveIneq, 1)];
    v = randn(mEq, 1);
    aNew = -(A.'*w + Aeq.'*v).';
    bNew = -(b.'*w + beq.'*v) - 1;
    A = [A; aNew];
    b = [b; bNew];
    p.C = C0;
    p.d = randn(size(C0,1), 1);
    [p.A, p.b, p.Aeq, p.beq, p.lb, p.ub] = deal(A, b, Aeq, beq, -Inf(n,1), Inf(n,1));
    p.xStar = [];
    p.lambdaStar = [];
    p.resnormStar = NaN;
    p.certificate = struct("ineqlin", [w; 1], "eqlin", v);
    return
  end

  %% Choose d so that stationarity holds exactly at xStar
  g = A.'*lambdaIneq + Aeq.'*lambdaEq - lambdaLower + lambdaUpper; % = C'*(d - C*xStar)
  if variant == "rankDeficientC"
    % g may not be in range(C0'). Append g' as a row of C; then r = e_last gives C'*r = g.
    C = [C0; g.'];
    r = [zeros(size(C0,1), 1); 1];
  else
    C = C0;
    r = C*((C.'*C)\g);
  end
  d = C*xStar + r;

  p.C = C;
  p.d = d;
  p.A = A;
  p.b = b;
  p.Aeq = Aeq;
  p.beq = beq;
  p.lb = lb;
  p.ub = ub;
  p.xStar = xStar;
  p.lambdaStar = struct("ineqlin", lambdaIneq, "eqlin", lambdaEq, "lower", lambdaLower, "upper", lambdaUpper);
  p.resnormStar = r.'*r;
end
