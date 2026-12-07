# Learning path: the Fast Diagonalization Method (FDM)

This file is the single curriculum for learning FDM. It has two parts:

- **Part A is the gate.** It *is* Phase 0a of `ai/plan.md`. Part A ends with an exam given by a separate testing agent (`ai/exam-protocol.md`). Nothing in the plan after Phase 0a starts until that exam is passed.
- **Part B comes after the gate.** It runs alongside the implementation phases. Each Part B stage is tied to the plan phase it supports.

## Roles

- **Learner:** the user.
- **Teaching agent.** Its job is to teach FDM well enough that the learner passes the exam, and to do that by building understanding, not by coaching to the test. In practice it:
  - works through Part A in order;
  - writes `ai/fdm-walkthrough.md` as it goes (see below);
  - uses the self-checks and the Stage A3 gap inventory to find weaknesses, and re-teaches them;
  - decides when to recommend the exam: when the learner meets every Part A exit criterion without notes;
  - never sees or writes exam questions;
  - updates the log at the bottom of this file at the end of each session.
- **Testing agent:** runs in a fresh session with no teaching context. It follows `ai/exam-protocol.md`. It is tough but fair, and it tests only the competencies published in that file.

## Teaching artifact: `ai/fdm-walkthrough.md`

The teaching agent writes this during Part A as the learner's reference. It has one section per Part A stage. Every identity in it has a small MATLAB check in `ai/probes/walkthrough/` that passes. This replaces the separate walkthrough that was listed in the plan before round 3.

## How a learning session runs

1. Read the log at the bottom of this file and pick the next stage.
2. The learner answers the self-check questions **before** looking anything up. The ones they can't answer are gaps; write them in the log.
3. Do the exercises in MATLAB. Scratch work goes in `ai/learn/`.
4. A stage is done when its exit criterion holds without notes. The reading list is support, not a requirement.

---

# Part A: before implementation (the gate)

## Stage A1: Math notation

**Goal:** read and write Kronecker and tensor notation fluently, and turn it into MATLAB without index mistakes.

**Topics**
- `vec(X)` and MATLAB's `X(:)`: column-major order, so the first index varies fastest. ndgrid layout and linear indexing, mapped onto `subscript2index` in `source/regularizeNdMatrices.m`.
- The Kronecker product `A ⊗ B` (`kron`):
  - the mixed-product rule `(A⊗B)(C⊗D) = AC ⊗ BD`;
  - transposes and inverses;
  - the workhorse identity `(B ⊗ A)·vec(X) = vec(A X Bᵀ)`.
- Why the axis-1 factor is the **rightmost** Kronecker factor for ndgrid arrays. For example, "R_1 along axis 1" in 2D is `kron(I_{n2}, R_1)`.
- The Kronecker sum `A ⊕ B = A ⊗ I + I ⊗ B`.
- Tensors:
  - mode-k unfolding;
  - the mode-k product `X ×_k M` (apply M along axis k);
  - chains of the form `X ×_1 M_1 ⋯ ×_d M_d`.
- Symmetric eigen-decomposition: `A = V Λ Vᵀ` with `VᵀV = I`.

**Read**
- Van Loan, *The ubiquitous Kronecker product*, J. Comput. Appl. Math. 123 (2000).
- Kolda & Bader, *Tensor decompositions and applications*, SIAM Review 51(3) (2009), §2.

**Do**
1. Verify `kron(B,A)*X(:) == reshape(A*X*B.',[],1)` for a random 3×4 `X`. Then explain why the left factor is `B`.
2. Write `modeProduct(X, M, k)` for N-D arrays using `permute` and `reshape`. Check it against `kron` for d = 3.
3. Write the full Kronecker form of "apply `M` along axis 2" for an `[n1 n2 n3]` array, and check it.

**Self-check**
- In a 3D ndgrid array, which `kron` position holds the axis-1 factor, and why?
- What does it cost to apply `kron(B,A)` to a vector directly, compared with using the identity?
- What are the eigenvalues and eigenvectors of `A ⊕ B`?

**Exit:** for any axis and any d, you can write the operator correctly the first time.

## Stage A2: The technique

