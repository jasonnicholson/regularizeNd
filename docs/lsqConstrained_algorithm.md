# The lsqConstrained algorithm

This document describes how `lsqConstrained` (source/lsqConstrained.m) solves its problem, step by step, with the
decision rules and constants the code uses. The help text of the function documents its use; the specification
(docs/lsqConstrained_spec.md) states what it must achieve and how that is measured. This document is the bridge: what
the code does and why. Function names in `code` refer to local functions of lsqConstrained.m.

## 1. Problem

$$
\min_x \tfrac{1}{2}\lVert Cx - d\rVert_2^2 \quad\text{s.t.}\quad Ax \le b,\quad A_{eq}x = b_{eq},\quad lb \le x \le ub
$$

with C sparse or dense (regularizeNd produces 10^4 to 10^5 variables, with similar numbers of rows and constraints).
Internally the problem is the convex quadratic program

$$
\min_x \tfrac{1}{2}x^T H x - c^T x \quad\text{s.t.}\quad Gx \le h,\quad Ex = e,
\qquad H = C^T C,\; c = C^T d,
$$

where G stacks the inequality rows and the finite bounds (lower bounds as $-x_i \le -lb_i$, upper as
$x_i \le ub_i$). Its optimality (KKT) conditions, with slacks $s = h - Gx$, inequality multipliers z, and equality
multipliers y, are

$$
Hx - c + G^T z + E^T y = 0,\qquad Gx + s = h,\qquad Ex = e,\qquad s \ge 0,\; z \ge 0,\; s_i z_i = 0.
$$

## 2. Overview

1. Validate the inputs, detect trivially infeasible data, and remove fixed variables (lb == ub).
2. Scale the problem so it is the same for any scaling of C, d, the constraint rows, and the variables.
3. Remove exactly duplicated constraint rows.
4. If there are no inequalities: one KKT solve, refined and verified (section 6).
5. Otherwise: compute a starting point, change to units where it has size one, and run the interior-point method
   (sections 7 and 8). Every iterate that meets the tolerances is *polished* and *verified* (section 9); a verified
   point ends the solve with exitflag 1.
6. If the solution turns out tiny in the current units, change units and run another pass, up to five (section 10).
7. If the constraints could not be satisfied, decide infeasibility with a phase-1 problem (section 11).
8. Map the result back to the original units, with multipliers and output fields (section 12).

The central design decision is in step 5. Meeting the usual interior-point tolerances bounds the residuals, not the
error in x, and on ill-conditioned or degenerate problems the error can be far larger than the residuals suggest. So
exitflag 1 is returned only for a point that has been solved exactly on a guessed active set, checked for
feasibility and multiplier signs, refined against C, and given a per-variable error estimate within the tolerance.
Everything else ends with exitflag 2 or worse and a message that says why.

## 3. Input handling

- **Validation.** C, d, A, b, Aeq, beq, lb, ub must be real and numeric or logical; single and integer types are
  converted to double. Sizes are checked; every error has an identifier (`lsqConstrained:sizeMismatch`,
  `:nonFiniteData`, `:invalidC`, ...). C, d, A, Aeq, and beq must be finite; b, lb, and ub may be infinite but not
  NaN. A scalar lb or ub is expanded to all variables.
- **Options** are an `lsqConstrainedOptions` object (or [] for the defaults: OptimalityTolerance 1e-8,
  ConstraintTolerance 1e-8, MaxIterations 200, Display "off"). The class validates each property when it is set;
  any other kind of options argument is rejected. The problem-struct form `lsqConstrained(problem)` is unpacked first.
- **Trivial infeasibility.** lb > ub, lb = Inf, ub = -Inf, or b = -Inf end the solve with exitflag -2 and x = NaN.
- **Fixed variables.** Variables with lb == ub are removed and their values moved into the right-hand sides
  ($d \leftarrow d - C_{:,fixed}x_{fixed}$, and likewise b and beq). Inequality rows with b = Inf are dropped.
- **x0** is accepted for compatibility and ignored; the method picks its own start (section 7).

## 4. Scaling

All iterations work on a scaled problem, which makes them independent of the units of the data:

- **Columns.** Each column of C is scaled to unit 2-norm: $x_{free} = D\,x_c$ with $D_{jj} = 1/\lVert C_{:,j}\rVert$
  (columns of zeros keep $D_{jj} = 1$). Then $\tilde C = C D$ has a unit diagonal in $H = \tilde C^T\tilde C$.
- **Data.** $x_c = \tau\, x_s$ with $\tau = \lVert \tilde C^T d\rVert_\infty$, the size of the unconstrained solution
  in these units, so the scaled data, gradient, and solution are of order one ($\tau = 1$ when that is zero or not
  finite).
- **Rows.** Every inequality and equality row (after the column scaling) is scaled to unit 2-norm
  (`scaleRows`). All-zero rows are dropped after checking that each is satisfied on its own, to within
  ConstraintTolerance: $b_i \ge -\text{tol}_C$ for an inequality, $|beq_i| \le \text{tol}_C$ for an equality, with the
  right-hand sides taken after removing the fixed variables and dividing by $\tau$. One that is not ends the solve
  with exitflag -2.
