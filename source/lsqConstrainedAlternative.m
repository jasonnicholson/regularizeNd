function x = lsqConstrainedAlternative(C,d,AInequality,bInequality)
% lsqConstrainedAlternative solves the least squares inequality constraint problem by reformulation to minimal distance problem ::
%
%   x = lsqConstrainedAlternative(C,d,AInequality,bInequality)
%
%% Inputs
%   **C**: Multiplier matrix, specified as a matrix of doubles. C represents the multiplier of the solution x in the
%   expression :math:`Cx - d`. C is M-by-N, where M is the number of equations, and N is the number of elements of x.
%
%   **d**: Constant vector, specified as a vector of doubles. d represents the additive constant term in the expression :math:`Cx -
%   d`. d is M-by-1, where M is the number of equations.
%
%   **AInequality**: Linear inequality constraint matrix, specified as a matrix of doubles. AInequality represents the linear
%   coefficients in the constraints :math:`A_{Inequality}x \leq b_{Inequality}`. AInequality has size Mineq-by-N, where Mineq is the
%   number of constraints and N is the number of elements of x. To save memory, pass AInequality as a sparse matrix.
%
%   **bInequality**: Linear inequality constraint vector, specified as a vector of doubles. bInequality represents the
%   constant vector in the constraints :math:`A_{Inequality}x \leq b_{Inequality}`. bInequality has length Mineq, where AInequality
%   is Mineq-by-N.
%
% 
%% Outputs
%   **x**: Solution, returned as a vector.
%
%% Description
%   lsqConstrainedAlternative is for small to medium problems only and is kept for compatibility; for constrained
%   fits use lsqConstrained, which handles large sparse problems and equality and bound constraints too.
%
%   Solves:
%
%   :math:`\min\limits_{x} \frac{1}{2} \lVert Cx - d \rVert_2^2` subject to :math:`Ax \leq b`
%
%   lsqConstrainedAlternative reformulates a linear optimization problem with inequality constraint to a minimal distance
%   problem and uses lsqnonneg to solve the problem. Minimal distance problem looks like this:
%   
%   
%   :math:`\min\limits_{x}  \lVert x  \lVert^2` subject to   :math:`\bar{A}x \leq \bar{b}` 
% 
%   See the following link for discussion:
%   https://www.mathworks.com/matlabcentral/answers/402953-reformulate-a-constrained-linear-least-square-problem?s_tid=prof_contriblnk
%
%   For more information see: Lawson, C. L., and R. J. Hanson. "Solving Least Squares Problems, Classics in Applied
%   Mathematics, SIAM, 1995."
%
%% Example
%   ::
%
%    C = [0.9501    0.7620    0.6153    0.4057
%        0.2311    0.4564    0.7919    0.9354
%        0.6068    0.0185    0.9218    0.9169
%        0.4859    0.8214    0.7382    0.4102
%        0.8912    0.4447    0.1762    0.8936];
%    d = [0.0578
%        0.3528
%        0.8131
%        0.0098
%        0.1388];
%    AInequality = [0.2027    0.2721    0.7467    0.4659
%                0.1987    0.1988    0.4450    0.4186
%                0.6037    0.0152    0.9318    0.8462];
%    bInequality = [0.5251
%                0.2026
%                0.6721];
%
%    x = lsqConstrainedAlternative(C, d, AInequality, bInequality)
%    % Compare with lsqlin(C, d, AInequality, bInequality)
%
%     x = 4×1
%          0.12986
%         -0.57569
%          0.4251
%          0.24384
%
% See Also 
%   lsqlin, regularizeNdMatrices

% Author(s): Jason Nicholson
% $Revision: 1.1 $  $Date: 2020/07/21 08:03:50 $
% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root

% Transform into minimal distance
[Q,R] = qr(C,0);
dbar = Q'*d;
Abar = AInequality/R;
bbar = bInequality - Abar*dbar;

% Get min-distance into lsqnonneg form 
n = size(Abar,2);
E = [Abar';
    bbar'];
f = [zeros(n,1); -1];
[~,~,residual] = lsqnonneg(E,f);
xbar = -residual(1:n)/residual(end);

% Map back
x = R\(xbar+dbar);


end

