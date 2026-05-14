# IL Deprecation, Accumulator Semantics, and ST-Migration Reference

Reference material for `iec-il-generator`. Why IL is deprecated, the accumulator gotchas that drive most IL bugs, and a side-by-side ST migration cheat sheet.

---

## A. Deprecation header (mandatory in every emitted POU)

```iecst
(*
    ============================================================
    DEPRECATED LANGUAGE — Instruction List (IL)
    ============================================================
    IL was deprecated in IEC 61131-3 3rd edition (2013).
    New code should use Structured Text (ST).

    This POU exists for legacy maintenance only.

    Modern equivalent (ST):
        See <PouName>_ST_equivalent if generated, or
        invoke iec-st-generator to migrate.

    Generated: <YYYY-MM-DD>  by  iec-il-generator v<version>
    CODESYS:   V3.5 SP22 (IL still compiled despite deprecation)
    ============================================================
*)
```

The header is canonical; cannot be paraphrased weaker or stripped during review.

---

## B. The implicit accumulator — IL's primary foot-gun

Every IL instruction reads, writes, or both reads-and-writes a single implicit register: the **current result** (CR), or "accumulator". The CR carries the value from one instruction to the next.

```
LD   a            (* CR := a *)
ADD  b            (* CR := CR + b  ==> a + b *)
MUL  c            (* CR := CR * c  ==> (a + b) * c *)
ST   result       (* result := CR *)
```

Mistakes happen when:
- A long chain confuses the reader about the CR's current type or value.
- A `CAL` (function-block call) reads/writes CR in vendor-specific ways.
- A jump (`JMP`) lands in code that assumes a different CR.

**Every IL block in generated code carries an accumulator-state comment on entry:**

```
(* CR == r_Setpoint_degC (REAL) on entry *)
LD   r_Setpoint_degC
SUB  r_PV_degC
(* CR == error (REAL) *)
MUL  r_Kp
(* CR == proportional term *)
ST   r_PTerm
```

---

## C. Operator type ambiguity

IL operators are weakly typed. The same `MUL` instruction works for `INT` and `REAL`, with conversions happening implicitly. Cross-version behavior differences cluster around:

| Concern | CODESYS V3.5 SP22 | Older versions / other vendors |
| --- | --- | --- |
| Implicit `INT → REAL` on mixed `MUL` | Promotes to REAL, returns REAL | Some vendors truncate to INT |
| `DIV` by zero | Returns 0 and sets a runtime flag | Varies; some throw exception |
| Overflow on `ADD` of `SINT` operands | Saturates or wraps; runtime-flag dependent | Wraps silently |
| Boolean operators on non-boolean CR | Coerces to BOOL via "non-zero is TRUE" | Varies |

**Fix:** pin operand types explicitly. Use the typed instructions where available (`MULREAL`, `ADD_INT` — vendor-specific names). Convert at the boundaries:

```
LD   r_RawCounts (INT)
INT_TO_REAL          (* CR == r_RawCounts as REAL *)
MUL  r_ScaleFactor   (* CR == scaled REAL *)
ST   r_Engineering
```

---

## D. Jump labels

```
        LD   i_StartRequested
        JMPC ContinueIfStarted    (* JMP if CR is TRUE *)
        JMP  Done

ContinueIfStarted:
        LD   r_Setpoint
        ST   r_Active

Done:
        RET
```

Rules:
- Every label is unique within the POU.
- Every `JMP` / `JMPC` / `JMPNC` targets a defined label.
- Fall-through past a label is allowed but discouraged — make every block's exit explicit (`JMP` or `RET`).
- Backwards jumps create loops; bound them with an iteration count to satisfy `iec-fb-architect/references/fb-design-checklist.md` §C.

---

## E. `CAL` semantics

```
        CAL  fbTimer( IN := i_Start, PT := T#1s )
        LD   fbTimer.Q
        ST   q_Output
```

`CAL` invokes a function block instance. Across CODESYS versions and across vendors:
- CR may be preserved, set to the call's primary output, or left undefined.
- Named-argument syntax (`IN := i_Start`) is the safe form.
- Positional argument syntax exists but is fragile across vendor variants.