- **Bounds** become rows of G: $-I$ rows for finite lower bounds and $I$ rows for finite upper bounds, with
  right-hand sides $lb/(\tau D)$ and $ub/(\tau D)$.

The scaled problem is identical for any rescaling of C, d, the rows of A and Aeq, or the individual variables, so
those choices do not change the iterates. The accuracy of the answer is still judged in the caller's units
(section 9.5), so the scaling factors $\tau D$ are kept and passed along (`opts.unitScale`).

## 5. Duplicate rows

Rows of G that are exact copies of another row (after scaling) are redundant: only the copy with the smallest
right-hand side can be active, and identical active rows make the multipliers non-unique, which defeats polishing.
`nonDuplicateRows` finds them in $O(\mathrm{nnz}(G))$ plus a sort, by hashing each row with two fixed pseudo-random
projections and comparing candidates exactly. The solve runs without them, and they get zero multipliers.

## 6. Problems with equality constraints only

With no inequalities and no bounds the KKT system is linear:

$$
\begin{bmatrix} H & E^T \\ E & 0 \end{bmatrix}\begin{bmatrix} x \\ y\end{bmatrix} = \begin{bmatrix} c \\ e \end{bmatrix}.
$$

It is factored (section 8.4) and solved once. If the result violates the equalities beyond ConstraintTolerance, the
least achievable violation $\lVert E\,\mathrm{lsqminnorm}(E, e) - e\rVert$ decides: above the threshold
$\text{tol}_C\,\lVert 1 + |e|\rVert$ the equalities are inconsistent (exitflag -2); otherwise the solve failed
(exitflag -8). A consistent solution is refined against C and verified exactly as polishing does (section 9), since
the solve with $C^TC$ squares the condition number of C (measured: an error of 1.6e-4 at cond(C) = 3e5 where C itself
determines x to 1e-11). The outcomes: a solve that is not finite, or a refinement that gives no point satisfying the
equalities with a converged estimate, ends with exitflag -8; a verified point (or a singular problem, section 9.4)
with exitflag 1; an unverified point with exitflag 2 and its cause (section 9.6). This path has no interior-point
iterations, no change of units, and no passes.

## 7. Starting point and units

The starting point minimizes a slightly penalized problem,

$$
x_0 = \arg\min_x \tfrac12 x^T H x - c^T x + \tfrac{\rho}{2}\lVert W_0 (Gx - h)\rVert^2
\quad\text{s.t.}\quad Ex = e,\qquad W_0 = \mathrm{diag}(1/\max(1, |h|)),\;\rho = 10^{-10}.
$$

The penalty only keeps the solve well posed where H is singular and the constraints are not; it must stay far below
the curvature of the problem, because on a bound it acts as a ridge penalty toward that bound (a weight of 1e-4
pulled strongly smoothed monotone regularizeNd fits almost to zero).

The iterations then run in units where this start has size one: $x = \kappa u$ with

$$
\kappa = \max\bigl(\lVert x_0\rVert_\infty,\; \max_{i:\,(Gx_0)_i > h_i} |h_i|\bigr)
\quad(\kappa = 1 \text{ when that is zero or not finite}),
$$

the size of the start and of the right-hand sides of the rows it violates (those rows must become active, so they
bound the solution). The objective is divided by $\kappa^2$, right-hand sides by $\kappa$, and multipliers come back
multiplied by $\kappa$. The reason: the tolerances have absolute parts (the "1 +" in $1 + |h|$, and the loosening of
section 8.1), which must be small compared with the solution. When $\kappa$ overestimates the solution badly (by 1e5
to 1e9 in tests: C ill-conditioned, or constraints holding the solution far from the unconstrained minimizer), the
units are changed again (section 10).

## 8. The interior-point method

`pathFollowing` implements an infeasible-start primal-dual path-following method with a safeguarded Mehrotra
predictor-corrector (S. J. Wright, *Primal-Dual Interior-Point Methods*, SIAM 1997, chapter 6, extended to convex
QPs and monotone LCPs).

### 8.1 Loosened inequalities

Every inequality is loosened during the iterations: they work with

$$
h_{iter} = h + \text{relax}\,(1 + |h|),\qquad \text{relax} = \tfrac12\min(\text{tol}_C, 10^{-6})\quad(\texttt{primalLimit}).
$$

Constraint sets with no strict interior (an equality also written as two opposing inequalities, a slab narrower than
the tolerance) then have one; without it the two slacks of such a pair go to zero together, $z/s$ overflows, and the
iterations stall (measured: most such problems with cond(C) $\ge$ 30 stopped with exitflag -8). The loosened rows must
be met to within $\text{primLimit} = \text{tol}_C - \text{relax}$, so the original rows are met to within
$\text{tol}_C$. Equalities are not loosened, but are held to the same primLimit. Polishing (section 9) uses the
original rows.

### 8.2 Initial slacks and multipliers

From $x$ (and y from the start), with $s = h_{iter} - Gx$:

