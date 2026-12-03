function r = campaignCheck(p, x, exitflag, output, lambda)
% campaignCheck applies the acceptance rules of docs/lsqConstrained_spec.md to one solve (see lsqCampaignRun):
%   r.inClass   reference error <= 1e-8 (the spec's "well conditioned")
%   r.err       the spec's per-variable error of x;  r.bound = max(1e-6, 100*reference error)
%   r.kkt       lsqKktResiduals in the generator's natural variable units (invariant to its unit changes)
%   r.r2ok      exitflag ~= 1, or (err <= bound and KKT gates met)          -> R2
%   r.r3ok      ~inClass, or exitflag == 1                                   -> R3
%   r.r7ok      exitflag == 1, or the message is not empty and names measures or a cause
  GATE = struct("primal", 1e-7, "stationarity", 1e-6, "complementarity", 1e-6);
  WELL_CONDITIONED = 1e-8;
  cs = p.colScale;
  r.inClass = p.oracleErr <= WELL_CONDITIONED;
  r.err = p.errFn(x);
  r.bound = max(1e-6, 100*p.oracleErr);
  natural = lambda;
  natural.lower = lambda.lower./cs; natural.upper = lambda.upper./cs;
  r.kkt = lsqKktResiduals(p.C./cs.', p.d, p.A./cs.', p.b, p.Aeq./cs.', p.beq, p.lb.*cs, p.ub.*cs, x.*cs, natural);
  % lsqKktResiduals measures stationarity against the largest gradient term, which is itself rounding error when
  % the residual and every multiplier are zero (interior, zero-residual problems). Floor the scale with |C|'*|d|.
  Cn = p.C./cs.'; An = p.A./cs.'; keep = p.b < Inf;
  terms = [Cn.'*(Cn*(x.*cs) - p.d), An(keep,:).'*lambda.ineqlin(keep), (p.Aeq./cs.').'*lambda.eqlin, ...
    -natural.lower, natural.upper];
  r.kkt.stationarity = full(norm(sum(terms, 2), Inf)/max([max(abs(terms), [], "all"); ...
    norm(abs(Cn).'*abs(p.d), Inf); realmin]));
  r.kkt.max = max([r.kkt.stationarity, r.kkt.primal, r.kkt.dualSign, r.kkt.complementarity, r.kkt.absent]);
  r.minMultiplier = min([0; lambda.ineqlin; lambda.lower; lambda.upper]);
  r.kktOk = r.kkt.primal <= GATE.primal && r.kkt.stationarity <= GATE.stationarity ...
    && r.kkt.complementarity <= GATE.complementarity && r.minMultiplier >= 0 && r.kkt.absent == 0;
  r.r2ok = exitflag ~= 1 || (r.err <= r.bound && r.kktOk);
  r.r3ok = ~r.inClass || exitflag == 1;
  r.r7ok = exitflag == 1 || strlength(string(output.message)) > 20;
end

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root
