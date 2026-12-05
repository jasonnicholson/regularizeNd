# Plan: Fast Diagonalization Method (FDM) solver for regularizeNd

This is a living plan, worked through over several sessions on different days. Each session starts from this file and does not rely on chat history.

## 0. Status and how to resume

| Phase | Status | Notes |
|---|---|---|
| 0a. **Gate:** FDM learning (Part A) and exam | in progress (A1) | Teaching follows `ai/learn-path.md` Part A; the exam follows `ai/exam-protocol.md`. **Nothing below starts until this phase is passed.** |
| 0b. Benchmark harness | not started | Built from the scripts in `ai/probes/` |
| 1. C1 exact direct solver | not started | |
| 2. PCG + FDM preconditioner (C2, C4) | not started | |
| 3. Small-smoothness robustness and defaults | not started | |
| 4. Docs and example | not started | |

`ai/learn-path.md` is the single FDM curriculum:
- **Part A is Phase 0a.** It ends with an exam given by a separate testing agent, and the exam is the gate.
- **Part B runs alongside the implementation phases.** Its stage table lists which phase each stage supports.

Teaching and testing happen in separate sessions.

**To resume in a new session:**
1. Read §0, §1 and §2 of this file.
2. Read the newest `ai/responseN.md`, if one is newer than the last round in §1. Those files hold the user's inline reactions.
3. Work on the first phase in the table that isn't done. Update the table and §1 before ending the session.

Nothing in `source/` has been changed yet.

## 1. Rounds and decisions log

**Round 1 (2026-12-03).** Initial investigation and prototype probes; the results are in §3. Finding: regularizeNd's regularizer is a Kronecker sum of 1D operators, so FDM solves it exactly on any rectilinear grid, including non-uniform ones.

**Round 2 (2026-12-05).** First round of trimming and shaping, from `ai/response1.md`:
- **Linear extrapolation is a core property.** The multilinear null space in `docs/theory_regularizer.md` must be preserved exactly. Any method that changes the boundary behaviour is out.
- **DCT is dropped, for focus.** Its value is low unless a single axis is long and evenly spaced, for example the 1000-point axis in a `[50 1000 70]` grid. This removes the old "DCT axes" phase, the per-axis basis policy and the DCT preconditioner. The reasoning is kept in §6 so it doesn't have to be worked out again.
- **The Python and Julia ports are dropped from the plan.** They are not of prime importance.
- **Phase 0a added:** a walkthrough of the notation and the math, done with the user.
- **FDM learning path** split out to `ai/learn-path.md`, to run in separate sessions.
- **Probe scripts** copied from the session scratchpad to `ai/probes/` so they survive between sessions.

**Round 3 (2026-12-05).** From `ai/response2.md`:
- **Phase 0a is a hard gate.** A teaching agent teaches FDM until the learner can pass an exam. A separate testing agent, tough but fair, sets the exam; it covers FDM and understanding of this plan. Nothing after 0a starts until the exam is passed.
- **The learning path and Phase 0a are aligned.**
  - `ai/learn-path.md` Part A (stages A1–A6) is Phase 0a.
  - The separate walkthrough topics were folded into those stages.
  - `ai/fdm-walkthrough.md` is now the teaching agent's running artifact.
  - Part B (B1–B4) is scheduled against Phases 2 and 3.
- **`ai/exam-protocol.md` added.** It holds the competencies tested (published, so the exam is fair), the format, the grading rubric and the pass bar, and how attempts are recorded in `ai/exam/`.

## 2. The idea in one screen

regularizeNd solves the normal equations

```
K z = Aᵀy,    K = AᵀA + R,    R = Σ_k c_k² · (R_k applied along axis k),    R_k = D_kᵀ D_k
```

- `D_k` is the (n_k−2)×n_k interior-only second-difference matrix built by `secondDerivativeWeights` (`source/regularizeNdMatrices.m:499`). It works for any spacing.
- `c_k = s_k · sqrt(m / nEq_k) · (xmax_k − xmin_k)²` (`regularizeNdMatrices.m:435-445`). Here `m` is the number of scattered points and `nEq_k = (n_k−2)·∏_{j≠k} n_j`.
- **"R_k applied along axis k"** is the Kronecker product of `R_k` with identities. With MATLAB's column-major `z(:)` and the first axis varying fastest, the factor for axis 1 sits on the *right*. In 2D that gives `R = c_1²·kron(I_{n2}, R_1) + c_2²·kron(R_2, I_{n1})`. Phase 0a pins this ordering down carefully.