$$
\zeta = \max(1, \max_i(-s_i)),\qquad s \leftarrow \max(s, \zeta),\qquad
\zeta_z = \max\bigl(\zeta, \lVert Hx - c + E^Ty\rVert_\infty\bigr),\qquad z = \zeta\,\zeta_z / s .
$$

This is Wright's $\zeta$ start adapted: slacks dominate the largest violation, every product $s_iz_i = \zeta\zeta_z$
is equal (perfectly centered), and the multipliers start at the size of the gradient they must balance (after a
change of units the multipliers can be 1e5 times the solution; from multipliers of size one the iterations stalled).
Every pass (section 10) applies the same rule to its rescaled x and y; slacks and multipliers are never carried over
from one pass to the next. (`pathFollowing` has an argument for continuing from an interior iterate, but
`interiorPoint` always passes it empty.)

### 8.3 Residuals and convergence measures

At each iterate, with $\mu = s^Tz/m$:

$$
r_d = Hx - c + G^Tz + E^Ty,\qquad r_p = Gx + s - h_{iter},\qquad r_e = Ex - e,
$$

and the measures (`residualMeasures`), all relative to the size of the solution's own terms rather than to $C^Td$ or
the multipliers' forces (which can be far larger and cancel at the solution):

| measure | definition | tolerance |
|---|---|---|
| primRes | $\max_i \lvert r_{p,i}\rvert/(1+\lvert h_i\rvert)$ and $\max_i \lvert r_{e,i}\rvert/(1+\lvert e_i\rvert)$ | primLimit |
| dualRes | $\lVert r_d\rVert_\infty / (1 + \lVert Hx\rVert_\infty)$ | OptimalityTolerance |
| gapRes | $s^Tz / (1 + \lvert x^THx\rvert)$ | OptimalityTolerance |
| roundoff | $\varepsilon \max(\lVert c\rVert, \lVert d\rVert, \lVert Hx\rVert, \lVert G^Tz\rVert, \lVert E^Ty\rVert)/(1+\lVert Hx\rVert)$ | (precision floor of dualRes) |

An iterate *meets the tolerances* when primRes $\le$ primLimit and dualRes, gapRes $\le$ OptimalityTolerance.

### 8.4 Newton system and its factorization

Eliminating ds and dz from the linearized KKT conditions gives the reduced system (`newtonStep`)

$$
\begin{bmatrix} H + G^T W G & E^T \\ E & 0 \end{bmatrix}
\begin{bmatrix} \Delta x \\ \Delta y \end{bmatrix} =
\begin{bmatrix} -r_d - G^T\bigl((z\circ r_p - r_c)/s\bigr) \\ -r_e \end{bmatrix},
\qquad W = \mathrm{diag}(z/s),
$$

then $\Delta s = -r_p - G\Delta x$ and $\Delta z = (-r_c - z\circ\Delta s)/s$, where $r_c$ is the target for
$s\circ z$. The matrix has the sparsity of $C^TC + A^TA$ and is factored once per iteration (`factorKkt`), using
MATLAB's `decomposition`:

- Without equalities: Cholesky of $K + \delta_P I$, falling back to LDL.
- With equalities: LDL of $\begin{bmatrix} K + \delta_P I & E^T\\ E & -\delta_E I\end{bmatrix}$.
- Regularization levels $(\delta_P, \delta_E)$: the base $(10^{-14}, 10^{-14})$ set by `interiorPoint`, then
  `factorKkt` escalates to $(10^{-12}s_K, 10^{-12})$ and $(10^{-8}s_K, 10^{-8})$, with $s_K$ the largest diagonal
  entry of K (at least 1). A level is used if it factors and passes a probe solve; if a later solve fails or is not
  finite, the next level is factored.
- Every solve is followed by iterative refinement against the *unregularized* matrix (`refinedSolve`, up to 10
  steps, to a residual of $10^{-14}(1 + \lVert\text{rhs}\rVert_\infty)$), which removes the bias of the
  regularization.

Because H has a unit diagonal and the data are of order one, these regularizations are relative.

### 8.5 Predictor-corrector direction

1. **Affine predictor:** solve with $r_c = s\circ z$; take the largest step $\alpha_a$ keeping s, z nonnegative; set
   $\mu_{aff} = (s + \alpha_a\Delta s_a)^T(z + \alpha_a\Delta z_a)/m$ and the centering $\sigma = (\mu_{aff}/\mu)^3$.
2. **Mehrotra corrector:** solve with $r_c = s\circ z + \Delta s_a\circ\Delta z_a - \sigma\mu$ (reusing the
   factorization) and find its step length inside the neighborhood (section 8.6).
3. **Safeguard:** if the Mehrotra step is shorter than 0.1, the plain path-following (Newton) direction with
   $r_c = s\circ z - \sigma_s\mu$, $\sigma_s = \min(\max(\sigma, 0.05), 0.5)$, is computed. It replaces the Mehrotra
   step if it gives a positive step, or if the Mehrotra step was zero; otherwise the short Mehrotra step is taken.
   `output.safeguardSteps` counts the safeguarded steps.

