# Plan: Spectral (DCT / fast-diagonalization) solvers for regularizeNd

Status: plan only. Nothing here is implemented in `source/`.

## 1. Short answer

- **FFT is the wrong transform.** It assumes periodic boundaries.
- **DCT-II is close, but it does not solve regularizeNd's problem exactly.** It diagonalizes the operator smoothn uses (squared Neumann Laplacian), and that operator differs from regularizeNd's.
  - In 1D the difference is exactly rank 2. smoothn also penalizes the slope at each end of every grid line.
  - That extra penalty removes the affine/multilinear null space described in `docs/theory_regularizer.md`. As a result, a smoothn-style solve flattens toward the edges instead of extrapolating linearly.
- **The exact tool is the Fast Diagonalization Method (FDM)** (Lynch, Rice & Thomas, 1964).
  - regularizeNd's regularizer is a *Kronecker sum* of 1D operators, `Σ_k c_k² (I ⊗ … ⊗ R_k ⊗ … ⊗ I)` with `R_k = D_kᵀD_k`.
  - So it is diagonalized exactly by the tensor product of the small dense 1D eigenbases `R_k = V_k M_k V_kᵀ`.
  - This works on **non-uniform grids too**. Equal spacing is needed only if you want to swap the dense 1D eigenbasis for a DCT.
- **The fidelity term `AᵀA` decides how fast the method can be:**
  - **`AᵀA = αI`** (every grid node observed equally): one FDM application solves the system exactly and directly.
  - **Anything else** (missing nodes, scattered data, linear/cubic interpolation): FDM is an excellent PCG preconditioner. In the probes below, 12–60 iterations were typical.

## 2. Evidence (MATLAB R2026a probes, run 2026-12-03)

The throwaway scripts are in the session scratchpad. Phase 0 turns them into a benchmark in the repo.

**Algebra checks (n = 9):**

| Check | Result |
|---|---|
| `‖L_N² − uuᵀ − vvᵀ − R‖` with `u = e1−e2`, `v = e(n−1)−e(n)` | `0` (exact). smoothn penalty = regularizeNd penalty + both end slopes² |
| Off-diagonal mass of `C·L_N·Cᵀ` (C = orthonormal DCT-II) | `1e-15` (diagonal) |
| Off-diagonal mass of `C·R·Cᵀ` | `2.2` (not diagonal) |

**Class 1: every node observed once, 3D 30×40×50, one non-uniform axis, s = [0.01 0.05 0.002]**

| | Time | Notes |
|---|---|---|
| `regularizeNd` (`normal`) | 4–6 s | |
| FDM direct | 0.013 s | Agrees to 1.8e-5. Both normal-equation residuals are of the order the conditioning allows (5e-5 vs 2e-4) |
| 3D 60×70×80: `regularizeNd` vs FDM | **195 s vs 0.014 s** | Agrees to 3e-8 |

**PCG with an FDM preconditioner `M = αI + Σ c_k² R_k`**

`α` is the mean row-sum of `AᵀA`. The grid is 3D 40×50×60 (120k nodes), linear interpolation unless stated otherwise.

| Case | s | `regularizeNd` | PCG+FDM iterations / time | Rel. diff |
|---|---|---|---|---|
| 50 % of nodes missing + large hole | 1e-2 | 14.6 s | 13 / 0.23 s | 9e-12 |
| 60k scattered | 1e-2 | 10.9 s | 12 / 0.26 s | 2e-12 |
| 60k scattered, **cubic** | 1e-2 | 64.6 s | 12 / 2.9 s | 2e-12 |
| 6k scattered (sparse data) | 1e-2 | 10.2 s | 16 / 0.18 s | 8e-12 |
| missing + hole / 60k / 6k | 1e-3 | ~11–15 s | 52 / 23 / 57 (≤0.34 s) | ≤1e-10 |
| missing + hole / 60k / 6k | 1e-4 | ~11–14 s | 394 / 117 / 806 (0.8–3.2 s) | ≤1e-8 |
| all three | 1 | ~11–14 s | 6–8, flag 3 (stagnated at tol 1e-10) | 1e-9 |
| 2D 200×300, 40 % missing + hole | 1e-2 | 0.21 s | 12 / 0.09 s (Jacobi-PCG: no progress) | 2e-10 |

**Same PCG with a DCT-II (smoothn operator) preconditioner on uniform axes**

| Case | s = 1e-2 | s = 1e-4 |
|---|---|---|
| missing + hole | 38 iterations (FDM: 13) | 388 |
| 6k scattered | 44 (FDM: 16) | 763 |
| full grid | 32 (FDM: direct, 0) | 7 |

The DCT preconditioner is usable, but it costs about 3× more iterations at moderate smoothness because of the end-slope mismatch.

**Takeaways**

1. The payoff is large in 3D and above, where sparse Cholesky fill dominates. It is modest in small 2D problems and none in 1D, where the system is already banded and O(n).
2. The iteration count grows as smoothness decreases (about 10× from s = 1e-2 to 1e-4). This is the main risk; see §7.
3. The answers match the current solvers to within the problem's conditioning.

