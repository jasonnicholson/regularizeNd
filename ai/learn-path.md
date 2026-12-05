# Learning path: the Fast Diagonalization Method (FDM)

This is a starting brief for separate learning sessions. It is not part of `ai/plan.md`, though Phase 0a of the plan (`ai/fdm-walkthrough.md`) covers the regularizeNd-specific slice and can be done at the same time as Stages 1–3.

**How to use this file in a session:**
- Pick the next stage that isn't done.
- Do the exercises in MATLAB. Keep scratch work in `ai/learn/` if it's worth keeping.
- Answer the self-check questions out loud, or in writing, *before* looking anything up. The questions you can't answer are the knowledge gaps; note them in the log at the bottom.
- A stage is done when its exit criterion holds. You don't need to finish the reading.

The stages follow your list:
1. Math notation
2. The technique
3. Finding knowledge gaps (a diagnostic stage; every stage also has self-checks)
4. Apply the technique
5. Deep understanding
6. Deep application
7. Limitations
8. Extensions

---

## Stage 1: Math notation

**Goal:** read and write Kronecker and tensor notation fluently, and turn it into MATLAB without index mistakes.

**Topics**
- `vec(X)` and MATLAB's `X(:)`: column-major order, so the first index varies fastest.
- The Kronecker product `A ⊗ B` (`kron(A,B)`).
  - The mixed-product rule: `(A⊗B)(C⊗D) = AC ⊗ BD`.
  - Transposes and inverses: `(A⊗B)ᵀ = Aᵀ⊗Bᵀ`, `(A⊗B)⁻¹ = A⁻¹⊗B⁻¹`.
  - The workhorse identity: `(B ⊗ A)·vec(X) = vec(A X Bᵀ)`.
- The Kronecker sum `A ⊕ B = A ⊗ I + I ⊗ B`.
- Tensors (N-D arrays):
  - mode-k unfolding;
  - the mode-k product `X ×_k M`, i.e. apply M along axis k;
  - the notation `X ×_1 M_1 ×_2 M_2 ⋯ ×_d M_d`.
- Eigen-decompositions of symmetric matrices: `A = V Λ Vᵀ` with `VᵀV = I`.

**Read**
- Van Loan, *The ubiquitous Kronecker product*, J. Comput. Appl. Math. 123 (2000). Short, and exactly this material.
- Kolda & Bader, *Tensor decompositions and applications*, SIAM Review 51(3) (2009), §2 only. It covers notation, unfolding and mode-k products.

**Do**
1. For a random 3×4 `X`, `A` (3×3) and `B` (4×4), verify `kron(B,A)*X(:) == reshape(A*X*B.',[],1)`. Then write down why the left factor is `B`.
2. Write `modeProduct(X, M, k)` for an N-D array, using `permute`/`reshape`. Check it against `kron` for d = 3.
3. For an ndgrid array of size `[n1 n2 n3]`, write the full Kronecker form of "apply `M` along axis 2". Check it numerically.

**Self-check**
- In a 3D ndgrid array, which `kron` position holds the axis-1 factor, and why?
- What is the cost of applying `kron(B,A)` to a vector directly, versus by the identity?
- What are the eigenvalues of `A ⊕ B`, in terms of those of `A` and `B`?

**Exit:** you can write the operator for any axis in any d without testing, and get it right.

---

## Stage 2: The technique

**Goal:** derive FDM and implement it from memory.

**Topics**
- Separable operators: `K = Σ_k (I ⊗ ⋯ ⊗ A_k ⊗ ⋯ ⊗ I)`.
- The eigen-decomposition of a Kronecker sum: tensor-product eigenvectors and summed eigenvalues.
- The FDM solve `(αI + K)⁻¹ r`: transform, divide, back-transform. Its cost, `O(N Σ n_k)`.
- The generalized form `B_k⁻¹A_k`, i.e. `A_k V_k = B_k V_k Λ_k` with `V_kᵀ B_k V_k = I`. This is how FDM handles mass matrices in finite and spectral elements. It isn't needed for regularizeNd, but it is the general technique.
- The historical framing: Lynch, Rice & Thomas called it "tensor product methods" for separable partial difference equations.

**Read**
- Lynch, Rice & Thomas, *Direct solution of partial difference equations by tensor product methods*, Numer. Math. 6 (1964). The original paper.
- Golub & Van Loan, *Matrix Computations* (4th ed.), the sections on Kronecker products and Sylvester equations.
- Deville, Fischer & Mund, *High-Order Methods for Incompressible Fluid Flow* (2002), the FDM section. This is the modern presentation, including the generalized form.

