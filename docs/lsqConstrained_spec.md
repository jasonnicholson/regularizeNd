# lsqConstrained specification (draft)

Status: draft, derived from the maintainer's requirements (December 2026). Each requirement has an acceptance test or
campaign that decides it.

## Problem

    min 1/2 ||C x - d||^2   s.t.   A x <= b,   Aeq x = beq,   lb <= x <= ub

C sparse or dense, any size regularizeNd produces (10^4 to 10^5 variables, similar numbers of constraints).

## Definitions

- **Error.** Measured per variable, as in ODE solvers, in the units of x as given to the solver, against a known
  solution x*:

      |x_i - x*_i| <= rtol*|x*_i| + atol_i   for every variable i,   rtol = 1e-6,
      atol_i = max(1e-3*rtol*max_j |x*_j|,  rtol*sqrt(eps)*s_i),   s_i = ||d||_2 / ||C(:,i)||_2

  and error = max_i |x_i - x*_i| / (|x*_i| + atol_i/rtol), so that error <= rtol is the bound above. Three parts:
  - rtol: variables within a factor 1e-3 of the largest are held to 1e-6 of their own size, in any units.
  - 1e-3*rtol*max|x*| (the ratio of ode45's defaults): smaller variables are held to 1e-9 of the largest.
  - rtol*sqrt(eps)*s_i, the data floor: s_i is the size of variable i that would explain the data by itself, in
    variable i's own units. When the data nearly cancel and the solution is far smaller than s (below about
    sqrt(eps) = 1.5e-8 of it), double precision cannot resolve it relative to its own size, and no solver can promise
    that; it is then guaranteed in absolute terms, to about 1.5e-14 of s_i. (Measured: data cancelling to a solution
    of 1e-13 with s = 1, resolved to an absolute 1e-17, 1e-4 of its own size.)

  The solver's own tolerance has the same form with rtol = 100*OptimalityTolerance (1e-6 at the default); its data
  floor comes from its starting point, a closely related scale, and s_i is the testable stand-in. rtol and atol are
  not options (R1). A variable with a column of zeros in C has no s_i; it is not determined by the data (see R2).
- **Reference error.** The error (as above) of a backward-stable reference solve: a QR null-space solve of the
  equality-constrained problem given the true active set. It measures how well double precision determines each
  variable at all.
- **Well conditioned.** Reference error <= 1e-8. This allows ill-conditioned C, any scaling of C, d, the constraint
  rows, or the variables' units, any number of zero multipliers, and duplicated or dependent constraints. It excludes
  problems whose answer double precision cannot determine to 1e-8.
- **Extremely ill conditioned.** Reference error > 1e-6: cond(C) beyond about 1e8, or residual / multipliers more than
  about 1e8 times the solution's own terms.
- **Infeasible with margin.** The least violation achievable (each row weighted by 1/(1 + |rhs|), 2-norm) is at least
  100 times the threshold `ConstraintTolerance * sqrt(number of constraint rows)`.

## Requirements

**R1. Interface.** The same argument order, outputs, constraint types, and problem struct as lsqlin, so callers can
switch between the two easily. Options are an lsqConstrainedOptions object with the properties OptimalityTolerance,
ConstraintTolerance, MaxIterations, and Display, each validated when it is set; any other kind of options argument
is rejected. Invalid input raises an error with an identifier and a message naming the argument.

**R2. Exitflag 1 is true to within what the data determine.** The data, rounded to double precision, determine the
solution only to within a neighborhood of points that are all equally valid minimizers; the reference error measures
its size. When C is well conditioned on the directions the active constraints leave free, the neighborhood is tiny;
when it is near singular there, the neighborhood is large; when it is singular there (for example a column of zeros
in C), the minimizers form a set that extends along those directions, and only C*x, the residual, and the objective
are unique. For every problem, exitflag 1 implies:
- error <= max(1e-6, 100 * reference error): x is within the tolerance of x*, or within the neighborhood the data
  determine (in the singular case, any minimizer);
- constraint violation within ConstraintTolerance (per row, relative to 1 + |rhs|);
- nonnegative inequality multipliers.

When the neighborhood is larger than the tolerance and exitflag is 1, the message should say that x is not unique.
No silent wrong answers, at any conditioning (deviations: see Known gaps).

