# Scan-Cycle Anti-Patterns — Reference

Reference material for `iec-scan-cycle`. The recurring shapes that consume scan time, with before/after refactors. Static analysis only — measurements via CODESYS profiler are required to confirm savings.

---

## A. Unbounded `WHILE`

**Before:**

```iecst
WHILE NOT b_Done DO
    (* ... work ... *)
END_WHILE
```

**Symptom:** if `b_Done` never becomes true (sensor fault, bug, etc.), the scan hangs and the task overruns.

**After:**

```iecst
VAR
    n_Iter : INT;
    n_MaxIter : INT := 256;             (* compile-time-bounded *)
END_VAR

n_Iter := 0;
WHILE NOT b_Done AND n_Iter < n_MaxIter DO
    (* ... work ... *)
    n_Iter := n_Iter + 1;
END_WHILE
IF n_Iter >= n_MaxIter THEN
    b_FaultLoopOverflow := TRUE;
END_IF
```

**Why:** every loop in cyclic code must have a strict iteration bound. Cost: one comparison and increment per iteration — negligible. Benefit: scan time cannot run away.

---

## B. Blocking call in cyclic code

**Before:**

```iecst
n_Bytes := SysFileRead(hFile, ADR(arr_Buf), 1024);   (* blocks until I/O completes *)
```

**Symptom:** the scan blocks until the OS returns. On a slow disk, 100 ms scan times.

**After:** non-blocking state machine.

```iecst
CASE n_FileState OF
    0: (* idle *)
        IF b_StartRead THEN
            hFile := SysFileOpenAsync(s_Path, MODE_READ);
            n_FileState := 1;
        END_IF
    1: (* await ready *)
        IF SysFileReadComplete(hFile, n_Status) THEN
            n_Bytes := SysFileBytesAvailable(hFile);
            (* ... consume ... *)
            n_FileState := 2;
        END_IF
    2: (* idle complete *)
        SysFileClose(hFile);
        n_FileState := 0;
END_CASE
```

**Why:** cyclic tasks have a budget; blocking calls violate the budget unpredictably. File I/O, network I/O, and any "wait for hardware" call belongs in an explicit state machine.

---

## C. Large array copy every scan

**Before:**

```iecst
arr_RecipeCurrent := arr_RecipeAll[n_ActiveRecipe];     (* 4096-element struct copy *)
```

**Symptom:** the copy executes every scan even though `n_ActiveRecipe` rarely changes — hundreds of microseconds wasted.

**After:** copy on change only.

```iecst
IF n_ActiveRecipe <> n_ActiveRecipe_prev THEN
    arr_RecipeCurrent := arr_RecipeAll[n_ActiveRecipe];
    n_ActiveRecipe_prev := n_ActiveRecipe;
END_IF
```

Or, when downstream consumers tolerate indirect access, avoid the copy entirely:

```iecst
p_ActiveRecipe REF= arr_RecipeAll[n_ActiveRecipe];
(* consumers read via p_ActiveRecipe^.field *)
```

**Why:** the copy is on an edge (`n_ActiveRecipe` changes); paying for it every scan is waste. `REFERENCE TO` is zero-cost but trades determinism guarantees for indirection — use only when the lifetime is clear.

---

## D. FB instantiation inside a loop

**Before:**

```iecst
FOR n_i := 1 TO 100 DO
    fbTimer( IN := arr_Conditions[n_i], PT := T#1s );   (* same TON instance, racing *)
    IF fbTimer.Q THEN
        arr_Outputs[n_i] := TRUE;
    END_IF
END_FOR
```

**Symptom:** one `fbTimer` instance is shared across 100 indices — its internal state is overwritten every loop iteration; the timer never works correctly.

**After:** array of FB instances.

```iecst
VAR
    arr_Timers : ARRAY[1..100] OF TON;
END_VAR

FOR n_i := 1 TO 100 DO
    arr_Timers[n_i]( IN := arr_Conditions[n_i], PT := T#1s );
    arr_Outputs[n_i] := arr_Timers[n_i].Q;
END_FOR
```

**Why:** FB instances carry state. Calling the same instance with different inputs in a tight loop is almost always a bug. The array makes each timer independent.

**Cost:** 100× the memory of one `TON`. If 100 instances are infeasible, the design needs a different approach (centralized timing wheel, etc.).

---

## E. Hot-path math chain

**Before:**

```iecst
r_Output := r_K1 * EXP(-r_x * r_K2) + r_K3 * LN(r_y + 1.0) + SQRT(r_z * r_z + 1.0);
(* runs every scan; r_K1..K3 are commissioning constants *)
```

**Symptom:** `EXP`, `LN`, `SQRT` are expensive — tens of microseconds each on weaker PLCs. Recomputing constants every scan wastes time.

**After:** factor invariants; lookup table for steep curves.

```iecst
(* one-time at FB_init *)
r_K1_neg_K2 := -r_K1 * r_K2;   (* if K2 is constant *)

(* per-scan *)
r_Term1 := r_K1 * EXP(r_K1_neg_K2 * r_x);    (* still one EXP, but no redundant multiplies *)
r_Term2 := r_K3 * LN(r_y + 1.0);
r_Term3 := SQRT(r_z * r_z + 1.0);
r_Output := r_Term1 + r_Term2 + r_Term3;
```

If `r_x` is bounded and the curve is well-behaved, replace `EXP` with a lookup table:

```iecst
arr_ExpTable : ARRAY[0..127] OF REAL;        (* populated at FB_init *)
n_Idx := REAL_TO_INT(LIMIT(0.0, r_x * 12.7, 127.0));
r_Term1 := arr_ExpTable[n_Idx];              (* O(1), no transcendental *)
```

