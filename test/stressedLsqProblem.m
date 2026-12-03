function p = stressedLsqProblem(seed, options)
% stressedLsqProblem builds a constrained least squares problem with a known solution and one chosen difficulty ::
%
%   p = stressedLsqProblem(seed, Name=Value)
%
% The problem is   min 1/2*||C*x - d||^2   s.t.  A*x <= b,  Aeq*x = beq,  lb <= x <= ub,   with 30 variables, a
% dense 60-by-30 C, 20 inequalities (7 active), 3 equalities, and 3 active lower and 3 active upper bounds. It is
% built in "natural" units by choosing the solution, the active set, and the multipliers, then choosing d so the KKT
% conditions hold exactly; the difficulties below are then applied as exact changes of units, or by constructions
% that keep the known solution optimal.
%
% Difficulties (Name=Value, defaults give a benign problem):
%   Cond         singular values of C spread over [1/Cond, 1] (default 10)
%   ObjScale     C and d both multiplied by this (solution unchanged)
%   DataScale    d multiplied by this (solution, b, beq, and bounds scale with it)
%   RowSpread    each inequality row and its right-hand side multiplied by 10^u, u uniform in [-k, k]
%   ColSpread    each variable's units changed by 10^u, u uniform in [-k, k] (columns of C, A, Aeq and the bounds)
%   Distance     multipliers multiplied by this: the distance from the unconstrained minimizer to the solution
%   ZeroMultiplierFraction  this fraction of the active inequalities and bounds get zero multipliers (degenerate)
%   ImpliedCopies   each equality is also written this many times as a pair of opposing inequalities
%   DuplicateCopies the active inequality rows are repeated this many times
%   SlabWidth    the first active row a'x <= b becomes the slab b - w <= a'x <= b + w (a narrow feasible region)
%
% Output fields: C, d, A, b, Aeq, beq, lb, ub, xStar, and
%   errFn      @(x) error of x in the natural units, relative to the solution: ||D*(x - xStar)||_inf/||D*xStar||_inf
%   contractErrFn, oracleContractErr  the spec's per-variable error (docs/lsqConstrained_spec.md, Definitions), and
%              that of the reference
%   oracleErr  errFn of a backward-stable reference: a QR null-space solve given the true active set. It shows how
%              accurately double precision can determine the solution of this problem at all.
%
% See also knownAnswerLsqProblem, TestLsqConstrainedStress

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root

  arguments
    seed (1,1) double
    options.Cond (1,1) double = 10
    options.ObjScale (1,1) double = 1
    options.DataScale (1,1) double = 1
    options.RowSpread (1,1) double = 0
    options.ColSpread (1,1) double = 0
    options.Distance (1,1) double = 1
    options.ZeroMultiplierFraction (1,1) double = 0
    options.ImpliedCopies (1,1) double = 0
    options.DuplicateCopies (1,1) double = 0
    options.SlabWidth double = []
  end

  rng(seed, "twister");
  n = 30; mC = 60; mI = 20; nActive = 7; mE = 3; nBound = 3;

  %% Natural units: solution, constraints, active set, multipliers
  [U, ~] = qr(randn(mC, n), 0);
  [V, ~] = qr(randn(n));
  singularValues = logspace(0, -log10(options.Cond), n).';
  colScale = 10.^(options.ColSpread*(2*rand(n,1) - 1)); % natural variable u = colScale.*x
  uStar = randn(n, 1);
  AU = randn(mI, n); AU = AU./vecnorm(AU, 2, 2);
  EU = randn(mE, n); EU = EU./vecnorm(EU, 2, 2);
  bU = AU*uStar;
  bU(nActive+1:end) = bU(nActive+1:end) + 0.5 + rand(mI - nActive, 1); % inactive rows
  eU = EU*uStar;
  perm = randperm(n);
  lowerActive = perm(1:nBound);
  upperActive = perm(nBound+1:2*nBound);
  lbU = -Inf(n, 1); ubU = Inf(n, 1);
  lbU(lowerActive) = uStar(lowerActive);
  ubU(upperActive) = uStar(upperActive);
  inactiveBounds = perm(2*nBound + (1:5));
  lbU(inactiveBounds) = uStar(inactiveBounds) - 1;

  lambdaIneq = zeros(mI, 1); lambdaIneq(1:nActive) = options.Distance*(0.5 + rand(nActive, 1));
  lambdaLower = zeros(n, 1); lambdaLower(lowerActive) = options.Distance*(0.5 + rand(nBound, 1));
  lambdaUpper = zeros(n, 1); lambdaUpper(upperActive) = options.Distance*(0.5 + rand(nBound, 1));
  lambdaEq = options.Distance*randn(mE, 1);
  nZero = round(options.ZeroMultiplierFraction*nActive);
  lambdaIneq(1:nZero) = 0;
  nZeroBound = round(options.ZeroMultiplierFraction*nBound);
  lambdaLower(lowerActive(1:nZeroBound)) = 0;
  lambdaUpper(upperActive(1:nZeroBound)) = 0;

  % d such that CU'*(CU*uStar - dU) + AU'*lambdaIneq + EU'*lambdaEq - lambdaLower + lambdaUpper = 0, with
  % CU = U*diag(singularValues)*V'. CU'*w = g is solved through the factors, without forming an inverse.
  g = AU.'*lambdaIneq + EU.'*lambdaEq - lambdaLower + lambdaUpper;
  CU = U*diag(singularValues)*V.';
  dU = CU*uStar + U*((V.'*g)./singularValues);

  %% Changes of units and the other difficulties
  s = options.DataScale;
  dU = s*dU; uStar = s*uStar; bU = s*bU; eU = s*eU; lbU = s*lbU; ubU = s*ubU;
  C = CU.*colScale.';
  A = AU.*colScale.';
  Aeq = EU.*colScale.';
  lb = lbU./colScale; ub = ubU./colScale; xStar = uStar./colScale;
  b = bU; beq = eU;
  rowScale = 10.^(options.RowSpread*(2*rand(mI, 1) - 1));
  A = rowScale.*A; b = rowScale.*b;
  C = options.ObjScale*C; d = options.ObjScale*dU;
  for copy = 1:options.ImpliedCopies
    A = [A; Aeq; -Aeq]; b = [b; beq; -beq]; %#ok<AGROW>
  end
  activeRows = A(1:nActive, :); activeB = b(1:nActive);
  for copy = 1:options.DuplicateCopies
    A = [A; activeRows]; b = [b; activeB]; %#ok<AGROW>
  end
  if ~isempty(options.SlabWidth)
    % The multiplier of row 1 still pushes against its upper side, which moves to b(1) + w; the solution moves
    % with it and is recomputed below (valid while the active set does not change, i.e. for small widths).
    a = A(1,:); width = options.SlabWidth*norm(a);
    A = [A; -a]; b = [b; -(b(1) - width)]; b(1) = b(1) + width;
  end

  p = struct("C", sparse(C), "d", d, "A", sparse(A), "b", b, "Aeq", sparse(Aeq), "beq", beq, "lb", lb, "ub", ub);

  %% Reference: QR null-space solve with the true active set
  M = full([A(1:nActive,:); Aeq; sparse(1:nBound, lowerActive, 1, nBound, n); ...
    sparse(1:nBound, upperActive, 1, nBound, n)]);
  r = [b(1:nActive); beq; lb(lowerActive); ub(upperActive)];
  Z = null(M);
  xParticular = M\r;
  xOracle = xParticular + Z*((C*Z)\(d - C*xParticular));
  if ~isempty(options.SlabWidth)
    xStar = xOracle;
  end
  p.xStar = xStar;
  p.errFn = @(x) norm(colScale.*(x - xStar), Inf)/norm(colScale.*xStar, Inf);
  p.oracleErr = p.errFn(xOracle);
  % The spec's error, in the units the solver is given: per variable, relative to
  % |xStar_i| + max(1e-3*max|xStar|, sqrt(eps)*s_i), with s_i = ||d||/||C(:,i)|| (the data floor). A value <= 1e-6
  % meets the tolerance at the default OptimalityTolerance.
  sData = norm(d)./vecnorm(C, 2, 1).';
  scaleX = abs(xStar) + max(1e-3*max(abs(xStar)), sqrt(eps)*sData);
  p.contractErrFn = @(x) max([0; abs(x - xStar)./scaleX]);
  p.oracleContractErr = p.contractErrFn(xOracle);
end
