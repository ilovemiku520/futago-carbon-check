import Std

/-!
One-sided confidence set for a fixed list of 331 labels.
Every position has a fixed Boolean result. Take nine independent uniform
draws with replacement, so each ordered path of positions has equal mass.
The theorem checks counts, conditional on this sampling model. It makes no
claim about a particular random generator or the correctness of file tests.
Recheck with Lean 4.19.0 using `lean Confidence.lean`.
-/

namespace Audit

variable {α : Type}

/-- Each step uses the entire original population. Duplicate paths keep
their multiplicity, even when different positions have the same value. -/
def paths (xs : List α) : Nat → List (List α)
  | 0 => [[]]
  | n + 1 => xs.flatMap fun x => (paths xs n).map (x :: ·)

/-- Count extensions by a successful first draw. -/
theorem step (xs : List α) (ys : List (List α)) (p : α → Bool) :
    ((xs.flatMap fun x => ys.map (x :: ·)).filter (fun z => z.all p)).length =
      (xs.filter p).length * (ys.filter (fun z => z.all p)).length := by
  induction xs with
  | nil => simp
  | cons x xs ih =>
    rw [List.flatMap_cons, List.filter_append, List.length_append, ih,
        List.filter_map, List.length_map]
    cases hp : p x <;>
      simp [Function.comp_def, hp, Nat.add_mul, Nat.add_comm, List.filter_eq_nil_iff]

theorem all_count (xs : List α) (p : α → Bool) (n : Nat) :
    ((paths xs n).filter (fun z => z.all p)).length = (xs.filter p).length ^ n := by
  induction n with
  | zero => simp [paths]
  | succ n ih => rw [paths, step, ih, Nat.pow_succ, Nat.mul_comm]

theorem total_count (xs : List α) (n : Nat) :
    (paths xs n).length = xs.length ^ n := by
  have hs : xs.filter (fun _ => true) = xs := List.filter_eq_self.mpr (by simp)
  have hz : (paths xs n).filter (fun z => z.all (fun _ => true)) = paths xs n :=
    List.filter_eq_self.mpr (by simp [List.all_eq_true])
  simpa only [hs, hz] using all_count xs (fun _ => true) n

/-- Lower limit for the number of successful labels, with no positive
claim if any of the nine draws fails. -/
def lower (p : α → Bool) (z : List α) (limit : Nat) : Nat :=
  if z.all p then limit else 0

theorem threshold (k : Nat) :
    20 * k ^ 9 ≤ 331 ^ 9 ↔ k < 238 := by
  constructor
  · intro h
    by_cases hk : k < 238
    · exact hk
    · have h₁ := Nat.mul_le_mul_left 20 (Nat.pow_le_pow_left (Nat.le_of_not_lt hk) 9)
      have h₂ : 331 ^ 9 < 20 * 238 ^ 9 := by decide
      exact False.elim (Nat.not_lt_of_ge (Nat.le_trans h₁ h) h₂)
  · intro h
    have h₁ := Nat.mul_le_mul_left 20 (Nat.pow_le_pow_left (show k ≤ 237 by omega) 9)
    exact Nat.le_trans h₁ (by decide)

theorem boundary :
    20 * 237 ^ 9 ≤ 331 ^ 9 ∧ 331 ^ 9 < 20 * 238 ^ 9 := by decide

theorem largest_limit (L : Nat) :
    20 * (L - 1) ^ 9 ≤ 331 ^ 9 ↔ L ≤ 238 := by
  rw [threshold]
  omega

/-- 71.9% truncated to one decimal place. -/
theorem percentage :
    (1000 * 238) / 331 = 719 ∧ 719 * 331 ≤ 1000 * 238 ∧
    1000 * 238 < 720 * 331 ∧ 70 * 331 < 100 * 238 := by decide

theorem miss_count (xs : List α) (p : α → Bool) (limit : Nat) :
    let k := (xs.filter p).length
    ((paths xs 9).filter (fun z => decide (k < lower p z limit))).length =
      if k < limit then k ^ 9 else 0 := by
  intro k
  by_cases h : k < limit
  · have e : (fun z => decide (k < lower p z limit)) = (fun z => z.all p) := by
      funext z
      cases he : z.all p <;> simp [lower, he, h]
    rw [e, all_count, if_pos h]
  · rw [if_neg h]
    have e : (paths xs 9).filter (fun z => decide (k < lower p z limit)) = [] := by
      apply List.filter_eq_nil_iff.mpr
      intro z _
      cases he : z.all p <;> simp [lower, he, h]
    rw [e]
    rfl