**Why:** transcendentals are the single largest cost in many control loops. Lookup tables trade memory for time and are deterministic.

---

## F. Indirect dispatch in tight loops

**Before:**

```iecst
FOR n_i := 1 TO N DO
    arr_Stages[n_i].DoWork();        (* method on an interface — virtual dispatch *)
END_FOR
```

**Symptom:** virtual dispatch costs roughly twice a direct call on most PLC runtimes. In a 1 ms task with `N = 1000`, this matters.

**After:** when the type is known at compile time, use direct typed FB calls. When it isn't, batch the loop body to amortize dispatch cost (process more per call, fewer calls).

```iecst
(* type known at compile time *)
FOR n_i := 1 TO N DO
    arr_StagesTyped[n_i].DoWork();
END_FOR

(* type unknown: batch *)
FOR n_i := 1 TO N STEP n_BatchSize DO
    arr_Stages[n_i].DoWorkBatch(n_From := n_i, n_To := MIN(n_i + n_BatchSize - 1, N));
END_FOR
```

**Why:** interfaces and `IMPLEMENTS` are powerful abstractions but they have a cost in hot loops. Static dispatch is faster but loses the abstraction.

---

## G. `LREAL` where `REAL` suffices

**Before:**

```iecst
VAR
    r_Temp : LREAL;
    r_Rate : LREAL;
END_VAR

r_Temp := r_Temp + r_Rate * TIME_TO_LREAL(t_Cycle) / 1000.0;
```

**Symptom:** `LREAL` arithmetic is 1.5–4× slower than `REAL` on most PLC FPUs and consumes 2× the memory.

**After:** use `REAL` unless precision demands `LREAL` (run-hour accumulators, totalizers).

```iecst
VAR
    r_Temp : REAL;
    r_Rate : REAL;
END_VAR

r_Temp := r_Temp + r_Rate * TIME_TO_REAL(t_Cycle) / 1000.0;
```

**Decision rule:** `REAL` (32-bit) gives 7 decimal digits — plenty for most control variables (`r_Setpoint_degC`, `r_FlowRate_L_s`). `LREAL` (64-bit, 15 digits) is required for:
- Monotonic accumulators (run-hour, energy, totalized flow).
- High-precision coordinate transforms (motion control).
- Long-running PID integral terms with very small `Ki`.

---

## H. Scan-cycle work that should be edge-triggered

**Before:**

```iecst
(* runs every scan *)
n_Crc := FUN_CRC32(ADR(arr_RecipeData), SIZEOF(arr_RecipeData));
IF n_Crc <> n_CrcExpected THEN
    b_RecipeCorrupt := TRUE;
END_IF
```

**Symptom:** `arr_RecipeData` rarely changes. CRC-ing 4096 bytes every scan wastes time.

**After:** compute on change.

```iecst
IF n_RecipeID <> n_RecipeID_prev OR b_RecipeReloaded THEN
    n_Crc := FUN_CRC32(ADR(arr_RecipeData), SIZEOF(arr_RecipeData));
    IF n_Crc <> n_CrcExpected THEN
        b_RecipeCorrupt := TRUE;
    END_IF
    n_RecipeID_prev := n_RecipeID;
    b_RecipeReloaded := FALSE;
END_IF
```

**Why:** verification is a one-shot per load. Continuous verification is paranoia; combine it with a periodic background check (every 10 s on a low-priority task) for tamper detection.

---

## I. Hot-cold function split

For FBs that run mostly the same path with rare "cold" branches:

**Before:**

```iecst
IF b_RareCondition THEN
    fbExpensive(...);             (* rare; e.g. once per hour *)
END_IF

(* hot path follows *)
fbCheapLoop(...);
```

**Symptom:** when `b_RareCondition` is false, the `IF` is one branch per scan — fine. Make sure the `fbExpensive` instance does not still execute body code via its scan-side hooks.

**Refactor cue:** the FBs you instantiate are still in memory; some libraries run "always-on" maintenance in their body even when their primary input is false. Audit each library FB's per-scan cost in addition to your own code.

---

## J. Common detection grep patterns

Static analysis cues that turn up offenders quickly:

| Pattern | Probably worth investigating |
| --- | --- |
| `WHILE` without `EXIT` and without an iteration counter | Unbounded loop candidate |
| `FOR` with input-derived upper bound | Verify the bound is clamped |
| Method body containing `Sleep`, `SysFile*` blocking calls | Blocking-in-cyclic-code candidate |
| `arr_*` assignment in `VAR_OUTPUT` block | Per-scan array copy candidate |
| `EXP`, `LN`, `LOG`, `SIN`, `COS`, `SQRT` in hot paths | Transcendental cost candidate |
| `__NEW`, `__DELETE`, `MALLOC` | Dynamic memory in cyclic code — refuse |

---

## K. Reporting format

For each finding:

```
File:      <path>:<line>
POU:       <name>
Pattern:   <one of A..H>
Cost:      Small / Medium / Large
Rationale: <one sentence>
Refactor:  <before/after diff or pointer to this doc>
```

Estimated cost (static-only):
- **Small:** < 5 µs per scan or < 0.1% of typical scan time.
- **Medium:** 5–50 µs or 0.1–1%.
- **Large:** > 50 µs or > 1%.

Recommend the operator confirm via CODESYS profiler before applying the refactor; static estimates can be off by 2–5× depending on platform.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` §C Determinism, §H Performance.
- `iec-diagnostics/references/diagnostic-patterns.md` §C Scan-time monitor — for measurement.
- `iec-st-generator/references/st-idioms.md` — bounded loops, edge-triggered patterns.
- `iec-simulation-test/SKILL.md` — verify behavior preserved across refactors.
- CODESYS Online Help — profiler usage, `LTIME` resolution.