## 3. The mathematics to implement

regularizeNd solves `min ‖Az − y‖² + Σ_k ‖L_k z‖²` with `L_k = c_k · (I ⊗ … ⊗ D_k ⊗ … ⊗ I)`, where:
- `D_k` is the (n_k−2)×n_k interior-only second-difference matrix built in `secondDerivativeWeights` (`source/regularizeNdMatrices.m:499`);
- `c_k = s_k · sqrt(m / nEq_k) · (xmax_k − xmin_k)²`, as in `regularizeNdMatrices.m:435-445`;
- `m` is the number of scattered points.

The normal equations are:

```
K z = Aᵀy,   K = AᵀA + R,   R = Σ_k c_k² (I ⊗ … ⊗ R_k ⊗ … ⊗ I),   R_k = D_kᵀ D_k   (n_k × n_k, pentadiagonal)
```

**FDM factors**, computed once per axis at O(n_k³), which is trivial for n_k ≤ a few thousand:
`eig(full(R_k)) → V_k, μ_k`.
Eigenvalue tensor: `Λ = Σ_k c_k² μ_k` (broadcast along axis k).

**Applying `(αI + R)⁻¹ r`:**
1. Apply `V_kᵀ` along each axis.
2. Divide by `α + Λ`.
3. Apply `V_k` along each axis.

The cost is `2·N·Σ n_k` flops, all BLAS-3 GEMM, with no fill and O(N + Σ n_k²) memory.

**DCT variant (uniform axis only):** replace `V_k, μ_k` with DCT-II and `(2 − 2cos(πj/n_k))² / h_k⁴`. The apply cost is O(N log n_k), but it is exact only for smoothn's operator, so it is a preconditioner, never the exact solver. This is chosen per axis, because the Kronecker sum lets each axis pick its own basis independently.

**Problem classes (detected from `A`):**

| Class | Condition | Solve | Exactness |
|---|---|---|---|
| C1 | `AᵀA = αI`: every node observed with the same total weight. Arises from data on all nodes with any interpMethod, since Lagrange weights at nodes are δ. | One FDM apply | Direct, exact |
| C2 | `AᵀA` diagonal, non-constant: data on a subset of nodes, duplicates, or **any `nearest` fit**, because each row of A has a single 1 | PCG + FDM preconditioner, with `α` = mean of diag | Iterative, to tol |
| C3 | Data on its own rectilinear grid that differs from xGrid: `A = A_d ⊗ … ⊗ A_1`, so `AᵀA = ⊗ G_k` | Matrix-free Kronecker `AᵀA` apply + PCG + FDM | Iterative |
| C4 | General scattered linear/cubic data | PCG + FDM, sparse `AᵀA` or matrix-free `Aᵀ(A·)` | Iterative |

C3 has no closed form: `⊗G_k + ⊕R_k` is not simultaneously diagonalizable unless `G_k ∝ I`. Its benefit is the cheap matrix-free apply.

**Bonus available in C1:** the trace of the hat matrix is `Σ α/(α+Λ)`. That gives smoothn-style GCV automatic smoothness selection almost for free.

## 4. Proposed design

- New internal package functions in `source/+internal/`:
  - `fdmFactors(xGrid, smoothness, nScattered)` → `struct(V, mu, c, basis)`. `basis` is `"eig"` or `"dct"` per axis. Reuse the `c_k` and `D_k` formulas from `regularizeNdMatrices` (factor `secondDerivativeWeights` into a shared helper so there is one source of truth).
  - `fdmApply(F, alpha, r)` applies `(αI + R)⁻¹` to an N-D array.
  - `classifyFidelity(A, nGrid, tol)` returns `"C1" | "C2" | "C4"` and `alpha`. It is tolerant of round-off: weights within ~1e3·eps of 0/1 count as node-coincident, because `histcounts` + `cellFraction` gives ~1e-16 off-node weights.
  - `regularizerApply(F, z)` gives a matrix-free `R·z` (three-point stencils along each axis), so `LᵀL` never has to be formed.
- `regularizeNd.m`:
  - Add the solver option `"fdm"`: C1 → direct, otherwise PCG with the FDM preconditioner.
  - Reuse `maxIterations`, `solverTolerance` and `internal.handleIterativeSolverExitFlag`.
  - Leave the default as `"normal"` until Phase 4 decides on `"auto"`.
  - Keep the stride reordering harmless; FDM does not need it.
- Axis basis policy: `"eig"` when `n_k ≤ nEigMax`, otherwise `"dct"` when the axis is uniform to a relative tolerance, otherwise `"eig"` with a memory warning. Start with `nEigMax` ≈ 4000, which is 128 MB per axis; tune it in Phase 0.
- Edge cases to handle explicitly:
  - `smoothness(k) = 0`: `c_k = 0` and that axis contributes nothing. C1 stays PD because `α > 0`.
  - C2 with empty regions and `smoothness = 0` is singular today too; keep the existing behaviour and warning.
  - 1D input: route to the existing banded path, because there is no gain.
  - Hooks: keep `internal.getRegularizeNdHooks` able to inject the solver for tests.