### 8.6 Neighborhood and step length

Every accepted iterate stays in the neighborhood

$$
\mathcal N(\gamma, \beta) = \Bigl\{ s, z > 0,\;\; s_i z_i \ge \gamma\mu,\;\;
\lVert r_k\rVert_2 \le \max\bigl(\beta\,\tfrac{\lVert r_{k,0}\rVert_2}{\mu_0}\,\mu,\; \text{floor}_k\bigr)\Bigr\}
$$

for each residual block $k \in \{d, p, e\}$, with $\beta = 100$ and $\gamma = \min(10^{-3}, 0.99\min_i(s_iz_i)/\mu_0)$,
and every step gives sufficient decrease $\mu(\alpha) \le (1 - 0.01\alpha)\mu$. The floors are

$$
\text{floor}_d = \text{tol}_O\,(1 + \lVert Hx\rVert_\infty),\qquad
\text{floor}_p = \text{primLimit}\,\lVert 1 + |h|\rVert_2,\qquad
\text{floor}_e = \text{tol}_C\,\lVert 1 + |e|\rVert_2 .
$$

They are on the scale of the convergence tests, so a residual near its tolerance does not block a step, and they
absorb the error of the regularized linear algebra, which the exact-arithmetic theory does not model. They are not
the same tests: they bound 2-norms, so floor_p and floor_e are looser than the per-row primRes test, and floor_d is
stricter than the infinity-norm dualRes test (a dual residual that meets its tolerance can still limit a step).
`neighborhoodStep` starts from $\alpha = \min(1, 0.995\,\alpha_{max})$ ($\alpha_{max}$ keeps s and z positive) and
backtracks by 0.9 until all conditions hold, down to $10^{-12}$ (then 0). The residuals along the step are evaluated
as $r + \alpha J$ from the computed direction, so the checks use the actual residuals, not idealized ones.

### 8.7 Progress and stopping

- **Tolerances met:** the iterate is polished and verified (section 9). Verified: exitflag 1, done. Not verified:
  the iterations continue, now measuring progress by the error estimate of the polished points (and by $\mu$ while
  the relative gap is above $\varepsilon$); the most accurate point that met the tolerances is remembered. If the
  solution is below $10^{-3}$ in the current units and another pass is allowed, the pass ends here, unverified, so the
  units can change (section 10).
- **Stall:** no 10% improvement of the progress measure in 10 iterations. Before the tolerances were met, the
  measure is $\max(\text{primRes}/\text{primLimit}, \text{dualRes}/\text{tol}_O, \text{gapRes}/\text{tol}_O)$.
  - If a point met the tolerances: that point, exitflag 2, with its error estimate and cause.
  - Otherwise the best iterate: exitflag 2 if primRes $\le$ primLimit and dualRes and gapRes are within 1000 times
    $\max(\text{tol}_O, \min(\text{roundoff}, 10^{-5}))$ (`atPrecisionLimit`), else exitflag -8. When primRes
    $\le$ primLimit, the best iterate is also polished, since rounding in the Newton directions can stop the
    iterations with the active set already clear: if that verifies, the result is exitflag 1 (even over a -8);
    if not and the flag is 2, x becomes the polished point and its cause is added to the message.
- **MaxIterations:** exitflag 0, or, when a point met the tolerances, the most accurate such point with exitflag 2.
- **Non-finite iterates, a non-finite search direction, or a failed factorization:** exitflag -8. If a point met the
  tolerances earlier, that point is returned (still exitflag -8, with a note giving its error estimate).
- **Phase 1** (section 11) runs only after a stall, or at MaxIterations when no point met the tolerances, and only
  if the best iterate violates the constraints (primRes > primLimit). It does not run after a numerical failure.

## 9. Polishing and verification

### 9.1 Active-set guesses