**R3. Well-conditioned problems converge.** For well-conditioned feasible problems, at least 99% return exitflag 1
within MaxIterations = 200. Acceptance: the campaign (see Campaign) on seeds 100001 to 120000, 20000 problems fixed
in advance, whose rate over the well-conditioned problems has a lower bound of at least 99% in the two-sided 95%
Clopper-Pearson interval; plus the targeted stress catalogue (TestLsqConstrainedStress) with zero failures. Seeds 1
to 20000 were used to tune the solver and do not count toward acceptance; a later acceptance run uses seeds not used
before.

Acceptance run (December 2026, solver of commit de216af, seeds 100001 to 120000, declared before the run): **R3 met.**
17191 of 17317 well-conditioned problems converged, 99.27%, 95% interval 99.13% to 99.39%. (The run was declared
against a 99.9% target, which it did not meet; the maintainer then set the target to 99% after seeing these results,
with the class at reference error <= 1e-8.) The other 126
ended with exitflag 2 and a message; their x is mostly accurate (median error 1.5e-8) but not verified to the 1e-6
tolerance. By reference error:

| reference error | problems | not converged | converged |
|---|---|---|---|
| <= 1e-11 | 13076 | 0 | 100% |
| 1e-11 to 1e-10 | 1696 | 4 | 99.76% |
| 1e-10 to 1e-9 | 1411 | 16 | 98.87% |
| 1e-9 to 1e-8 | 1134 | 106 | 90.65% |

With the earlier class (reference error <= 1e-10) the same run gives 14768 of 14772, 99.973%, 95% interval 99.931% to
99.993%. Exitflag 1 was inaccurate once in 17635 (seed 101704, outside the class; an accepted deviation from R2, see
Known gaps).

**R4. The defaults suffice.** With no options set, R2, R3, and R5 hold: no problem of the stress catalogue or the
campaign needs a tolerance changed to converge or to be accurate.

**R5. Infeasibility.** For problems that are infeasible with margin and whose C, after column scaling, has a condition
number below 1e8, exitflag -2, with the least violation in the message. Problems whose least weighted violation is
below the threshold `ConstraintTolerance * sqrt(number of constraint rows)` count as feasible (R3 applies when they are
well conditioned). Between the two, exitflag -2, 1, 2, or -8 is acceptable, and -8 must say what the phase-1 solve
found.

**R6. Extreme ill-conditioning gives good errors.** For extremely ill-conditioned problems lsqConstrained may return
exitflag 1 only under R2; otherwise exitflag 2, 0, or -8, with a message that names the cause (ill-conditioned C, with an
estimate of its condition number, or rounding from large residual / multipliers, with the attainable accuracy) and
what the user can do about it.

**Exitflags.** Only exitflag 1 means converged and verified. Exitflag 2 is positive but means the tolerances were met
and x could not be verified to its tolerance (the message gives the accuracy reached and why); a caller that tests
`exitflag > 0` should test `exitflag == 1` instead. Exitflag 0 is the iteration limit, -2 infeasible, -8 no
progress or numerical failure.

**R7. Non-convergence gives good errors.** Every exitflag other than 1 comes with a message that states the measures
reached, the tolerances, and the most likely cause in plain language. No exitflag 0 or -8 on a well-conditioned
problem (R3) without a message that a maintainer can act on.

**R8. Performance.** On regularizeNd problems (monotone 2-D and 3-D fits, 10^4 to 6.4*10^4 variables), wall-clock
solve times (default threads, best of two runs, on the development machine) no more than: 100x100 grid (10^4
variables) 3.4 s, 250x250 grid (62500 variables) 22 s, 40x40x40 grid (64000 variables) 430 s. Current (December
2026, solver of this release): 1.2 s, 23.6 s, 176 s. The 250x250 fit misses its limit by 7% on the day it was
measured; the same machine ran a fixed reference computation about 20% slower that day than on the day the limits
were set (when this fit took 19.6 s), so absolute times on one machine vary by that much.

## Measurement notes

- Error is measured per variable in the units the solver is given (`errFn` in test/campaign/campaignLsqProblem.m,
  `contractErrFn` in test/stressedLsqProblem.m). The solver estimates each variable's error and checks it against
  the same tolerance.
- In the tuning pilot (seeds 1 to 20000, with the earlier class threshold of 1e-10), the per-variable error gave a
  well-conditioned class about 9% smaller than a normwise error in the generator's natural units (14744 of 19957
  problems against 16131): those problems have a variable that double precision does not resolve to 1e-10 of its own
  size. The campaign now reports only the per-variable error.
