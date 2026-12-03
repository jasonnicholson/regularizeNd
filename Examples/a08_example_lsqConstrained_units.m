%[text] # Units and Scaling of Variables with lsqConstrained
%[text] `lsqConstrained` (and `lsqlin`) solve for all variables at once. When the variables have different units, the numbers can differ by orders of magnitude, for example a motor speed of 10000 rpm next to a shaft angle of 0.1 rad. This example shows what that does, and how to rescale the problem yourself before calling the solver.
%[text] In short:
%[text] - The solve itself hardly depends on the units: `lsqConstrained` scales every column of `C` internally, so its interior-point iterates are the same in any units. (The accuracy test at the end does depend on them, so on a hard problem the exitflag can differ: 1 in one choice of units, 2 in another.)
%[text] - What exitflag 1 *means* does depend on them. At exitflag 1, each variable's estimated error is within `100*OptimalityTolerance` (1e-6 at the default) of its own size, except for variables smaller than 1e-3 of the largest variable, which are held only to 1e-9 of the largest. With mixed units, "the largest" compares rpm with radians, which means nothing physically: the angles fall below 1e-3 of the speeds and are held only to 1e-5 rad, 1e-4 of their own size.
%[text] - The fix is to choose units in which the variables have comparable sizes before calling the solver. You know the physics of your problem; the solver does not. \
clc; clear; close all;
%%
%[text] ## A Problem with Mixed Units
%[text] Six operating points of a motor. At each one we want the speed, $\\omega\_k${"editStyle":"visual"} in rpm (about 10000), and the shaft angle, $\\theta\_k${"editStyle":"visual"} in rad (about 0.1). The unknowns are $x=\\lbrack \\omega\_1 \\ldots\\omega\_6 ,\\,\\theta\_1 \\ldots\\theta\_6 \\rbrack${"editStyle":"visual"}.
%[text] The measurements are noisy readings of each speed and each angle, plus a combined sensor that reads a weighted sum of both. The constraints: the angle never decreases from one operating point to the next, and the speed stays between 0 and 11500 rpm.
rng(8);
nPoints = 6;
speedTrue = linspace(8000, 12000, nPoints).';  % rpm
angleTrue = [0.05; 0.08; 0.10; 0.10; 0.12; 0.15]; % rad, level between points 3 and 4
xTrue = [speedTrue; angleTrue];
n = numel(xTrue);

I = eye(nPoints);
C = [I, zeros(nPoints);                    % speed readings (rpm)
     zeros(nPoints), 1e4*I;                % angle readings, weighted to match the speed readings' noise
     1e-4*I, 1e3*I];                       % combined sensor
d = C*xTrue + [5*randn(nPoints, 1); 5*randn(nPoints, 1); 0.5*randn(nPoints, 1)];

% Angle never decreases: theta_k - theta_(k+1) <= 0.
A = [zeros(nPoints-1, nPoints), diff(I)*-1];
b = zeros(nPoints-1, 1);
lb = [zeros(nPoints, 1); -Inf(nPoints, 1)];
ub = [11500*ones(nPoints, 1); Inf(nPoints, 1)];
%%
%[text] ## Solve in the Mixed Units
[x, resnorm, ~, exitflag, output] = lsqConstrained(C, d, A, b, [], [], lb, ub);
fprintf("exitflag %d after %d iterations\n", exitflag, output.iterations); %[output:8fc5753d]
%[text] At exitflag 1, the tolerance on each variable's error is $10^{-6} |x\_i |+10^{-9} \\max\_j |x\_j |${"editStyle":"visual"} (at the default `OptimalityTolerance`). Relative to each variable's own size:
exitflagTolerance = @(x) 1e-6*abs(x) + 1e-9*max(abs(x));
relativeTolerance = exitflagTolerance(x)./abs(x);
disp(table(["speed (rpm)"; "angle (rad)"], [max(relativeTolerance(1:nPoints)); max(relativeTolerance(nPoints+1:end))], ... %[output:group:188e6ad5] %[output:0bf8e0c6]
  'VariableNames', ["variable", "largest tolerance relative to size"])); %[output:group:188e6ad5] %[output:0bf8e0c6]