theorem risk_bound (xs : List α) (p : α → Bool) (hx : xs.length = 331) :
    let k := (xs.filter p).length
    20 * ((paths xs 9).filter (fun z => decide (k < lower p z 238))).length ≤
      (paths xs 9).length := by
  dsimp only
  rw [miss_count xs p 238, total_count, hx]
  split
  · exact (threshold _).mpr ‹_›
  · simp

theorem partition (ys : List (List α)) (p : α → Bool) (k : Nat) :
    (ys.filter (fun z => decide (k < lower p z 238))).length +
      (ys.filter (fun z => decide (lower p z 238 ≤ k))).length = ys.length := by
  induction ys with
  | nil => rfl
  | cons z ys ih =>
    by_cases hz : k < lower p z 238
    · simp only [List.filter_cons, hz, Nat.not_le_of_gt hz, decide_true,
        decide_false, Bool.false_eq_true, if_true, if_false, List.length_cons]
      omega
    · simp only [List.filter_cons, hz, Nat.le_of_not_lt hz, decide_true,
        decide_false, Bool.false_eq_true, if_true, if_false, List.length_cons]
      omega

/-- Under equally likely ordered draws, at least 95% of all paths return
a lower limit no larger than the true number of successful labels. -/
theorem coverage (xs : List α) (p : α → Bool) (hx : xs.length = 331) :
    let k := (xs.filter p).length
    95 * (paths xs 9).length ≤
      100 * ((paths xs 9).filter (fun z => decide (lower p z 238 ≤ k))).length := by
  dsimp only
  have h := risk_bound xs p hx
  dsimp only at h
  have hpart := partition (paths xs 9) p (xs.filter p).length
  omega

/-- Every possible count is attained within the model, including 0 and 331.
List positions are distinct labels. -/
theorem realize (k : Nat) (hk : k ≤ 331) :
    ∃ xs : List Bool, xs.length = 331 ∧ (xs.filter id).length = k := by
  refine ⟨List.replicate k true ++ List.replicate (331 - k) false, ?_, ?_⟩
  · rw [List.length_append, List.length_replicate, List.length_replicate]
    omega
  · rw [List.filter_append, List.filter_replicate_of_pos (by rfl),
        List.filter_replicate_of_neg (by decide), List.append_nil, List.length_replicate]

/-- A population with exactly 238 matches witnesses failure of the 95%
requirement for every larger all-success limit. -/
theorem sharp (L : Nat) (h : 238 < L) :
    ∃ xs : List Bool, xs.length = 331 ∧ (xs.filter id).length = 238 ∧
      (paths xs 9).length <
        20 * ((paths xs 9).filter (fun z =>
          decide ((xs.filter id).length < lower id z L))).length := by
  obtain ⟨xs, hx, hk⟩ := realize 238 (by decide)
  refine ⟨xs, hx, hk, ?_⟩
  rw [miss_count xs id L, total_count, hx, hk, if_pos h]
  exact boundary.2

/-- Eight versus nine draws at a 70% target.
231 successes are possible below 70%, yet eight all-success draws then
occur more often than 5%. Nine all-success draws meet that test. -/
theorem design_check :
    100 * 231 < 70 * 331 ∧ 70 * 331 < 100 * 232 ∧
    331^8 < 20 * 231^8 ∧ 20 * 231^9 ≤ 331^9 := by decide

theorem population_size (xs : List α) (hx : xs.length = 331) :
    (paths xs 9).length = 331 ^ 9 ∧ 0 < (paths xs 9).length := by
  rw [total_count, hx]
  decide

#print axioms population_size
#print axioms step
#print axioms all_count
#print axioms total_count
#print axioms boundary
#print axioms threshold
#print axioms largest_limit
#print axioms percentage
#print axioms miss_count
#print axioms risk_bound
#print axioms partition
#print axioms coverage
#print axioms realize
#print axioms sharp
#print axioms design_check

end Audit