**Default in this skill:** always emit named arguments; always re-`LD` after a `CAL` to set CR to a known value before the next instruction.

---

## F. Side-by-side ST migration

### Boolean logic

```
IL:                              ST:

LD   i_Start                     q_Run := (i_Start OR q_Run)
OR   q_Run                                 AND NOT i_Stop;
ANDN i_Stop
ST   q_Run
```

### Arithmetic

```
IL:                              ST:

LD   r_RawValue                  r_Scaled := (r_RawValue
SUB  r_Offset                                  - r_Offset)
MUL  r_Gain                                  * r_Gain;
ST   r_Scaled
```

### Conditional

```
IL:                              ST:

LD   r_Temp                      IF r_Temp > r_MaxTemp THEN
GT   r_MaxTemp                       b_Overheated := TRUE;
JMPC SetOverheat                 ELSE
LD   FALSE                           b_Overheated := FALSE;
ST   b_Overheated                END_IF
JMP  Done

SetOverheat:
LD   TRUE
ST   b_Overheated

Done:
```

### Timer

```
IL:                              ST:

CAL  fbTON(                      fbTON(IN := i_Cond, PT := T#5s);
    IN := i_Cond,                q_Out := fbTON.Q;
    PT := T#5s
)
LD   fbTON.Q
ST   q_Out
```

The ST forms are always shorter and clearer. Migration is mechanical for most legacy IL.

---

## G. Common IL bugs

| Bug | Symptom | Fix |
| --- | --- | --- |
| Forgot to `LD` before `JMPC` | Conditional jump tests stale CR | Always `LD <condition>` immediately before `JMPC` |
| Type mismatch in `MUL` chain | Result truncated or promoted unexpectedly | Pin types with explicit conversions |
| `JMP` past a `ST` that should run | Output never gets written | Trace every jump path; ensure all stores execute |
| `S` / `R` instruction confusion | Boolean output stays set forever | Avoid IL `S`/`R`; use explicit `ST TRUE` / `ST FALSE` and recovery logic |
| `CAL` clobbering CR | Next instruction operates on call's return value, not the previously-loaded value | Always `LD` after `CAL` |
| Backwards `JMP` without iteration bound | Infinite loop hangs scan | Bound with explicit iteration counter |

---

## H. Detection tips for legacy review

When reviewing existing IL code:
1. Annotate the CR at every entry/exit of every block.
2. Find every `JMP` and verify the target's expected CR state matches.
3. Find every `CAL` and verify the next instruction sets CR explicitly.
4. Find every `S` / `R` and verify a matching counterpart exists.
5. Look for unbounded backward jumps — almost always a bug or a candidate for `WHILE` in ST.

---

## I. Migration log

When the project authorizes IL → ST migration, track per-POU:

| POU | Lines (IL) | Lines (ST) | Migrated | Test scenarios | Sign-off |
| --- | --- | --- | --- | --- | --- |
| `FB_LegacyMotorCtrl` | 240 | 95 | 2026-05-20 | 12/12 pass | <engineer> |
| `FB_LegacyAlarmLatch` | 80 | 42 | pending | — | — |

Target: zero IL POUs in the project. Realistic: every maintenance touch migrates one POU.

---

## J. When IL is genuinely the right choice (very rarely)

- **The customer's policy explicitly forbids rewriting** and the change scope is one or two instructions.
- **The POU runs on a legacy controller** that only supports IL (some older Allen-Bradley / Schneider compact PLCs predate full ST support).
- **A regulatory document references the IL by line number** and rewriting would invalidate the reference.

In every other case, refuse to emit new IL and route the user to `iec-st-generator`.

---

## See also

- `iec-st-generator/references/st-idioms.md` — modern equivalents.
- `iec-fb-architect/references/fb-design-checklist.md` — applies to IL too (loops bounded, no recursion, etc.).
- `iec-naming-conventions/references/conventions-table.md` — IL identifiers follow the same convention.
- IEC 61131-3 standard, 3rd edition (2013), Annex F — deprecation note.
- CODESYS Online Help — IL instruction reference, vendor-specific operator behavior.