%[text] The speeds are held to about 1e-6 of their size, but the angles only to about 1e-4 of theirs (2e-4 for the smallest): the absolute part of the tolerance, $10^{-9} \\times 11500\\,\\textrm{rpm}${"editStyle":"visual"}, is about 1e-5, and the solver reads it in radians for the angles.
%%
%[text] ## Rescale to Comparable Sizes
%[text] Choose units where every variable is of order one: speed in thousands of rpm (krpm) and angle in tenths of a radian. Write $x=s\\odot z${"editStyle":"visual"}, where $s${"editStyle":"visual"} holds the size of one new unit in the old units, and solve for $z${"editStyle":"visual"}. Every place $x${"editStyle":"visual"} appears changes accordingly: the columns of `C`, `A`, and `Aeq` are multiplied by $s${"editStyle":"visual"}, and the bounds are divided by it. The data `d`, `b`, and `beq` do not change.
s = [1000*ones(nPoints, 1); 0.1*ones(nPoints, 1)];  % 1 krpm = 1000 rpm, 1 unit of angle = 0.1 rad
S = diag(s);
[z, resnormScaled, ~, exitflagScaled, outputScaled] = lsqConstrained(C*S, d, A*S, b, [], [], lb./s, ub./s);
xScaled = s.*z;  % back to rpm and rad
fprintf("exitflag %d after %d iterations\n", exitflagScaled, outputScaled.iterations); %[output:5a0b5166]
%[text] The tolerance now applies to $z${"editStyle":"visual"}, where every variable is of order one, so every variable is held to about 1e-6 of its own size:
relativeToleranceScaled = exitflagTolerance(z)./abs(z);
disp(table(["speed (rpm)"; "angle (rad)"], ... %[output:group:5bcc5428] %[output:3f0cf6ee]
  [max(relativeTolerance(1:nPoints)); max(relativeTolerance(nPoints+1:end))], ... %[output:3f0cf6ee]
  [max(relativeToleranceScaled(1:nPoints)); max(relativeToleranceScaled(nPoints+1:end))], ... %[output:3f0cf6ee]
  'VariableNames', ["variable", "mixed units", "rescaled"])); %[output:group:5bcc5428] %[output:3f0cf6ee]
%%
%[text] ## The Two Solutions
%[text] Both calls solve the same problem with the same iterations, and here the two answers agree far better than either tolerance. Both hold the angle level where the noisy readings would make it decrease (the monotonic constraint is active there) and the top speed at its bound. The point of rescaling is what exitflag 1 means: in the mixed units, exitflag 1 could also have been returned for an answer whose angles were wrong by 1e-4 of their size. On a harder problem (an ill-conditioned `C`, or constraints that hold the solution far from the unconstrained minimizer) the actual error can be close to the tolerance.
fprintf("iterations: mixed units %d, rescaled %d\n", output.iterations, outputScaled.iterations); %[output:7464f211]
fprintf("largest relative difference between the solutions: %.1e\n", max(abs(x - xScaled)./abs(xScaled))); %[output:5d6d7fc1]
fprintf("resnorm: mixed units %.6g, rescaled %.6g\n", resnorm, resnormScaled); %[output:88bbc13d]
[~, ~, ~, ~, ~, lambda] = lsqConstrained(C, d, A, b, [], [], lb, ub);
fprintf("active monotonic constraints: %d, active speed bounds: %d\n", nnz(lambda.ineqlin), nnz(lambda.upper)); %[output:0beba498]
%[text] The multipliers of the bounds are per unit of their variable, so they change with the scaling: `lambda.lower` and `lambda.upper` of the rescaled problem are $s${"editStyle":"visual"} times those of the original. The multipliers of `A` and `Aeq`, the residual, and `resnorm` do not change.
%[text] ## Takeaway
%[text] Choose the units of your variables so that they have comparable sizes, then call `lsqConstrained` or `lsqlin`. The solver cannot choose them for you: only you know that 10000 rpm and 0.1 rad are both "normal" values. regularizeNd's own problems (grid values, all in the units of the output) already share units and need nothing.

% Copyright (c) 2016-2026 Jason Nicholson
% Licensed under the MIT License
% See LICENSE file in project root

%[appendix]{"version":"1.0"}
%---
%[metadata:view]
%   data: {"layout":"onright","rightPanelPercent":40}
%---
%[output:8fc5753d]
%   data: {"dataType":"text","outputData":{"text":"exitflag 1 after 9 iterations\n","truncated":false}}
%---
%[output:0bf8e0c6]
%   data: {"dataType":"text","outputData":{"text":"      variable       largest tolerance relative to size\n    _____________    __________________________________\n    \"speed (rpm)\"                1.0014e-06            \n    \"angle (rad)\"                0.00023164            \n","truncated":false}}
%---
%[output:5a0b5166]
%   data: {"dataType":"text","outputData":{"text":"exitflag 1 after 9 iterations\n","truncated":false}}
%---
%[output:3f0cf6ee]
%   data: {"dataType":"text","outputData":{"text":"      variable       mixed units     rescaled \n    _____________    ___________    __________\n    \"speed (rpm)\"    1.0014e-06     1.0014e-06\n    \"angle (rad)\"    0.00023164     1.0231e-06\n","truncated":false}}
%---
%[output:7464f211]
%   data: {"dataType":"text","outputData":{"text":"iterations: mixed units 9, rescaled 9\n","truncated":false}}
%---
%[output:5d6d7fc1]
%   data: {"dataType":"text","outputData":{"text":"largest relative difference between the solutions: 2.8e-16\n","truncated":false}}
%---
%[output:88bbc13d]
%   data: {"dataType":"text","outputData":{"text":"resnorm: mixed units 241577, rescaled 241577\n","truncated":false}}
%---
%[output:0beba498]
%   data: {"dataType":"text","outputData":{"text":"active monotonic constraints: 1, active speed bounds: 1\n","truncated":false}}
%---