**FDM:**
1. Factor each 1D operator once, densely: `R_k = V_k diag(μ_k) V_kᵀ`. This is an n_k×n_k symmetric eigenproblem.
2. Then `R = V Λ Vᵀ` with `V = ⊗ V_k` and `Λ = Σ_k c_k² μ_k`, broadcast along axis k.
3. Applying `(αI + R)⁻¹ r` takes three steps: multiply by `V_kᵀ` along each axis, divide elementwise by `α + Λ`, then multiply by `V_k` along each axis.
4. The cost is about `2·N·Σ n_k` flops, all of it dense matrix multiplication. There is no fill-in, and memory is O(N + Σ n_k²).

**Problem classes (detected from A's actual weights):**

| Class | Condition | Solve |
|---|---|---|
| C1 | `AᵀA = αI`: every node observed with the same total weight. Any interpMethod qualifies, because the Lagrange weights at a node are a delta. | One FDM apply. Exact and direct. |
| C2 | `AᵀA` diagonal but not constant: a subset of nodes, duplicate points, or **any `nearest` fit** | PCG with the FDM preconditioner `αI + R` |
| C4 | General scattered linear or cubic data | PCG with the FDM preconditioner |

C3 is parked; see §6. Until then it is handled as C4.

## 3. Evidence (MATLAB R2026a, 2026-12-03, scripts in `ai/probes/`)

| Probe | Script | Result |
|---|---|---|
| C1, 3D 30×40×50, one non-uniform axis | `fdmProbe.m` | `regularizeNd` 4–6 s; FDM 0.013 s. They agree to 1.8e-5, which is within the conditioning of the problem: the normal-equation residuals are 5e-5 and 2e-4. |
| C1, 3D 60×70×80 | (earlier version of `fdmProbe.m`) | **195 s vs 0.014 s**, agreeing to 3e-8 |
| C2/C4, 3D 40×50×60, s = 1e-2 | `fdmProbe2.m` | PCG+FDM: 12–16 iterations, 0.2–2.9 s. `regularizeNd`: 10–65 s. Agreement ≤1e-11. |
| Same, s = 1e-3 / 1e-4 / 1 | `fdmProbe3.m` | 23–57 / 117–806 / 6–8 iterations. At s = 1, PCG hits flag 3 (stagnation) with tol 1e-10. |
| 2D 200×300, 40 % of nodes missing | `fdmProbe.m` | 12 iterations, 0.09 s vs 0.21 s. Jacobi-preconditioned PCG made no progress. |
| DCT preconditioner (dropped) | `dctProbe.m` | About 3× the FDM iteration count at s = 1e-2 |

Takeaways:
- The payoff is large in 3D and above, modest in small 2D problems, and nothing in 1D.
- Iteration count rises steeply as smoothness falls. That is the main risk.

## 4. Phases

### Phase 0a: the gate (FDM learning, Part A, and exam)

- **Teaching** follows `ai/learn-path.md` Part A, stages A1–A6:
  - A1: notation;
  - A2: the technique;
  - A3: the gap inventory;
  - A4: FDM applied to regularizeNd, including the worked 4×3 example and the C1 solve;
  - A5: preconditioning and limits;
  - A6: understanding this plan.
- As it goes, the teaching agent writes `ai/fdm-walkthrough.md`. Each identity in it is checked by MATLAB scripts in `ai/probes/walkthrough/`.
- **The exam** is given by a separate testing agent in a fresh session, under `ai/exam-protocol.md`. It covers the published competencies N, T, R, P, L and G.
  - Pass bar: every competency scores at least 2/3, the total is at least 14/18, and the from-scratch FDM implementation is correct.
  - Attempts are recorded in `ai/exam/attempt-N.md`.
- **Done when** an attempt passes.
- **If an attempt fails:** teaching resumes on the tester's gap report, and the retest uses new questions.

### Phase 0b: benchmark harness (no API change)

- Turn `ai/probes/` into `test/benchmarks/benchmarkFdm.m`, covering:
  - C1/C2/C4 × 2D/3D/4D × linear/cubic/nearest × s ∈ {1, 1e-2, 1e-3, 1e-4} × uniform/non-uniform grids, with a long-axis case such as `[50 1000 70]`.
- Record time, iterations and the backward error `‖Kz − b‖ / (‖K‖‖z‖ + ‖b‖)`.
- Done when there is a results table in `ai/` (moved to `docs/` in Phase 4), a default PCG tolerance that avoids the flag-3 stagnation, and a measured memory/time limit for the dense `V_k`.

### Phase 1: C1 exact direct solver

- New in `source/+internal/`:
  - `fdmFactors(xGrid, smoothness, nScattered)` returns `struct(V, mu, c)`.
  - `fdmApply(F, alpha, r)` applies `(αI + R)⁻¹` to an N-D array.
  - `classifyFidelity(A, nGrid, tol)` returns the class and `α`.
  - A shared second-difference helper, so `regularizeNdMatrices` and FDM use one source of truth. The outputs of `regularizeNdMatrices` do not change.
- `regularizeNd.m` gets the solver option `"fdm"`. This phase implements C1; C2 and C4 temporarily fall back to `"normal"` with a clear message.
- Tests in a new `test/TestRegularizeNdFdm.m`:
  - Backward-error agreement with `"\"` in 2D, 3D and 4D, on uniform and non-uniform grids, for all interpMethods, with vector smoothness and with a zero-smoothness axis.
  - A trilinear input is reproduced to round-off.
  - Classification is robust to round-off near nodes.

### Phase 2: PCG + FDM for C2 and C4

- PCG on `K` with `fdmApply` as the preconditioner.
- A matrix-free `K` apply, `Aᵀ(A z) + R z`, compared against assembled sparse `K`.
- Choose `α` by benchmarking mean diagonal, mean row-sum and median.
- Reuse `maxIterations`, `solverTolerance` and `internal.handleIterativeSolverExitFlag`. Keep `internal.getRegularizeNdHooks` able to inject the solver.
- Tests: agreement with `"normal"` on missing-node, nearest and scattered linear/cubic data; exit-flag paths.

### Phase 3: small-smoothness robustness and defaults

- Reduce the iteration growth as s → 0. Candidates, in order of expected value:
  1. A better `α`, or diagonal scaling `W^{1/2}` around FDM.
  2. Deflating the low modes.
  3. FDM as the smoother or coarse solver in multigrid.
- Decide on `solver="auto"`: `fdm` when nDimensions ≥ 3, or when predicted Cholesky fill is large. The default stays `"normal"` until the benchmarks justify a change.

### Phase 4: docs and example

- Add a "Spectral structure" section to `docs/theory_regularizer.md`, condensed from the Phase 0a walkthrough.
- Update the `solver` help in `regularizeNd.m`.
- Add `Examples/a09_example_fdm_solver.m`.

## 5. Edge cases to carry through every phase

- `smoothness(k) = 0`: then `c_k = 0`. C1 stays positive definite because `α > 0`.
- C2 with empty regions and zero smoothness is singular today as well. Keep the existing behaviour.
- 1D input goes to the existing banded path, because FDM brings no gain there.
- Very long axes: the dense `V_k` is n_k² doubles, so a 4000-point axis needs 128 MB. Above the limit measured in Phase 0b, fall back to `"normal"` with a warning. The DCT fallback is out of scope.
- Conditioning: compare against the existing solvers by backward error, never by elementwise relative difference.
- Classification must look at A's weights, not at the input coordinates.

## 6. Parked (deliberately out of scope; revisit only with a reason)

- **DCT, DST and FFT (r2r) bases.**
  - FFTW offers 8 real-to-real kinds: DCT-I–IV and DST-I–IV, i.e. even/odd reflections about a node or a midpoint at each end. Each one diagonalizes a second-difference matrix with particular boundary rows, and that matrix has at most a 1-D null space (the constants). `R_k = D_kᵀD_k` has a 2-D null space, {1, x}, so no single kind diagonalizes it exactly.
  - Checked in Round 1: `L_N² − R_k` has rank 2 (it equals `uuᵀ + vvᵀ`, the two end slopes). `D_k D_kᵀ` equals the Dirichlet Laplacian squared plus `e₁e₁ᵀ + e_m e_mᵀ`.
  - So every r2r route needs a rank-2-per-axis correction. In N-D that correction grows to rank 2N/n_k.
  - It is worth revisiting only for one long uniform axis, where the O(n_k²) memory of the dense `V_k` hurts.
- **Chebyshev and other non-uniform grids.** FDM already handles any rectilinear xGrid, so these need nothing special here. Chebyshev collocation is where FDM is used most in the literature; see `ai/learn-path.md`.
- **C3: data on a separate rectilinear grid.** Here `A = ⊗A_k`, so `AᵀA = ⊗G_k`. This is not simultaneously diagonalizable with the Kronecker sum, but it allows a cheap matrix-free apply (Eilers–Currie–Durbán array arithmetic).
- **GCV automatic smoothness for C1.** `trace(H) = Σ α/(α+Λ)` is almost free.
- **FDM as a preconditioner inside `lsqConstrained`.**
- **Python and Julia ports.**