**Do**
1. 2D Poisson with Dirichlet boundaries on a 50×60 grid: solve with sparse `\` and with FDM, using `eig` of each 1D matrix. Compare the answers and timings.
2. Do the same in 3D. Measure how the timings of the two methods scale as n grows.
3. Write the generalized version with a diagonal (lumped) mass matrix `B_k`.

**Self-check**
- Why does FDM need every term to be "one axis operator ⊗ identities"? What breaks if one term is `A_1 ⊗ A_2`?
- Why is it fine for the 1D eigenvectors to be dense?
- Where does a non-uniform grid show up in FDM? (It only changes the 1D matrices.)

**Exit:** you can implement FDM for any d without notes and state its cost.

---

## Stage 3: Finding knowledge gaps

**Goal:** a short, honest inventory of what's missing before going deeper. Do this once, after Stage 2.

Rate each item *solid / shaky / unknown*. Each shaky or unknown item goes in the log, together with the stage that fixes it.

**Linear algebra**
- Symmetric eigen-decomposition: orthogonality, and conditioning of eigenvectors when eigenvalues cluster.
- Positive (semi)definiteness and null spaces. Why `D_kᵀD_k` is singular, and what fixes that.
- Rank-one and rank-k updates; the Woodbury identity.

**Least squares and regularization**
- Normal equations versus QR. Condition number squaring.
- Tikhonov regularization and the GSVD. The Whittaker smoother and P-splines.

**Iterative methods**
- CG and PCG. The convergence bound in terms of the condition number κ. What "spectral equivalence" means.

**Numerics**
- Floating-point backward error, and why it, not relative difference, is the right comparison metric.

**Transforms**
- Why the DCT/DST kinds diagonalize particular boundary conditions (Strang 1999).

**MATLAB performance**
- BLAS-3 versus memory-bound code; the cost of `permute`.

**Exit:** the log has a ranked gap list.

---

## Stage 4: Apply the technique (regularizeNd)

**Goal:** apply FDM to regularizeNd's own operator by hand. This overlaps with plan Phase 0a; do whichever comes first and link the two.

**Do**
1. Build `D_k` and `R_k = D_kᵀD_k` for uniform and non-uniform grids. Find the null space of `R_k` numerically and identify it as {1, x}.
2. Rebuild `Lreg` from `regularizeNdMatrices` in Kronecker form and check it matches exactly.
3. Implement the C1 solve (every node observed once) and compare it with `regularizeNd(..., "\")` by backward error.
4. Use FDM as the preconditioner in `pcg` for missing-node data. Plot the iteration count against smoothness.

**Self-check**
- Why does `AᵀA = αI` make FDM exact, while any other diagonal `AᵀA` does not?
- What does `c_k` scale, and why does `sqrt(m/nEq_k)` appear in it?

**Exit:** your C1 and PCG prototypes reproduce the numbers in `ai/plan.md` §3.

---

## Stage 5: Deep understanding

**Goal:** know *why* it works, and when it is the right tool.

**Topics**
- **Spectral analysis of `R_k`.** Compare its eigenvalues and eigenvectors with those of the Neumann Laplacian squared. Watch how the rank-2 end-slope difference moves the lowest modes; that difference is the linear-extrapolation property.
- **Spectral equivalence as a preconditioner.** Bound the eigenvalues of `(αI + R)⁻¹(AᵀA + R)`. Explain why iterations grow as smoothness → 0: low-frequency modes in data-free regions.
- **The Whittaker / P-spline view.**
  - regularizeNd in 1D is a Whittaker smoother with a second-order difference penalty.
  - In N-D it is an anisotropic tensor-product penalty: a *sum* of single-axis penalties.
  - smoothn penalizes the *square of the summed* Laplacian, which has cross terms.
- **Sum versus product penalties.** Sum penalties (a Kronecker sum) can be diagonalized; product penalties generally cannot.

**Read**
- Strang, *The discrete cosine transform*, SIAM Review 41 (1999). It covers the eight DCT boundary types and why each diagonalizes its own operator; this answers the FFTW r2r question directly.
- Eilers, *A perfect smoother*, Anal. Chem. 75 (2003). This is the Whittaker smoother, i.e. regularizeNd in 1D.
- Garcia, *Robust smoothing of gridded data in one and higher dimensions with missing values*, CSDA 54 (2010). This is smoothn; compare its operator with regularizeNd's.
- Saad, *Iterative Methods for Sparse Linear Systems* (2nd ed.), the PCG and preconditioning chapters.

**Exit:** you can predict, before running, roughly how the PCG iteration count changes with smoothness and data coverage, and explain why.

---

## Stage 6: Deep application

**Goal:** use FDM as a building block beyond the C1 case.

**Topics and exercises**
- **Matrix-free operators.**
  - Apply `K = AᵀA + R` without assembling it.
  - Apply `R` with three-point stencils along each axis.
- **Separable fidelity (C3).**
  - When the data sit on their own rectilinear grid, `A = ⊗A_k`.
  - Implement the matrix-free apply ("array arithmetic") and test PCG with FDM on it.
  - Read Eilers, Currie & Durbán, *Fast and compact smoothing on large multidimensional grids*, CSDA 50 (2006).
- **Automatic smoothness by GCV.**
  - In the C1 case, `trace(H) = Σ α/(α+Λ)`.
  - Implement GCV-chosen smoothness and compare it with smoothn's.
- **Constrained fits.** Try FDM as the preconditioner for the constrained least-squares problem in `lsqConstrained`.
- **Cost model.** For given grid sizes, predict when FDM beats sparse Cholesky (whose fill grows like N^1.5 in 2D and N^2 in 3D with nested dissection). Confirm it with benchmarks.

**Exit:** a working C3 or GCV prototype, and a cost model that predicts the crossover point.

---

## Stage 7: Limitations

Work out each of these and confirm it with a small experiment.

- **Needs a rectilinear tensor grid and a separable operator.** Mixed-derivative penalties (`∂²/∂x∂y`), rotated anisotropy and non-tensor domains break it.
- **Variable coefficients.** A spatially varying smoothness `s(x)` makes the operator non-separable. FDM then becomes only a preconditioner.
- **Memory.** The dense `V_k` takes n_k² doubles per axis.
- **Accuracy.** Eigenvectors are ill-conditioned when eigenvalues cluster. Check the backward error for very non-uniform grids.
- **Non-identity fidelity.** Exactness is lost; convergence depends on data coverage and smoothness.
- **Conditioning at tiny smoothness.** The spread of `c_k² μ_k` controls both accuracy and iteration counts.

**Exit:** a one-page "when not to use FDM" note, with an experiment behind each claim.

---

## Stage 8: Extensions

These are open-ended. Pick the ones that serve your larger goals.

- **Spectral and spectral-element methods.** Chebyshev and Legendre collocation and Galerkin methods are where FDM is used most.
  - Haidvogel & Zang, J. Comput. Phys. 30 (1979): Chebyshev matrix diagonalization.
  - Shen, SIAM J. Sci. Comput. 15 (1994): Legendre–Galerkin.
  - Trefethen, *Spectral Methods in MATLAB* (2000): Chebyshev grids and differentiation matrices.
  - Chebyshev xGrids in regularizeNd need nothing new, since FDM handles any spacing. The interesting question is whether a different penalty becomes natural on them.
- **FDM inside multigrid and Schwarz methods.** Local FDM solves as smoothers or subdomain solvers.
  - Lottes & Fischer, *Hybrid multigrid/Schwarz algorithms for the spectral element method*, J. Sci. Comput. 24 (2005).
  - This is the most promising route to fixing the small-smoothness iteration growth.
- **Fast transforms with low-rank corrections.**
  - The FFTW r2r kinds (DCT/DST I–IV) plus a capacitance-matrix (Woodbury) correction for boundary rows that don't match.
  - Worth knowing for one long uniform axis.
  - Hansen, Nagy & O'Leary, *Deblurring Images* (SIAM 2006), covers boundary conditions, Kronecker-separable operators and spectral filtering in one place.
- **Sylvester and tensor equations.**
  - In 2D the C3 system is a generalized Sylvester equation.
  - Look at Bartels–Stewart, and at low-rank tensor solvers for Kronecker-sum systems (exponential-sum approximations of the inverse).
- **Kronecker-structured fidelity plus a sum penalty.** Simultaneous diagonalization, when it exists, through generalized eigenproblems.

---

## Log

| Date | Stage | Done / gaps found | Next |
|---|---|---|---|
| | | | |

Citations are given from memory. Verify volume and page details before quoting them anywhere public.