## 5. Phases

**Phase 0: benchmark harness (no API change)**
- Add `test/benchmarks/benchmarkSpectral.m`, covering C1/C2/C4 × 2D/3D/4D × linear/cubic/nearest × s ∈ {1, 1e-2, 1e-3, 1e-4} × uniform/non-uniform. Record time, iterations and backward error `‖Kz − b‖ / (‖K‖‖z‖ + ‖b‖)`.
- Done when there is a table matching §2 checked in under `docs/`, plus a chosen `nEigMax` and default PCG tolerance. The PCG tolerance must avoid the flag-3 stagnation seen at s = 1 with tol 1e-10.

**Phase 1: C1 exact direct solver**
- Implement `fdmFactors`, `fdmApply`, `classifyFidelity`, the shared `D_k` helper and `solver="fdm"` for C1.
- Tests in a new `test/TestRegularizeNdFdm.m`:
  - Equality with `"\"` within a backward-error bound on 2D, 3D and 4D, with uniform and non-uniform grids, all interpMethods, vector smoothness and a zero-smoothness axis.
  - The multilinear null space is preserved, so a trilinear input is reproduced to round-off.
  - Classification is robust to near-node round-off.

**Phase 2: PCG + FDM for C2/C4**
- Matrix-free `K` apply: `Aᵀ(A z) + regularizerApply`, with sparse `AᵀA` kept as an option, whichever wins in Phase 0.
- Choose `α`: mean diag vs mean row-sum vs median. Benchmark this, since iteration counts are sensitive to it.
- Tests: agreement with `"normal"` on missing-node, nearest and scattered linear/cubic cases; exit-flag handling; and the `maxIterations`/`solverTolerance` semantics already documented in `regularizeNd.m`.

**Phase 3: DCT axes and scaling**
- Per-axis DCT basis for large uniform axes, using `dct`/`idct` along dimensions, or the bundled-style `dctn` approach from smoothn if the Signal Processing Toolbox dependency is a concern. Check the toolbox dependency: `dct` comes from the Signal Processing Toolbox, but MATLAB's core `fft` can implement DCT-II directly.
- Large-N tests: 3D at ~10⁷ nodes, and 4D.

**Phase 4: small-smoothness robustness and defaults**
- Attack the growth in iteration count as s → 0, in order of expected value:
  1. A better scalar `α`, or a two-level preconditioner with spatially varying `α`: diagonal scaling `W^{1/2}` around FDM.
  2. Deflation of low modes.
  3. Using FDM as the smoother/coarse solver in multigrid.
- Decide whether to add `solver="auto"`: pick `fdm` for nDimensions ≥ 3, or when the predicted Cholesky fill exceeds a threshold.
- Optional: GCV auto-smoothness for C1 (a new name-value option; it must not change existing signatures).

**Phase 5: docs and ports**
- Add a "Spectral structure" section to `docs/theory_regularizer.md`: the Kronecker sum, the rank-2 relation to smoothn's DCT operator, and why FFT/DST are not exact.
- Update the `solver` help text in `regularizeNd.m`.
- Add an example `Examples/a09_example_fdm_solver.m`.
- Port to `ports/python` (`numpy.linalg.eigh`, `scipy.fft.dctn`, `scipy.sparse.linalg.cg`) and `ports/julia`. The VBA port is out of scope.

**Later:** use FDM as a preconditioner inside `lsqConstrained` for constrained fits, which have the same `K` plus constraints.

## 6. Files touched (expected)

- New: `source/+internal/fdmFactors.m`, `fdmApply.m`, `classifyFidelity.m`, `regularizerApply.m`, a shared second-difference helper, `test/TestRegularizeNdFdm.m`, `test/benchmarks/benchmarkSpectral.m`, the example and the docs page.
- Modified: `source/regularizeNd.m` (solver option and dispatch), `source/regularizeNdMatrices.m` (use the shared helper only; outputs unchanged), `docs/theory_regularizer.md`, `CHANGELOG.md` via the release flow.

## 7. Risks and open questions

1. **Small smoothness (≤1e-4):** PCG iterations reach the hundreds. It was still faster than `normal` in 3D, but not guaranteed to be in 2D. Phase 4 addresses this. Until then, `"fdm"` stays opt-in.
2. **Conditioning:** with tiny `s`, or very uneven non-uniform spacing, `c_k² μ_k` spans many decades. Agreement with existing solvers is only meaningful as backward error, not as elementwise relative difference; see the 1.8e-5 C1 case.
3. **Memory of dense `V_k`** for very long axes: covered by the DCT fallback, but only on uniform axes.
4. **Classification tolerance:** a scattered set that happens to land within round-off of nodes should take C1/C2. A set slightly off-node must not, or the fidelity is silently wrong. Classification must examine A's actual weights, not the input coordinates.
5. **Should regularizeNd offer a smoothn-compatible "Neumann" regularizer mode** (exact DCT solve, O(N log N))? It changes results at boundaries, so it would be a separate, clearly named option, not a solver. Recommendation: not now.