- The reference error depends on the BLAS thread count (2.5e-11 single-threaded versus 3.2e-12 multithreaded on one
  problem), so the campaign and every reproduction run single-threaded.
- A normwise error (largest error over largest variable) depends on the units of the variables; the per-variable
  error does not, except for variables below 1e-3 of the largest (see Units).

## Campaign

test/campaign holds the randomized campaign. campaignLsqProblem(seed) builds one random feasible problem with a
planted solution x*, as a pure function of the seed. Each seed draws a structure (dense C with 2 to 200 variables
and cond(C) from 1 to 1e6, sparse C with 5 to 400 variables, 1-D grids with 4 to 200 nodes, or 2-D grids up to 15 x 15
with interpolation and smoothness rows) and combines at random: objective, data, row, and column scaling over up to
24 orders of magnitude; distance of the solution from the unconstrained minimizer (multipliers up to 1e6 times the
curvature); residual size; the fraction of variables pinned by active constraints (interior to vertex); zero and
nearly zero multipliers; duplicated rows; equalities also written as inequalities; dependent equalities; narrow
slabs; loose rows with huge right-hand sides; b = Inf rows; all-zero rows; fixed variables; dense or sparse input.
The reference is a QR null-space solve given the true active set. campaignCheck applies R2, R3, and R7 (R2 also
checks the KKT residuals: primal 1e-7, stationarity 1e-6, complementarity 1e-6). Run with
`test/campaign/lsqCampaignLaunch.sh FIRST LAST OUTDIR [WORKERS] [CHUNK]` (single-threaded workers), summarize with
`lsqCampaignSummarize(OUTDIR)`, and rebuild a failing seed with `lsqCampaignReproduce(seed)`.

## Units

The interior-point iterates do not depend on the units of the variables (columns of C are scaled to unit norm
internally). The accuracy test of exitflag 1 does, for small variables, so the exitflag (1 or 2) and the iteration
count can change with the units. Units change what the accuracy of exitflag 1 means for small variables: a
variable within 1e-3 of the largest is held to 1e-6 of its own size in any units, but a smaller one only to 1e-9 of
the largest, and "largest" compares numbers in different units when the variables have different units. With x =
[speed in rpm (about 10000); angle in rad (about 0.1)], the angle is below 1e-3 of the speed and is held only to
1e-5 rad, 1e-4 of its own size. Variables in the same units (regularizeNd's grid values) do not have this problem.
Callers with mixed units should rescale the variables to comparable magnitudes (common units) before calling
(Examples/a08_example_lsqConstrained_units.m shows how). Constraint rows behave alike: the violation tolerance
is relative to 1 + |rhs|, so a row whose right-hand side is far below 1 in its units gets an absolute tolerance.

## Known gaps

- R3 passes at 99% with little margin (lower bound 99.13%). Non-convergence concentrates in problems with reference
  error between 1e-9 and 1e-8 (90.65% converge), where the solver's error estimate cannot verify 1e-6 with its
  safety factor although x is mostly that accurate.
- **Accepted deviation from R2.** Campaign seed 101704 (reference error 5.9e-6, outside the well-conditioned class)
  returns exitflag 1 with an error of 0.3 (normwise 0.25): 1 inaccurate exitflag 1 in 17635 in the acceptance run.
  It combines a slab of width 6.7e-10, duplicated rows, row and column scaling spread over about 5.5 orders of
  magnitude each, and multipliers about 600 times the curvature. Accepted as is; it is revisited only if such a
  problem shows up in use. Reproduce with `lsqCampaignReproduce(101704)` in test/campaign.
- Problems whose data cancel to a solution far below the data's scale are resolved in absolute terms only (the data
  floor in the error definition). In the equality-only path and two others the solver returns exitflag 1 there
  without saying so; R2 allows it.
- Constraint violation is still measured per row relative to 1 + |rhs|, whose "1" is an
  absolute tolerance in the row's units; the per-variable form (relative to the row's own terms, plus an absolute
  floor) would make it unit-independent too. The campaign's KKT gate (primal violation 1e-7 in natural units) passed
  on every exitflag-1 result of the last pilot.
- R8: the 250x250 fit measured 23.6 s against its 22 s limit (see R8); the limits are absolute times on one machine,
  whose speed varied by about 20% between measurements.
- Infeasibility within a factor of 2 of the tolerance threshold sometimes gives -8 (allowed by R5, message required).
- R2's message for a non-unique x is missing when the singularity does not show in the error estimate (a column of
  zeros in C gives a plain "Converged").
