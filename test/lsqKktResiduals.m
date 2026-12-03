function r = lsqKktResiduals(C, d, A, b, Aeq, beq, lb, ub, x, lambda)
% lsqKktResiduals measures how well (x, lambda) satisfies the KKT conditions of a constrained least squares problem ::
%
%   r = lsqKktResiduals(C, d, A, b, Aeq, beq, lb, ub, x, lambda)
%
% Problem:  min 1/2*||C*x - d||^2   s.t.  A*x <= b,  Aeq*x = beq,  lb <= x <= ub
% lambda uses the lsqlin field names and sign convention (ineqlin, eqlin, lower, upper).
%
% This checker is deliberately independent of lsqConstrained internals: it uses only the original problem data. Every
% measure is relative and has no absolute "1 +" term, so it does not change when C and d are scaled together, when a
% row of A or Aeq is scaled (with its right-hand side), or when the data d (and with it x) is scaled.
%
% Output struct fields (all >= 0, all should be near zero at a solution):
%   stationarity     ||C'(Cx-d) + A'*lambda.ineqlin + Aeq'*lambda.eqlin - lambda.lower + lambda.upper||_inf divided
%                    by the largest magnitude among the entries of those terms
%   primal           largest constraint violation, each row relative to its own size: violation of a_i'*x <= b_i
%                    divided by |b_i| + ||a_i||_2*||x||_2 (bounds are rows with a_i = e_i)
%   dualSign         most negative inequality or bound multiplier (as a positive number) relative to the largest
%                    multiplier, with each inequality multiplier measured for its row scaled to unit norm
%   complementarity  max |multiplier * slack| over inequalities and finite bounds, relative to ||d||^2 + ||C*x||^2
%   absent           largest multiplier attached to a constraint that does not exist (a row with b = Inf, or an
%                    infinite bound), relative to the largest multiplier. These must be exactly zero.
%   max              the largest of the above

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root

  n = size(C, 2);
  x = x(:);
  if isempty(A), A = sparse(0, n); b = zeros(0,1); end
  if isempty(Aeq), Aeq = sparse(0, n); beq = zeros(0,1); end
  if isempty(lb), lb = -Inf(n,1); end
  if isempty(ub), ub = Inf(n,1); end
  if isscalar(lb), lb = repmat(lb, n, 1); end
  if isscalar(ub), ub = repmat(ub, n, 1); end
  b = b(:); beq = beq(:); lb = lb(:); ub = ub(:);

  keep = b < Inf; % rows with b = Inf impose nothing
  hasLower = isfinite(lb);
  hasUpper = isfinite(ub);

  %% Stationarity
  terms = [C.'*(C*x - d), A(keep,:).'*lambda.ineqlin(keep), Aeq.'*lambda.eqlin, -lambda.lower, lambda.upper];
  stationarity = relative(norm(sum(terms, 2), Inf), max(abs(terms), [], "all"));

  %% Primal feasibility, row by row
  normX = norm(x);
  rowNormA = sqrt(full(sum(A(keep,:).^2, 2)));
  rowNormAeq = sqrt(full(sum(Aeq.^2, 2)));
  violation = [A(keep,:)*x - b(keep); abs(Aeq*x - beq); lb(hasLower) - x(hasLower); x(hasUpper) - ub(hasUpper)];
  rowSize = [abs(b(keep)) + rowNormA*normX; abs(beq) + rowNormAeq*normX; abs(lb(hasLower)) + normX; ...
    abs(ub(hasUpper)) + normX];
  primal = 0;
  for k = 1:numel(violation)
    primal = max(primal, relative(max(violation(k), 0), rowSize(k)));
  end

  %% Multiplier signs (inequality multipliers in the units of their unit-norm rows)
  multipliers = [lambda.ineqlin(keep); lambda.lower(hasLower); lambda.upper(hasUpper)];
  scaledMultipliers = [lambda.ineqlin(keep).*rowNormA; lambda.lower(hasLower); lambda.upper(hasUpper)];
  lambdaScale = max([0; abs(scaledMultipliers); abs(lambda.eqlin).*rowNormAeq]);
  dualSign = relative(max([0; -scaledMultipliers]), lambdaScale);

  %% Complementarity
  slacks = [b(keep) - A(keep,:)*x; x(hasLower) - lb(hasLower); ub(hasUpper) - x(hasUpper)];
  objectiveScale = full(d.'*d + (C*x).'*(C*x));
  complementarity = relative(max([0; abs(multipliers.*slacks)]), objectiveScale);

  %% Multipliers of constraints that do not exist must be zero
  absentMultipliers = [lambda.ineqlin(~keep); lambda.lower(~hasLower); lambda.upper(~hasUpper)];
  absent = relative(max([0; abs(absentMultipliers)]), max(lambdaScale, max([0; abs(absentMultipliers)])));

  r = struct("stationarity", full(stationarity), "primal", full(primal), "dualSign", full(dualSign), ...
    "complementarity", full(complementarity), "absent", full(absent));
  r.max = max([r.stationarity, r.primal, r.dualSign, r.complementarity, r.absent]);
end


function value = relative(numerator, denominator)
  % numerator/denominator with 0/0 = 0 (nothing to violate) and nonzero/0 = Inf.
  if numerator == 0
    value = 0;
  else
    value = numerator/denominator;
  end
end
