function p = campaignLsqProblem(seed, overrides)
% campaignLsqProblem builds one random feasible constrained least squares problem with a known solution, for the
% randomized campaign of docs/lsqConstrained_spec.md (R2, R3). Everything is a pure function of the seed (and
% GENERATOR_VERSION) ::
%
%   p = campaignLsqProblem(seed)
%   p = campaignLsqProblem(seed, struct("smallMultFraction", 0))   % same seed with one axis overridden
%
% Parameters are drawn first (substream 1), the data second (substream 2), so p.params can be logged and a failure
% can be shrunk by overriding one parameter at a time. Difficulty axes are combined at random: structure and size,
% cond(C), objective/data/row/column scaling, distance to the unconstrained minimizer, residual size, fraction of
% the variables pinned by active constraints (0 = interior solution, 1 = vertex), zero and nearly-zero multipliers,
% duplicated rows, equalities also written as inequalities, a dependent equality, a narrow slab, loose rows with
% huge right-hand sides, b = Inf rows, all-zero rows, fixed variables, dense or sparse input.
%
% Output: C, d, A, b, Aeq, beq, lb, ub, xStar, errFn (the spec's per-variable error of an x, in the units the
% solver is given), oracleErr (errFn of a QR null-space reference solve with the true active set, computed on the
% final data after column/row equilibration), params, sizes, colScale (the generator's change of variable units, for
% the KKT check in campaignCheck), lambdaStar, and valid (false when the random active set had to drop an equality
% or fixed variable to stay independent; such seeds are skipped).

  GENERATOR_VERSION = 1;
  s = RandStream("threefry4x64_20", "Seed", seed);
  s.Substream = 1;
  U01 = @() rand(s);
  maybe = @(prob, value, other) pickIf(U01() < prob, value, other);
  logU = @(lo, hi) 10^(lo + (hi - lo)*rand(s));

  %% Parameters
  q.version = GENERATOR_VERSION;
  q.seed = seed;
  structures = ["dense", "sparse", "grid1d", "grid2d"];
  q.structure = structures(find(U01() <= cumsum([0.45 0.25 0.15 0.15]), 1));
  sizeDraw = [U01(), U01(), U01()];
  switch q.structure
    case "dense",  q.n = round(10^(log10(2) + (log10(60) - log10(2))*sizeDraw(1)));
      if sizeDraw(2) < 0.05, q.n = round(60 + 140*sizeDraw(3)); end
    case "sparse", q.n = round(10^(log10(5) + (log10(150) - log10(5))*sizeDraw(1)));
      if sizeDraw(2) < 0.05, q.n = round(150 + 250*sizeDraw(3)); end
    case "grid1d", q.n = round(10^(log10(4) + (log10(200) - log10(4))*sizeDraw(1)));
    case "grid2d", q.gridSize = [3 + floor(13*sizeDraw(1)), 3 + floor(13*sizeDraw(2))]; q.n = prod(q.gridSize);
  end
  q.rowRatio = maybe(0.1, 1, 1 + 2*U01());
  q.cond = logU(0, 6);                          % dense only
  q.smoothness = logU(-3, 0);                   % grids only
  q.objScale = maybe(0.5, logU(-12, 12), 1);
  q.dataScale = maybe(0.5, logU(-12, 12), 1);
  q.rowSpread = maybe(0.5, 12*U01(), 0);
  q.colSpread = maybe(0.5, 12*U01(), 0);
  q.distance = maybe(0.6, logU(-4, 6), 1);
  q.residualScale = maybe(0.3, logU(-2, 4), 0);
  a = [U01(), U01()];
  q.activeFraction = pickIf(a(1) < 0.05, 0, pickIf(a(1) < 0.10, 1, a(2)));
  q.eqFraction = maybe(0.6, 0.3*U01(), 0);
  q.fixedFraction = maybe(0.15, 0.2*U01(), 0);
  q.ineqRatio = maybe(0.1, 0, logU(-0.7, 0.5));
  kinds = ["dense", "sparse", "difference"];
  q.ineqStructure = kinds(1 + floor(3*U01()));
  if startsWith(q.structure, "grid") && U01() < 0.7, q.ineqStructure = "difference"; end
  boundKinds = ["none", "some", "all"];
  q.boundKind = boundKinds(1 + floor(3*U01()));
  q.activeSplit = [U01(), U01(), U01()];        % weights of inequalities, lower bounds, upper bounds
  z = [U01(), U01()];
  q.zeroMultFraction = maybe(0.3, pickIf(z(1) < 0.3, 1, z(2)), 0);
  q.smallMultFraction = maybe(0.1, U01(), 0);   % nearly degenerate: the spec's known gap
  q.smallMultSize = logU(-9, -1);
  q.impliedCopies = maybe(0.1, 1 + floor(2*U01()), 0);
  q.duplicateCopies = maybe(0.15, 1 + floor(3*U01()), 0);
  q.dependentEquality = maybe(0.05, 1, 0);
  q.slabWidth = maybe(0.1, logU(-14, -2), 0);
  q.looseRows = maybe(0.1, logU(3, 12), 0);
  q.infRows = maybe(0.1, 1 + floor(3*U01()), 0);
  q.zeroRows = maybe(0.05, 1 + floor(2*U01()), 0);
  q.inactiveSlack = logU(-3, 0);
  q.denseInput = U01() < 0.2;
  if nargin > 1
    for name = string(fieldnames(overrides)).'
      q.(name) = overrides.(name);
    end
  end
  n = q.n;
  if nargin > 1 && isfield(overrides, "paramsOnly")
    p = struct("params", rmfield(q, "paramsOnly"));
    return
  end

  %% Data (natural units)
  s.Substream = 2;
  mC = max(n, ceil(q.rowRatio*n));
  switch q.structure
    case "dense"
      [U, ~] = qr(randn(s, mC, n), 0);
      [V, ~] = qr(randn(s, n));
      CU = U*diag(logspace(0, -log10(q.cond), n))*V.';
    case "sparse"
      CU = (rand(s, mC, n) < min(1, 3/n)).*randn(s, mC, n) + eye(mC, n);
    case "grid1d"
      CU = [interpolation1d(s, mC, n); q.smoothness*full(differenceMatrix(n, 2))];
    case "grid2d"
      g1 = q.gridSize(1); g2 = q.gridSize(2);
      F = zeros(mC, n);
      for k = 1:mC
        F(k,:) = kron(interpolation1d(s, 1, g2), interpolation1d(s, 1, g1));
      end
      CU = [F; q.smoothness*full(kron(speye(g2), differenceMatrix(g1, 2))); ...
        q.smoothness*full(kron(differenceMatrix(g2, 2), speye(g1)))];
  end
  mC = size(CU, 1);
  uStar = randn(s, n, 1);

  mI = round(q.ineqRatio*n);
  switch q.ineqStructure
    case "dense"
      AU = randn(s, mI, n);
    case "sparse"
      AU = zeros(mI, n);
      for k = 1:mI
        idx = randperm(s, n, min(n, 1 + floor(4*rand(s))));
        AU(k, idx) = randn(s, 1, numel(idx));
      end
    case "difference"
      if q.structure == "grid2d"
        D1 = full(kron(speye(q.gridSize(2)), differenceMatrix(q.gridSize(1), 1)));
      else
        D1 = full(differenceMatrix(n, 1));
      end
      mI = min(mI, size(D1, 1));
      AU = D1(randperm(s, size(D1, 1), mI), :).*sign(randn(s, mI, 1));
  end
  AU = AU./max(vecnorm(AU, 2, 2), realmin);
  mE = min(n, round(q.eqFraction*n));
  EU = randn(s, mE, n); EU = EU./vecnorm(EU, 2, 2);

  %% Active set: equalities and fixed variables first, then inequalities and bounds, made independent
  perm = randperm(s, n);
  nFixed = min(n - mE, round(q.fixedFraction*n));
  fixed = perm(1:nFixed);
  freeVars = perm(nFixed+1:end);
  kTotal = max(mE + nFixed, round(q.activeFraction*n));
  rest = kTotal - mE - nFixed;
  weights = q.activeSplit;
  if q.boundKind == "none", weights(2:3) = 0; end
  if mI == 0, weights(1) = 0; end
  if ~any(weights > 0), rest = 0; weights = [1 1 1]; end
  counts = floor(rest*weights/sum(weights));
  counts(1) = min(counts(1), mI);
  nBoundActive = min(numel(freeVars), counts(2) + counts(3));
  nLower = min(counts(2), nBoundActive);
  nUpper = nBoundActive - nLower;
  activeI = randperm(s, max(mI, 1), counts(1)); activeI = activeI(activeI <= mI);
  lowerActive = freeVars(1:nLower);
  upperActive = freeVars(nLower + (1:nUpper));
  I = eye(n);
  M = [EU; I(fixed,:); AU(activeI,:); I(lowerActive,:); I(upperActive,:)];
  p.valid = true;
  if ~isempty(M)
    [~, R, order] = qr(M.', "econ", "vector");
    diagR = abs(diag(R));
    if isvector(R), diagR = abs(R(1)); end
    independent = false(size(M, 1), 1);
    independent(order(1:nnz(diagR > 1e-8*diagR(1)))) = true;
    p.valid = all(independent(1:mE + nFixed));
    keep = independent(mE + nFixed + 1:end);
    keepI = keep(1:numel(activeI));
    keepL = keep(numel(activeI) + (1:nLower));
    keepU = keep(numel(activeI) + nLower + (1:nUpper));
    activeI = activeI(keepI); lowerActive = lowerActive(keepL); upperActive = upperActive(keepU);
  end
  nActive = numel(activeI);

  %% Right-hand sides, bounds, multipliers
  slackI = q.inactiveSlack*(0.5 + rand(s, mI, 1));
  loose = rand(s, mI, 1) < 0.2;
  slackI(loose) = max(slackI(loose), q.looseRows*(0.5 + rand(s, nnz(loose), 1)));
  slackI(activeI) = 0;
  bU = AU*uStar + slackI;
  eU = EU*uStar;
  lbU = -Inf(n, 1); ubU = Inf(n, 1);
  gapL = q.inactiveSlack*(0.5 + rand(s, n, 1)); gapU = q.inactiveSlack*(0.5 + rand(s, n, 1));
  switch q.boundKind
    case "all",  hasL = true(n, 1); hasU = true(n, 1);
    case "some", hasL = rand(s, n, 1) < 0.5; hasU = rand(s, n, 1) < 0.5;
    case "none", hasL = false(n, 1); hasU = false(n, 1); rand(s, n, 2);
  end
  lbU(hasL) = uStar(hasL) - gapL(hasL);
  ubU(hasU) = uStar(hasU) + gapU(hasU);
  lbU(lowerActive) = uStar(lowerActive);
  ubU(upperActive) = uStar(upperActive);
  lbU(fixed) = uStar(fixed); ubU(fixed) = uStar(fixed);

  lambdaI = zeros(mI, 1); lambdaI(activeI) = q.distance*(0.5 + rand(s, nActive, 1));
  lambdaL = zeros(n, 1); lambdaL(lowerActive) = q.distance*(0.5 + rand(s, numel(lowerActive), 1));
  lambdaU = zeros(n, 1); lambdaU(upperActive) = q.distance*(0.5 + rand(s, numel(upperActive), 1));
  lambdaE = q.distance*randn(s, mE, 1);
  signedFixed = q.distance*randn(s, nFixed, 1);
  % Zero and nearly zero multipliers on a random subset of the active inequalities and bounds
  factorI = multiplierFactor(s, nActive, q); lambdaI(activeI) = lambdaI(activeI).*factorI;
  factorL = multiplierFactor(s, numel(lowerActive), q); lambdaL(lowerActive) = lambdaL(lowerActive).*factorL;
  factorU = multiplierFactor(s, numel(upperActive), q); lambdaU(upperActive) = lambdaU(upperActive).*factorU;
  g = AU.'*lambdaI + EU.'*lambdaE - lambdaL + lambdaU;
  g(fixed) = g(fixed) - signedFixed;

  % d with C'*(d - C*u) = g, plus a component orthogonal to range(C) (a residual no x can reduce)
  [Q, R] = qr(CU, 0);
  r = Q*(R.'\g);
  w = randn(s, mC, 1); w = w - Q*(Q.'*w); w = w - Q*(Q.'*w);
  if mC > n && q.residualScale > 0   % a square C has no such component (w would be rounding noise)
    r = r + q.residualScale*norm(CU*uStar)*w/norm(w);
  end
  dU = CU*uStar + r;

  %% Extra rows (natural units): implied equalities, duplicates, slab, b = Inf, all-zero rows
  AN = AU; bN = bU; lambdaN = lambdaI;
  for copy = 1:q.impliedCopies
    AN = [AN; EU; -EU]; bN = [bN; eU; -eU]; lambdaN = [lambdaN; zeros(2*mE, 1)]; %#ok<AGROW>
  end
  for copy = 1:q.duplicateCopies*(nActive > 0)
    dup = activeI(rand(s, 1, nActive) < 0.5);
    AN = [AN; AU(dup,:)]; bN = [bN; bU(dup)]; lambdaN = [lambdaN; zeros(numel(dup), 1)]; %#ok<AGROW>
  end
  if q.slabWidth > 0 && nActive > 0
    row = activeI(1 + floor(nActive*rand(s)));
    AN = [AN; -AU(row,:)]; bN = [bN; -(bU(row) - q.slabWidth)]; lambdaN = [lambdaN; 0];
  end
  nInf = q.infRows;
  AN = [AN; randn(s, nInf, n)]; bN = [bN; Inf(nInf, 1)]; lambdaN = [lambdaN; zeros(nInf, 1)];
  nZero = q.zeroRows;
  AN = [AN; zeros(nZero, n)]; bN = [bN; (rand(s, nZero, 1) < 0.5).*rand(s, nZero, 1)]; lambdaN = [lambdaN; zeros(nZero, 1)];
  EN = EU; eN = eU;
  if q.dependentEquality && mE >= 2
    combo = randn(s, 1, mE);
    EN = [EN; combo*EU]; eN = [eN; combo*eU];
  end

  %% Changes of units, then shuffle the inequality rows
  mA = size(AN, 1); mEq = size(EN, 1);
  colScale = 10.^(q.colSpread*(rand(s, n, 1) - 0.5));
  rowScaleA = 10.^(q.rowSpread*(rand(s, mA, 1) - 0.5));
  rowScaleE = 10.^(q.rowSpread*(rand(s, mEq, 1) - 0.5));
  shuffle = randperm(s, max(mA, 1)); shuffle = shuffle(shuffle <= mA);
  k = q.dataScale;
  C = q.objScale*(CU.*colScale.');
  d = q.objScale*k*dU;
  A = rowScaleA.*(AN.*colScale.'); b = rowScaleA.*(k*bN);
  A = A(shuffle,:); b = b(shuffle);
  Aeq = rowScaleE.*(EN.*colScale.'); beq = rowScaleE.*(k*eN);
  lb = k*lbU./colScale; ub = k*ubU./colScale;
  xStar = k*uStar./colScale;
  position(shuffle) = 1:mA; % position(i) = row of A holding natural row i

  if q.denseInput, wrap = @full; else, wrap = @sparse; end
  p.C = wrap(C); p.d = d; p.A = wrap(A); p.b = b; p.Aeq = wrap(Aeq); p.beq = beq; p.lb = lb; p.ub = ub;
  p.xStar = xStar;
  p.params = q;
  p.sizes = struct("n", n, "mC", mC, "mA", mA, "mEq", mEq, "nActiveIneq", nActive, "nActiveLower", ...
    numel(lowerActive), "nActiveUpper", numel(upperActive), "nFixed", nFixed);
  p.colScale = colScale;
  % Multipliers of the final problem (one valid choice when rows are duplicated): for the generator's self-check
  scaleObj = q.objScale^2*k;
  lamA = scaleObj*lambdaN./rowScaleA;
  lamLower = lambdaL; lamUpper = lambdaU;
  lamLower(fixed) = max(signedFixed, 0); lamUpper(fixed) = max(-signedFixed, 0);
  p.lambdaStar = struct("ineqlin", lamA(shuffle), "eqlin", scaleObj*[lambdaE; zeros(mEq - mE, 1)]./rowScaleE, ...
    "lower", scaleObj*colScale.*lamLower, "upper", scaleObj*colScale.*lamUpper);
  % The spec's error (docs/lsqConstrained_spec.md, Definitions): per variable, relative to
  % |xStar_i| + max(1e-3*max|xStar|, sqrt(eps)*s_i), with s_i = ||d||/||C(:,i)|| (the data floor; a column of zeros
  % gives s_i = Inf, a variable the data do not determine). errFn(x) <= 1e-6 meets the tolerance rtol = 1e-6.
  sData = norm(d)./vecnorm(C, 2, 1).';
  scaleX = abs(xStar) + max(1e-3*max(abs(xStar)), sqrt(eps)*sData);
  p.errFn = @(x) max([0; abs(x - xStar)./scaleX]);

  %% Reference: QR null-space solve with the true active set, on the final data after equilibration
  colNorm = vecnorm(C, 2, 1).';
  Mref = [A(position(activeI),:); Aeq(1:mE,:); I(fixed,:); I(lowerActive,:); I(upperActive,:)];
  rref = [b(position(activeI)); beq(1:mE); lb(fixed); lb(lowerActive); ub(upperActive)];
  Cn = C./colNorm.';
  Mn = Mref./colNorm.';
  rowNorm = vecnorm(Mn, 2, 2);
  Mn = Mn./rowNorm; rn = rref./rowNorm;
  if isempty(Mn)
    xOracle = (Cn\d)./colNorm;
  else
    [Qm, Rm] = qr(Mn.');              % Mn' = Qm*Rm; particular solution and null space from the same factors
    k1 = size(Mn, 1);
    yp = Rm(1:k1,1:k1).'\rn;
    xp = Qm(:,1:k1)*yp;
    Z = Qm(:,k1+1:end);
    if isempty(Z)
      xOracle = xp./colNorm;
    else
      xOracle = (xp + Z*((Cn*Z)\(d - Cn*xp)))./colNorm;
    end
  end
  p.xOracle = xOracle;
  p.oracleErr = p.errFn(xOracle);
end


function v = pickIf(condition, a, b)
  if condition, v = a; else, v = b; end
end


function factor = multiplierFactor(s, count, q)
  u = rand(s, count, 2);
  factor = ones(count, 1);
  factor(u(:,1) < q.smallMultFraction) = q.smallMultSize;
  factor(u(:,2) < q.zeroMultFraction) = 0;
end


function D = differenceMatrix(n, order)
  D = speye(n);
  for k = 1:order
    D = diff(D);
  end
end


function F = interpolation1d(s, m, n)
  % m rows of linear interpolation weights at random points of an n-node grid
  t = (n - 1)*rand(s, m, 1);
  i = min(floor(t) + 1, n - 1);
  w = t - (i - 1);
  F = full(sparse([1:m, 1:m].', [i; i + 1], [1 - w; w], m, n));
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