`finalizeIterate` estimates $\nu_{IP}$, the inverse curvature on the free directions from the interior-point
factorization (`inverseNorm`: Higham's 1-norm estimator `normest1` on the leading block of the inverse KKT matrix),
and tries up to three guesses of the active set, skipping repeats:

1. rows with $z_i > s_i$;
2. rows with $z_i\,\nu_{IP} > |h_i - G_ix|$ (the multiplier's displacement against the distance to the original
   row; $s$ belongs to the loosened rows);
3. rows with $z_i > 10^4 s_i$.

The first guess that polishes to a verified point is accepted. Otherwise the most accurate polished point is kept,
with what limited it. If no guess polishes at all, the unpolished iterate is kept with a rough bound
$\max(\lVert r_d\rVert_\infty\nu_{IP},\, \min(|h_i - G_ix|, z_i\nu_{IP}),\, \text{floor}\cdot\nu_{IP})$ relative to x,
used only to describe the failure.

### 9.2 Active-set refinement

`polishSolution` holds the guessed rows as equalities, solves (section 9.3), and repairs the guess, for up to 10
rounds, stopping if a guess repeats (the refinement is cycling). Each round, in the code's order:

1. **Opposite rows** (a slab $a^Tx \le b_1$, $-a^Tx \le b_2$, or the lower and upper bound of one variable; found by
   `oppositeRows` with a hash and a row tolerance of $10^{-12}$) are never held together; the side with the larger
   interior-point multiplier is held. The released partner may then be violated up to ConstraintTolerance of its own
   terms, so constraints inconsistent by less than the tolerance still converge.
2. **Solve** (section 9.3). A failed solve ends the polishing with no result.
3. **Rounding of a row** is measured by the terms it is computed from, not by $1 + |h|$:
   $\text{rowTerms}_i = |G_i||x| + |h_i| + \lVert G_i\rVert_1\lVert x\rVert_\infty$ and
   $\text{roundTol}_i = \max(10^3\varepsilon\,\text{rowTerms}_i,\; \lVert G_i\rVert_1\,\delta_x)$, where $\delta_x$ is the
   largest error estimate of x (section 9.3) capped at rtol times the size of x. (In units where the solution is
   tiny, the "1" would hide violations as large as the solution itself; measured, an 8e-2 error with exitflag 1.)
   Rows not held and violated by more than roundTol are marked *violated*; held rows with negative multipliers are
   marked *negative*.
4. **Equalities that miss** by more than $\max(\max(10^3\varepsilon, \text{tol}_C)\,\text{terms}, \lVert E_i\rVert_1\delta_x)$
   end the polishing with no result.
5. **Held rows that miss** by more than $\max(\text{roundTol}, \text{tol}_C\,\text{rowTerms})$ are released (a guess can
   hold rows that cannot all hold) and the round is repeated.
6. **Accept:** if the point is feasible to rounding, no held multiplier is negative, and its residuals meet the
   tolerances (`attempt.ok`), the error estimate is completed (the extra rounding patterns and held-row misses of
   section 9.3, and the disagreement floor below) and judged (section 9.5).
7. If nothing is negative or violated but the point still fails `attempt.ok`, the polishing ends with no result.
8. **Degenerate rows:** if the only negative multipliers are at the rounding level (within `multiplierTol`, section
   9.3), those rows are released in a trial solve. If x moves by less than its tolerance, or by less than twice the
   released point's own error estimate (per variable), the sign does not matter for x and the held point is accepted;
   when the move is not within twice the released point's estimate, it is added to the held point's estimate. If
   neither holds, the two points disagree: half the move is kept as a floor on the error of whatever is accepted
   later at this iterate (in this or a later guess), and the refinement continues. (Tolerating rounding-level signs
   without this test accepted wrong active sets with errors up to 0.5.)
9. **Repair:** drop the negative rows, add the violated rows, and start the next round.

### 9.3 One polishing solve

`polishAttempt` solves the equality-constrained problem with the held rows $E_A$ (equalities plus held
inequalities), for the *change* from the interior iterate $x_0$ and its multipliers $w_0$:

$$
\begin{bmatrix} H & E_A^T \\ E_A & 0 \end{bmatrix}\begin{bmatrix}\Delta x\\ \Delta w\end{bmatrix} =
\begin{bmatrix} -(g(x_0) + E_A^Tw_0) \\ e_A - E_Ax_0\end{bmatrix},\qquad g(x) = C^T(Cx - d).
$$

Where the answer is not unique (C singular on the free directions, or dependent held rows), the regularized solve
picks the smallest change, so x stays inside the set of minimizers near the interior iterate, and the multipliers
split closest to $w_0$.

**Refinement against C (corrected seminormal equations).** Forming $C^TC$ loses the directions where C is small
compared with its largest singular value (measured: a relative curvature of 1e-13 along the constant vector of a
strongly smoothed fit, and a 4e-3 error after one solve). So the stationarity residual is recomputed from C itself,
$g(x) = C^T(Cx - d)$, and x is corrected with the same factorization, up to 6 times (Björck's corrected seminormal
equations). Each step reduces the error by about the factor that forming $C^TC$ lost.

**Per-variable error estimate.** Each correction c (a vector) is measured by its weighted size
$\max_i |c_i|/\text{tol}_i$ (section 9.5), and successive sizes give the ratio q of one correction to the previous
(the initial solve counts as contracting). With $c_{prev}$ the previous correction, the estimate of each variable is:

- weighted size $\le 10^{-3}$ (far below the tolerance): the refinement ends; the estimate is $|c|$, or
  $10\max(|c|, |c_{prev}|)$ if the previous step was not contracting ($q_{prev} \ge 0.5$);
- this and the previous step contracting ($q, q_{prev} < 0.5$): $\max(|c|, q'|c_{prev}|)\,q'/(1 - q')$ with
  $q' = \max(q, q_{prev})$;
- this step contracting after one that was not (one small correction is noise, not convergence; measured, an
  estimate of 1e-8 for an error of 1e-6): $10\max(|c|, |c_{prev}|)$;
- growing ($q > 2$) and above the tolerance: divergence, the estimate is infinite and the refinement ends;
- otherwise (stagnating, the noise left in x): $10\max(|c|, \min(|c_{prev}|, 2|c|))$.

Variables on a held bound are set exactly to the bound (the iterate's rounding of the loosened rows can be far larger
than the solution), with an error of $\varepsilon$ times their size.

**Rounding estimate.** A converged refinement can still be biased by the rounding in the gradient it drives to zero
(measured: estimates of 6e-7 for errors of 5e-5 when the residual is large). `roundingError` propagates a perturbation
of the size of that rounding through the same factorization: each residual entry's rounding is modelled as $\varepsilon$
times the 2-norm of the products it sums (a random walk, rather than the 1-norm worst case, which overestimated single
variables 100-fold), with fixed pseudo-random signs, for $Cx - d$ (mapped by $C^T$), $C^Tr$ and the multipliers'
forces, and the held rows' residual. Ten times the response enters each variable's estimate (a per-variable maximum).
One sign pattern can cancel by chance, so a point about to be accepted is checked with two more patterns (one solve
with two right-hand sides, without refinement); all three for every attempt added 13% to the time of a 250x250 fit.

**Multiplier tolerance.** `multiplierTol` is ten times the larger of the rounding response of the held multipliers
(from the same solve) and the last refinement correction of the held multipliers. A multiplier of a degenerate row
(zero in exact arithmetic) comes out as rounding of either sign (measured: -1e-12 against a largest multiplier of
0.3), and section 9.2 tests such rows by releasing them.

**Held rows that miss.** If held rows or equalities miss by more than rounding ($10^3\varepsilon$ of their terms) at
a point about to be accepted, the displacement that the miss causes (one solve) enters the estimate as a per-variable
maximum (`heldMissError`).

### 9.4 Singular problems

When the estimate exceeds the tolerance, `polishedResult` estimates the inverse curvature on the free directions from
the *polishing* factorization ($\nu$, with its maximizing direction v; not the $\nu_{IP}$ of section 9.1). The problem
is called singular (x not unique) only if $\nu \ge 0.1/\delta_P$ *and* C itself annihilates v:
$\lVert Cv\rVert \le 10^4\varepsilon\sqrt{\lVert H\rVert_1}\lVert v\rVert$. Curvature at the regularization level alone is
not enough: a full-rank C with cond(C) = 3e7 has cond($C^TC$) = 1e15, and calling that singular accepted errors up to
1.3. A singular polished point is accepted with exitflag 1 and a message that x is one of the minimizers (C*x, the
residual, and the objective are unique). A singularity that does not show in the estimate (a column of zeros in C,
whose rounding response is exactly zero) is not detected, and the message is a plain "Converged".

### 9.5 The accuracy test

Each variable's tolerance is the sum form of ODE solvers, in the caller's units (`componentTolerance`):

$$
|x_i - x^*_i| \le \text{rtol}\,|x_i| + \text{atol},\qquad \text{rtol} = \max(10^3\varepsilon,\; 100\cdot\text{OptimalityTolerance}),
\qquad \text{atol} = 10^{-3}\,\text{rtol}\,\max_j|x_j|,
$$

where the maximum is over the free variables and the ratio $10^{-3}$ is that of ode45's defaults. Variables within
$10^{-3}$ of the largest are thus held to rtol of their own size, in any units; smaller ones to $10^{-3}$ rtol of the
largest. In the iteration units, variable i's tolerance is divided by its units factor $\tau D_{ii}\kappa$.

`errEst` is the largest ratio of a variable's error estimate to its tolerance, times rtol; the point is accepted when
$\text{errEst} \le \text{rtol}$. When the whole solution is smaller than $\sqrt\varepsilon$ in the iteration units it
is treated as zero for this test, and the tolerance gets an absolute allowance of $\text{rtol}\sqrt\varepsilon$.
`errContract` is the same ratio without that allowance; section 10 uses it to re-check such a point in its own units.

### 9.6 What exitflag 2 reports

When no polished point meets the tolerance, the message gives the estimate as a multiple of the tolerance and the
cause (`limitCause`). With the rounding part of the estimate ($\varepsilon$ times the largest gradient term, times
$\nu$) at least 10% of the estimate:

- and $C^TC$ well conditioned on the free directions (condition estimate < 1e6): *rounding limits the attainable
  accuracy* (residual or multipliers large compared with the solution's own terms);
- and $C^TC$ ill-conditioned (condition estimate $\ge$ 1e6): *the problem is ill-conditioned*, with the condition
  estimate of $C^TC$ and of C.

With the rounding part below 10%: *the active set could not be pinned down* (nearly active constraints with nearly
zero multipliers). An infinite estimate (the refinement diverged) is reported as the same multiple, infinite. If no
guess polished at all, the message says the constraints near the solution could not be split into active and
inactive ones consistently.

## 10. Passes and changes of units

`interiorPoint` runs up to five passes of the method in different units $\kappa$, all sharing MaxIterations. After
each pass:

1. If the iteration count has reached MaxIterations, the solve ends. (This check comes first, so a pass that ends
   there with a point verified only in absolute terms keeps exitflag 1; the specification lists this among its known
   gaps.)
2. A pass ending with exitflag 1: if the solution is at least $\sqrt\varepsilon$ in the current units, or is zero, or
   `errContract` $\le$ rtol, the solve ends. *Zero* means: below $\varepsilon^2$, or every row with a positive
   multiplier and every equality has a zero right-hand side (x is then the rounding left of zero; measured 1e-17 to
   1e-30). Otherwise the point is verified only in absolute terms: it is reported as exitflag 2 for now, and the next
   pass restarts from it in its own units: $x \leftarrow x/r$, $y \leftarrow y/r$, $\kappa \leftarrow \kappa r$ with
   $r = \lVert x\rVert_\infty$.
3. A pass ending unverified: if no iterate of the pass met the tolerances, the solve ends. Otherwise, if the last such
   iterate is below 0.5 in the current units (and above $\varepsilon^2$), the next pass restarts from it in its own
   units the same way; if not, the solve ends.

Every restart computes fresh slacks and multipliers (section 8.2): the old slacks belong to the old loosened rows,
which in the new units are violated by about relax/r (100 times the solution, measured), and continuing from them
failed. The result returned is the best over the passes, ranked by exitflag 1, 2, 0, -8, -2 (the later pass on ties,
except that an unverified pass does not replace a result verified in absolute terms). The message of a result
verified only in absolute terms is written after the last pass, with the final iteration count.

## 11. Infeasibility (phase 1)

When a solve ends with the constraints unsatisfied (section 8.7 says when), `phaseOneInfeasible` solves, with the same
interior-point method,

$$
\min_{x, t}\; \tfrac12\lVert w_H\circ t\rVert^2 + \tfrac12\lVert w_E\circ(Ex - e)\rVert^2
\quad\text{s.t.}\quad Gx - t \le h,\qquad w_H = 1/(1 + |h|),\; w_E = 1/(1 + |e|),
$$

which is always feasible with a strict interior. Its iterations stop as soon as they meet the tolerances; they are not
polished (phase 1 needs its objective and duality gap, not an accurate x). Its optimum is the least weighted
violation; at the optimum the multipliers form a Farkas certificate whenever the optimum is nonzero. A point violating
every row by at most ConstraintTolerance of its row tolerance has objective at most $(m + p)\,\text{tol}_C^2/2$, so:

- if the weak-duality lower bound (objective minus duality gap) exceeds that, the problem is **infeasible**: exitflag
  -2, with the least violation in the message;
- if the objective is below it, the problem is **feasible** and the main solve failed: the main solve's exitflag (-8,
  or 0 at MaxIterations) is kept, and the message says so;
- otherwise phase 1 is solved again with a gap tolerance $10^{-3}$ times its objective (an infeasibility of 1e-6 has
  an optimum near 1e-12, far below the gap left at the default tolerance), up to four solves in all; if that does not
  decide, the message says the constraints appear infeasible but could not be proven so, and the main solve's
  exitflag is kept.

If phase 1 itself does not converge, the message says feasibility is undecided. Weighting each row by its own
tolerance keeps one row with a huge right-hand side from loosening the test for the others. With only equality
constraints, the least-squares violation from `lsqminnorm` is used instead (section 6).

## 12. Output

- **x:** $x_{free} = \tau D\kappa\,u$, with $\kappa$ and u from the pass whose result is returned, and the fixed
  variables restored.
- **resnorm, residual:** $\lVert Cx - d\rVert^2$ and $Cx - d$ in the original units.
- **lambda:** the objective in the original units is $\tau^2$ times the scaled one, so every multiplier is $\tau$
  times the scaled one, divided by its row scale (general rows) or by $D_{jj}$ (bounds). Dropped duplicate rows get
  zero. A fixed variable gets the multiplier that balances the gradient, split so lower and upper are both
  nonnegative. The sign convention matches lsqlin's:
  $C^T(Cx-d) + A^T\lambda_{ineqlin} + A_{eq}^T\lambda_{eqlin} - \lambda_{lower} + \lambda_{upper} = 0$.
- **output:** iterations (over all passes), constrviolation (in the original units), firstorderopt (the infinity
  norm of the gradient of the Lagrangian), algorithm, safeguardSteps, and message.

## 13. Exitflags

| exitflag | meaning |
|---|---|
| 1 | Converged and verified: an exact optimality point of its active set (feasible, nonnegative multipliers) whose estimated error meets every variable's tolerance; or, for a detected singular problem, one of the minimizers (said in the message). |
| 2 | The tolerances were met (or the iterations stopped at the precision limit with the constraints satisfied), but x could not be verified; the message gives the accuracy reached and the cause. Positive, but only 1 means verified. |
| 0 | MaxIterations reached. |
| -2 | Infeasible: proven by phase 1, inconsistent equalities, or evident from the data (then x is NaN). |
| -8 | No progress or numerical failure; the message gives the measures and, where known, what phase 1 found. x can be a point that met the tolerances before the failure. |

## 14. Constants

Named constants:

| constant | value | where | role |
|---|---|---|---|
| $\delta_P, \delta_E$ | 1e-14 | interiorPoint | base KKT regularization (factorKkt escalates to 1e-12, 1e-8) |
| START_PENALTY | 1e-10 | interiorPoint | constraint penalty of the starting point |
| MAX_PASSES | 5 | interiorPoint | passes (changes of units) |
| RESCALE_BELOW | 0.5 | interiorPoint | solution size that triggers a change of units |
| MIN_RATIO | $\varepsilon^2$ | interiorPoint | sizes treated as zero |
| relax | $\tfrac12\min(\text{tol}_C, 10^{-6})$ | primalLimit | loosening of the inequalities |
| NEIGHBORHOOD_BETA | 100 | pathFollowing | neighborhood residual bound $\beta$ |
| $\gamma$ | $\min(10^{-3}, 0.99\min(s\circ z)/\mu_0)$ | pathFollowing | neighborhood centrality |
| MEHROTRA_MIN_STEP | 0.1 | pathFollowing | shorter Mehrotra steps try the safeguard |
| SIGMA_MIN, SIGMA_MAX | 0.05, 0.5 | pathFollowing | safeguard centering range |
| STALL_WINDOW | 10 iterations, 10% | pathFollowing | stall detection |
| RESCALE_EARLY | 1e-3 | pathFollowing | ends a pass early for a change of units |
| MAX_ROUNDS | 10 | polishSolution | active-set refinement rounds |
| ROW_TOL | 1e-12 | oppositeRows | opposite-row detection |
| REFINE_STEPS | 6 | polishAttempt | corrected seminormal refinement steps |
| ROUND_SAFETY | 10 | polishAttempt | factor on the rounding estimate and multiplierTol |
| rtol | $100\cdot\text{tol}_O$, at least $10^3\varepsilon$ | relativeTolerance | per-variable relative tolerance |
| ABS_FRACTION | 1e-3 | componentTolerance | atol / (rtol max\|x\|) |
| floor | $\sqrt\varepsilon$ | accuracyTarget | solutions treated as zero in the current units |
| WELL_CONDITIONED | 1e6 | limitCause | condition estimate of $C^TC$ that separates the two rounding causes |
| MAX_ATTEMPTS | 4 | phaseOneInfeasible | phase-1 solves in all (three re-solves) |

Other thresholds in the code:

| value | where | role |
|---|---|---|
| 0.995, 0.9, 0.01, 1e-12 | neighborhoodStep | fraction to the boundary, backtracking factor, sufficient decrease, smallest step |
| 1000 times, roundoff capped at 1e-5 | atPrecisionLimit | precision-limit test |
| 1e4 | finalizeIterate | third active-set guess |
| $10^3\varepsilon$ | polishSolution | rounding of a row relative to its terms |
| 1e-3, 0.5, 2, 10 | polishAttempt | refinement: negligible size, contraction, divergence, noise factor |
| $0.1/\delta_P$, $10^4\varepsilon$ | polishedResult, annihilated | singular test |
| 10 steps, 1e-14 | refinedSolve | iterative refinement of each solve |
| 1e-3 | phaseOneInfeasible | gap tolerance of a phase-1 re-solve, relative to its objective |

## 15. Cost

Each interior-point iteration factors one sparse symmetric matrix with the sparsity of $C^TC + A^TA$ (plus E) and
solves with it two or three times (predictor, corrector, possibly the safeguard). In the specification's acceptance
campaign (December 2026, 20000 random problems) the median iteration count was 10 and the 99th percentile about 80.
Polishing factors the equality-constrained KKT matrix of each attempt and solves with it up to about ten times (the
solve, its refinement, and the rounding estimate); in a profile of a 250x250 monotone regularizeNd fit (December
2026) it took about two thirds of the solve time. `inverseNorm` costs a few solves when it runs.

## 16. Guarantees and their limits

In exact arithmetic, for a feasible problem, the iterations converge: a feasible convex QP always has a solution, its
optimality conditions form a monotone linear complementarity problem, and for such problems the safeguarded step stays
in $\mathcal N(\gamma, \beta)$ for every step length up to a positive constant depending on the problem, the start,
and the parameters, so every iteration reduces $\mu$ by a fixed factor (Wright 1997; Y. Zhang, SIAM J. Optim. 4,
1994). Accepted Mehrotra steps reduce it by at least 0.999. Not covered:

- floating-point error and the regularization and refinement in the solves (the residual floors absorb it, and the
  accuracy of x is what the polishing estimate certifies or reports);
- active constraints with multipliers at the rounding level of the gradient, when the residual is very large compared
  with the solution's own terms: double precision cannot decide whether they are active;
- the changes of units between passes and the choice among their results;
- the stopping rules (stall window, MaxIterations), which can end a run the theory says would converge;
- the fallback to a short Mehrotra step when the safeguarded step finds no step (possible only through rounding);
- the iteration count: the polynomial bounds in the references need a specific starting point this code does not use.

The per-variable error estimate is a heuristic with safety factors, validated by the randomized campaign of the
specification rather than proven. Measured performance, the acceptance results, and the known gaps (including one
accepted inaccurate exitflag 1) are in docs/lsqConstrained_spec.md.
