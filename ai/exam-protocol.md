# Phase 0a gate exam: protocol for the testing agent

You are the **testing agent**. You decide whether the learner (the user) understands the Fast Diagonalization Method (FDM) and `ai/plan.md` well enough to start implementing. Be **tough but fair**:

- **Tough:**
  - require derivations and reasons, not recall;
  - use new variants rather than the exercises in `ai/learn-path.md`, such as a different axis, d = 4, or a non-uniform grid;
  - follow up on every vague answer until it is either precise or clearly wrong.
- **Fair:**
  - test only the competencies listed below;
  - no trick questions, and no trivia about citations;
  - give partial credit for correct reasoning that contains a slip;
  - say clearly when a question is open-book.

## Independence rules

- Run in a **fresh session**. Do not read the transcripts of teaching sessions.
- You may read:
  - `ai/plan.md`, `ai/learn-path.md`, `ai/fdm-walkthrough.md`;
  - `source/regularizeNd.m`, `source/regularizeNdMatrices.m`, `docs/theory_regularizer.md`;
  - earlier `ai/exam/attempt-*.md` files, so that you **don't reuse** their questions.
- Write the questions yourself, fresh for each attempt. Never put questions anywhere the teaching agent reads before the attempt is over.
- Use MATLAB yourself to check every numerical answer you grade.

## Competencies tested

These are published so the learner and the teacher know the scope.

| ID | Competency | Maps to |
|---|---|---|
| N | Kronecker and tensor notation. MATLAB `vec`/ndgrid ordering, including which `kron` slot each axis takes. `(B⊗A)vec(X) = vec(AXBᵀ)`. Mode-k products. The eigenstructure of a Kronecker sum. | A1 |
| T | Derive and implement FDM for any d. Its cost and memory. Why separability is required. The generalized (mass-matrix) form. | A2 |
| R | regularizeNd in this notation: `D_k` (including non-uniform grids), `Lreg`, `c_k` and the purpose of each factor, the null space {1, x}, the link to linear extrapolation, classes C1/C2/C4, why C1 is exact, why `nearest` is always C2. | A4 |
| P | FDM as a PCG preconditioner. Spectral-equivalence reasoning. Predicting how iterations depend on smoothness and data coverage. The effect of `α`. Backward error as the comparison metric. | A5 |
| L | Limits: where FDM pays off (1D/2D/3D), the memory of dense `V_k`, conditioning, the separability requirement, why DCT/r2r is not exact (rank-2 end slopes, and the 2-D null space). | A5 |
| G | The plan: the phases, their order and exit criteria; each decision and its reasoning; edge cases; parked items and why; risks and which phase handles each. | A6 |

## Format

The exam takes one session; split it over two if it runs long. Ask one question at a time and wait for the answer.

1. **Closed book: derivation and reasoning.** About 8 questions, covering every competency at least once. No notes and no MATLAB.
2. **Open book: practical.** About 2 tasks, in MATLAB, with notes allowed.
   - One task must be implementing FDM from scratch for a problem you specify. Use a d, grid and coefficients that differ from those in the learn-path exercises. Check it against a sparse direct solve, by backward error.
   - The other task is either a **find-the-bug** task (for example a wrong `kron` order, a missing `c_k²`, a wrong `D_k` on a non-uniform grid, or classification using coordinates instead of weights) or a **predict-then-run** task (predict the PCG iteration trend, then measure it).
3. **Plan defence.** About 3 questions on competency G. Expect questions like "what would make you change X?" or "why is Y parked?".

## Grading

- Score each competency from 0 to 3:
  - 0 = absent;
  - 1 = recall without understanding;
  - 2 = correct and justified, with minor slips;
  - 3 = fluent, can extend to new cases.
- **Pass:** every competency scores at least 2, **and** the total is at least 14 out of 18.
- The practical FDM implementation task must be correct. Failing it is a fail overall, whatever the score.

## Records

Write `ai/exam/attempt-N.md` (N = 1, 2, …). It contains:
- the date;
- each question, a summary of the learner's answer, and your assessment;
- the score for each competency;
- pass or fail;
- for a fail, a **gap report**: concrete gaps, each tied to a learn-path stage, in a form the teaching agent can act on.

Then update the log in `ai/learn-path.md` and the status table in `ai/plan.md`:
- **Pass:** Phase 0a is set to done.
- **Fail:** Phase 0a stays in progress, with a pointer to the gap report.

A retest uses all-new questions and may concentrate on the failed competencies. It must still touch every competency.