**Goal:** derive FDM and implement it from memory.

**Topics**
- Separable operators: `K = Σ_k (I ⊗ ⋯ ⊗ A_k ⊗ ⋯ ⊗ I)`, with the factors in MATLAB order.
- The eigen-decomposition of a Kronecker sum: the eigenvectors are tensor products, and the eigenvalues add.
- The FDM solve `(αI + K)⁻¹ r`: transform, divide, then back-transform. Its cost is `O(N Σ n_k)`, and it is all dense matrix multiplication (BLAS-3).
- The generalized form `A_k V_k = B_k V_k Λ_k` with `V_kᵀ B_k V_k = I`. This is how mass matrices are handled. It is not needed for regularizeNd, but it belongs to the technique.
- History: Lynch, Rice & Thomas's "tensor product methods".

**Read**
- Lynch, Rice & Thomas, *Direct solution of partial difference equations by tensor product methods*, Numer. Math. 6 (1964).
- Golub & Van Loan, *Matrix Computations* (4th ed.), the sections on Kronecker products and Sylvester equations.
- Deville, Fischer & Mund, *High-Order Methods for Incompressible Fluid Flow* (2002), the FDM section.

**Do**
1. Solve 2D Poisson with Dirichlet boundaries on a 50×60 grid two ways: sparse `\` and FDM. Compare the answers and the time.
2. Repeat in 3D, and measure how the cost of each method grows with n.
3. Implement the generalized form with a diagonal (lumped) mass matrix.

**Self-check**
- Why must every term be "one axis operator ⊗ identities"? What breaks if one term is `A_1 ⊗ A_2`?
- Why is it acceptable for the 1D eigenvectors to be dense?
- Where does a non-uniform grid enter FDM?

**Exit:** you can implement FDM for any d without notes and state its cost.

## Stage A3: Knowledge-gap inventory

Do this once, after A2. The teaching agent can repeat it before recommending the exam.

Rate each item *solid*, *shaky* or *unknown*. Log every shaky or unknown item, with the stage that fixes it.

**Linear algebra**
- Symmetric eigen-decomposition, and how well-conditioned the eigenvectors are when eigenvalues cluster.
- Positive (semi)definiteness and null spaces.
- Rank-k updates and the Woodbury identity.

**Least squares**
- Normal equations versus QR; why the normal equations square the condition number.
- Tikhonov regularization; the Whittaker smoother.

**Iterative methods**
- CG and PCG; the bound on convergence in terms of the condition number κ; spectral equivalence.

**Numerics**
- Backward error versus relative difference.

**MATLAB performance**
- Why BLAS-3 matrix products are fast; what `permute` costs.

**Exit:** the log has a ranked list of gaps, and each one is assigned to a stage.

## Stage A4: FDM applied to regularizeNd

**Goal:** apply FDM by hand to regularizeNd's own operator, and connect it to the code.

**Topics**
- `D_k`, the (n_k−2)×n_k interior-only second difference, on uniform and non-uniform grids (`secondDerivativeWeights`). `R_k = D_kᵀD_k`.
- `Lreg{k} = c_k · (I ⊗ ⋯ ⊗ D_k ⊗ ⋯ ⊗ I)`, matched row for row against `regularizeNdMatrices`.
- `c_k = s_k · sqrt(m/nEq_k) · (xmax_k − xmin_k)²`, and what each of its three factors is for.
- The normal equations: `K = AᵀA + Σ_k c_k² (R_k along axis k)`.
- The null space of `R_k` is {1, x}. That makes the null space of R multilinear, which ties back to `docs/theory_regularizer.md` and the linear-extrapolation property.
- The fidelity classes:
  - **C1:** `AᵀA = αI`. FDM is exact here.
  - **C2:** `AᵀA` diagonal but not constant. Any `nearest` fit lands here.
  - **C4:** general `AᵀA`.
  - Classification is decided from A's weights, not from the input coordinates.
- Why the stride reordering in `regularizeNd.m` doesn't matter for FDM.

**Do**
1. Build `D_k` and `R_k`, and find the null space numerically.
2. Rebuild `Lreg` in Kronecker form and check that it matches exactly.
3. Work a 2D example small enough to print (4×3 nodes), showing every matrix.
4. Implement the C1 solve. Compare it with `regularizeNd(..., "\")` using backward error.

**Self-check**
- Why does `AᵀA = αI` make FDM exact when any other diagonal `AᵀA` does not?
- Why is every `nearest` fit C2?
- What would go wrong if the axis-1 factor were placed on the left?

**Exit:** your C1 prototype reproduces the C1 results in `ai/plan.md` §3, and you can derive the C1 solve on paper.

## Stage A5: Preconditioning, and what FDM can't do

**Goal:** understand the non-exact cases and FDM's limits well enough to plan Phases 1–3.

**Topics**
- **FDM as a PCG preconditioner.**
  - `M = αI + R`.
  - The eigenvalues of `M⁻¹K`, roughly bounded (spectral equivalence).
  - Why the iteration count grows as smoothness → 0, especially where data are sparse or missing.
  - How the choice of `α` affects convergence.
- **Why DCT was dropped.**
  - `L_N² − R_k` has rank 2 (the end slopes).
  - None of FFTW's 8 r2r kinds can produce the 2-D null space {1, x}.
  - In N-D the correction grows to rank 2N/n_k.
- **Where FDM pays off, and where it is limited.**
  - The payoff is large in 3D+, modest in small 2D problems, and none in 1D.
  - The dense `V_k` costs n_k² memory per axis.
  - It requires separable penalties and a rectilinear grid.
  - Conditioning gets worse at tiny smoothness.
  - Results must be compared by backward error.

**Read**
- Saad, *Iterative Methods for Sparse Linear Systems* (2nd ed.), the PCG and preconditioning chapters.
- Strang, *The discrete cosine transform*, SIAM Review 41 (1999), on the 8 boundary types.

**Do**
1. Run PCG with FDM on missing-node data. Plot the iteration count against smoothness, and against the fraction of missing nodes.
2. Compute the eigenvalues of `M⁻¹K` for a small case, and relate them to the iteration counts.
3. Numerically confirm `L_N² − R_k = uuᵀ + vvᵀ`.

**Self-check**
- Predict how the iteration count changes when smoothness falls by 100×. Then explain the prediction from the spectrum.
- Why isn't a DCT preconditioner as good, even though it is cheaper to apply?

**Exit:** you can predict PCG behaviour before running it, and explain each limit.

## Stage A6: Understanding the plan

**Goal:** be able to defend `ai/plan.md`, not just follow it.

**Topics**
- The phases and their order, and what "done" means for each one.
- The decisions log, and the reason behind each decision: linear extrapolation is a core property; DCT dropped; ports dropped; this gate.
- The edge cases (§5) and the parked items (§6), and why each one is parked.
- The acceptance metrics, especially backward error.
- The risks, and which phase deals with each.

**Exit:** you can explain, without the file open, why each phase exists and what would make you change the plan.

## The gate exam

When the teaching agent recommends it, run the exam in a **fresh session** using `ai/exam-protocol.md`.
- **Pass:** set Phase 0a to done in the plan, and move on to Phase 0b.
- **Fail:** the tester's gap report goes into the log. Teaching resumes on those gaps, and the retest uses new questions.

---

# Part B: after the gate, alongside implementation

| Stage | Supports plan phase | Do before |
|---|---|---|
| B1 Deep understanding | Phase 2 | Start of Phase 2 |
| B2 Deep application | Phase 2, and the parked items | During Phase 2 |
| B3 Limitations in depth | Phase 3 | Start of Phase 3 |
| B4 Extensions | Phase 3 (multigrid) and your larger goals | Any time |

## Stage B1: Deep understanding

- How the spectrum of `R_k` compares with that of the Neumann Laplacian squared. How the rank-2 end-slope term moves the lowest modes.
- The Whittaker / P-spline view: regularizeNd in 1D is a Whittaker smoother with a second-order penalty. In N-D the penalty is a **sum** of anisotropic tensor-product terms. smoothn uses the **squared** summed Laplacian instead, which brings in cross terms.
- Sum penalties versus product penalties, and which of them can be diagonalized.

**Read**
- Eilers, *A perfect smoother*, Anal. Chem. 75 (2003).
- Garcia, *Robust smoothing of gridded data…*, CSDA 54 (2010).

## Stage B2: Deep application

- A matrix-free `K = AᵀA + R`, using three-point stencils for `R`. This feeds Phase 2.
- C3, separable fidelity with `A = ⊗A_k`: an array-arithmetic apply, plus PCG with FDM.
  - Read Eilers, Currie & Durbán, *Fast and compact smoothing on large multidimensional grids*, CSDA 50 (2006).
- Automatic smoothness selection by GCV in the C1 case, using `trace(H) = Σ α/(α+Λ)`.
- FDM as a preconditioner inside `lsqConstrained`.
- A cost model that predicts where FDM overtakes sparse Cholesky.

## Stage B3: Limitations in depth

Back every claim in the following list with a small experiment, then turn the results into a one-page "when not to use FDM" note:
- non-separable penalties, such as mixed derivatives and rotated anisotropy;
- spatially varying smoothness;
- eigenvector accuracy on very non-uniform grids;
- memory on long axes;
- conditioning at tiny smoothness.

## Stage B4: Extensions

- **Chebyshev and Legendre spectral methods**, where FDM is used most.
  - Haidvogel & Zang, J. Comput. Phys. 30 (1979).
  - Shen, SIAM J. Sci. Comput. 15 (1994).
  - Trefethen, *Spectral Methods in MATLAB* (2000).
  - Chebyshev xGrids already work in regularizeNd. The open question is which penalty is natural on them.
- **FDM inside multigrid and Schwarz methods.**
  - Lottes & Fischer, J. Sci. Comput. 24 (2005).
  - This is the leading route to Phase 3.
- **Fast transforms with low-rank (capacitance) corrections**, for one long uniform axis.
  - Hansen, Nagy & O'Leary, *Deblurring Images* (SIAM 2006).
- **Sylvester and tensor equations** (Bartels–Stewart; low-rank Kronecker-sum solvers), and simultaneous diagonalization through generalized eigenproblems.

---

## Log

| Date | Stage | Done / gaps found | Next |
|---|---|---|---|
| 2026-12-05 | A1 (partial, voice only) | Solid: vec / column-major; linear-index strides in 2D and 3D; size of A⊗B. Built (I⊗A)vec X = vec(AX), (B⊗I)vec X = vec(XBᵀ) and so (B⊗A)vec X = vec(AXBᵀ) verbally, but not yet independently. Gaps below. | Finish A1 at the desk: re-derive the identities on paper, then mixed-product rule, Kronecker sum, mode-k products. |
| 2026-12-05 | A1 (partial, desk, notebook) | Derived on paper: (I⊗A)vec X = vec(AX); (B⊗I)vec X = vec(XBᵀ); (B⊗I)(I⊗A) = (I⊗A)(B⊗I) = B⊗A, hence (B⊗A)vec X = vec(AXBᵀ). Gaps: B vs Bᵀ index slip; explanation of why axis operators commute. | Review identities 1–2 and the "which axis" picture; then Exercise 4 (mixed-product rule + MATLAB check). |
| 2026-12-05 | A1 (review, desk, evening) | Unaided: identities 1 and 2 formulas, (B⊗A)vec X = vec(AXBᵀ), sentence for A (axis 1, columns). Using "column j of Bᵀ = row j of B" got column 2 of Bᵀ right first try. Gaps: B vs Bᵀ again (4th time); the row-wise sentence for B not yet produced. | Finish the row-1 check of X·Bᵀ and sentence 2; then Exercise 4. |

### Session notes, 2026-12-05 (A1, voice, on a walk)

**Shown understanding**
- `vec(X)` = `X(:)` = `reshape(X,[],1)`: stacks any array, first index fastest.
- Linear index: `i + (j−1)·n1` in 2D; `i + (j−1)·n1 + (k−1)·n1·n2` in 3D. Strides 1, n1, n1·n2.
- `A⊗B`: the left factor sets the block grid, each entry becomes entry × (right factor). Size (m·p)×(n·q).
- `I⊗B` is block diagonal; B hits each column of X separately, so the identity's size = number of columns of X.
- `B⊗I`: the identity's size = number of rows of X; B acts on the rows, giving `X Bᵀ` (a row r transformed by B is `r Bᵀ`).
- `vec` applies to the whole product: `vec(X Bᵀ)`, not `vec(X)·Bᵀ`.

**Gaps and slips, ranked**
1. (A1) `(B⊗A)vec(X) = vec(A X Bᵀ)`: followed it step by step but could not yet state it or derive it unaided. Which factor acts on columns vs rows is not yet automatic (right factor → columns/axis 1, left factor → rows/axis 2).
2. (A1) Swapped matrix sizes mid-derivation (thought B was 3×2 and X 3×3); led to guessing `Bᵀ X` and `X B`. Check sizes first.
3. (A1) First instinct for `X(:)` was row order (a b c d); first stride guess used n2 instead of n1. Both self-corrected.
4. (A1) Thought `I⊗B` was the identity; said "Kronecker delta" for Kronecker product. Corrected.
5. (A1) Not yet covered: mixed-product rule, transposes/inverses, Kronecker sum and its eigenstructure, mode-k products, why axis 1 is the rightmost factor in N-D.

**Do at the desk**
- On paper: write out `I₂⊗A` (A 3×3) and `B⊗I₃` (B 2×2) as 6×6 block matrices, and check each against `vec(AX)` / `vec(XBᵀ)` for a 3×2 X.
- Combine them: `(B⊗I)(I⊗A) = B⊗A` gives `vec(A X Bᵀ)`.
- A1 Do item 1 in MATLAB: `kron(B,A)*X(:) == reshape(A*X*B.',[],1)` for a random 3×4 X.
- Start a "rule + picture" sheet: for each identity, the formula and the picture behind it (learner's own idea).

**Teaching notes for voice sessions**
- Very small steps: at most about three pieces per turn; say one formula part at a time.
- Use distinct, non-matching sizes in examples (e.g. A 3×3, B 2×2, X 3×2); keep letters consistent and state sizes often.
- Kronecker identities are hard by ear; derive them on paper first, use voice for review and recall.

**Next time:** at the desk, finish the identity above on paper, then mixed-product rule → Kronecker sum and its eigenstructure → why axis 1 is the rightmost factor → mode-k products.

### Session notes, 2026-12-05 (A1, at the desk with a notebook)

Fixed sizes all session: A 3×3, B 2×2, X 3×2 (columns x₁, x₂).

**Shown understanding (derived on paper, unaided except for prompts)**
- Identity 1: `(I ⊗ A)·vec(X) = vec(A·X)`. Wrote `I₂⊗A` as block-diagonal, got `[A x₁; A x₂] = vec([A x₁, A x₂]) = vec(AX)` (needed a nudge for the last step).
- The identity's size = the number of columns of X (3×5 X → I₅, five copies of A).
- Identity 2: `(B ⊗ I)·vec(X) = vec(X·Bᵀ)`. Block form and block product correct; named `XBᵀ` correctly.
- Column 1 of B is `[b₁₁; b₂₁]`, column 1 of Bᵀ is `[b₁₁; b₁₂]`; `X·(col 1 of Bᵀ)` matches, `X·(col 1 of B)` does not.
- Combined: `(B⊗I)(I⊗A)vec(X) = vec(A X Bᵀ)`.
- Multiplied the block matrices both ways and found `(B⊗I)(I⊗A) = (I⊗A)(B⊗I) = B⊗A` (learner's "identity 3"; not anticipated).

**Gaps and slips, ranked**
1. (A1) B vs Bᵀ still blurs. Named `XBᵀ` correctly but "checked" it with `b₁₁x₁ + b₂₁x₂`, which is the X·B column and contradicts their own correct Step 2. Fixed by computing column 1 of B and of Bᵀ explicitly. Recurring slip from the walk.
2. (A1) Why the two orders commute: said one "operates down the columns" and the other "across the rows". Wrong: both products are the same matrix. Correct reason: `I⊗A` mixes only over i (axis 1), `B⊗I` only over j (axis 2); different axes, so they commute (associativity: (AX)Bᵀ = A(XBᵀ)).
3. (A1) Pushed back on the phrase "works down the columns" as vague. Restated precisely: `I⊗A` replaces each column x_j by A x_j; entries within a column mix, columns never mix; A acts along axis 1. Learner has not yet confirmed this version holds up for them.
4. (A1) Tends to stop one step short of the closed form (left `vec([A x₁, A x₂])` unsimplified).

**The picture being built (for the rule + picture sheet)**
- Right `kron` factor → acts along axis 1 (mixes the row index i, each column separately).
- Left `kron` factor → acts along axis 2 (mixes whole columns, row index untouched), and appears transposed: `X·Bᵀ`.
- Operators on different axes commute.

**Not done (Exercise 4, as set)**
- Step 1: derive identity 3 in one line each way from the mixed-product rule `(P⊗Q)(R⊗S) = PR ⊗ QS`.
- Step 2 (MATLAB, A1 Do-item 1): X 3×4. (a) predict sizes of A, B, `kron(B,A)`; (b) check `kron(B,A)*X(:)` vs `reshape(A*X*B.',[],1)`; (c) try `kron(A,B)` and explain.

**Teaching notes**
- Desk format works well: one small exercise per turn, fixed sizes, learner writes answers in markdown.
- Ask for the closed form explicitly; ask the learner to restate the "why" in their own words, since that's where errors show.

**Next time (learner's request):** start with a review of identities 1 and 2 and the "which factor acts on which axis" picture, learner reproducing them unaided. Then Exercise 4, then Kronecker sum and its eigenstructure → why axis 1 is the rightmost factor in N-D → mode-k products. `ai/fdm-walkthrough.md` not started yet; begin it once A1 is closed.

### Session notes, 2026-12-05 evening (A1 review, at the desk)

**Unaided (no notes)**
- Identity 1 `(I⊗A)vec X = vec(AX)`, identity 2 `(B⊗I)vec X = vec(XBᵀ)`, and `(B⊗A)vec X = vec(AXBᵀ)`: all three formulas correct.
- Sentence 1, in own words: "A replaces each column of X with A times that column. Different columns never mix. So A acts along axis 1." Correct; keep it.
- Commute reason, non-circular: "kron products that operate on different axes commute." Acceptable; the full version adds that A mixes only over i and B only over j.
- After being given the rule **column j of Bᵀ = row j of B, stood upright**, got column 2 of Bᵀ = `[b₂₁; b₂₂]` and column 2 of XBᵀ = `b₂₁x₁ + b₂₂x₂` right first try, and checked it against the bottom block row of B⊗I.

**Gaps and slips, ranked**
1. (A1) B vs Bᵀ: in the review, wrote column 1 of Bᵀ as `[b₁₁; b₂₁]` (B's column) while writing the correct product column `b₁₁x₁ + b₁₂x₂`. Fourth time today. The "column j of Bᵀ = row j of B" rule fixed it when used; it needs to become a habit.
2. (A1) Sentence for B not yet in own words. Wrote "B replaces each column of X ... with columns of B. Different rows never mix." Wrong object (column vs row) and wrong action. Target: *B replaces each row r of X with r·Bᵀ. Different rows never mix. So B acts along axis 2.* The tool: row i of X·M = (row i of X)·M.
3. (A1) First answers to "what does A/B do" were bare labels ("operates along axis 1"). Prompt for what physically happens to X.

**Left open, mid-exercise:** with `X = [x₁₁ x₁₂; x₂₁ x₂₂; x₃₁ x₃₂]`:
1. compute row 1 of X times Bᵀ (two entries);
2. check its first entry against the top entry of column 1 of XBᵀ, `b₁₁x₁₁ + b₁₂x₁₂`;
3. write sentence 2 in own words (fill-in-the-blank form).

**Next time:** finish the three steps above, then Exercise 4 (mixed-product rule in one line each way; MATLAB check with X 3×4, predicting sizes first; then `kron(A,B)` and why it fails). Then Kronecker sum and its eigenstructure → why axis 1 is the rightmost factor in N-D → mode-k products.

Citations are given from memory. Check volume and page details before quoting them anywhere public.
