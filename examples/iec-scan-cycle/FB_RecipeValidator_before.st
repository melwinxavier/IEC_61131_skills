(*
    ============================================================
    Skill:    iec-scan-cycle
    POU:      FB_RecipeValidator   (BEFORE — anti-pattern: scan-cycle work that should be edge-triggered)
    Purpose:  CRC32-verify a recipe blob on every scan to catch corruption.
              Demonstrates the pattern called out in
              iec-scan-cycle/references/scan-anti-patterns.md §H
              ("Scan-cycle work that should be edge-triggered").
    Author:   iec-61131-skills v0.1.0
    Date:     2026-05-14
    Rev:      0.1 — initial (before refactor)
    Status:   ANTI-PATTERN. See FB_RecipeValidator_after.st for the fix.
    Cost:     ~120 us per scan on a typical V3.5 PLC for a 4 KB blob
              (every scan, regardless of whether the recipe changed).
    Determinism: passes the bounded-loop rule (CRC has compile-time bound),
                 but wastes the budget — the work is not gated on actual change.
    ============================================================
*)

FUNCTION_BLOCK FB_RecipeValidator
VAR_INPUT
    n_RecipeID         : UDINT;
    arr_RecipeData     : ARRAY[0..1023] OF BYTE;   (* 4 KB blob *)
    n_CrcExpected      : DWORD;
END_VAR
VAR_OUTPUT
    b_RecipeCorrupt    : BOOL;
    n_CrcComputed      : DWORD;
    n_ValidationsTotal : UDINT;       (* count to show how often we compute *)
END_VAR
VAR
    n_i : INT;
END_VAR

(* ---- ANTI-PATTERN: recomputed every scan, even when the recipe has not changed ---- *)
n_CrcComputed := 16#FFFFFFFF;
FOR n_i := 0 TO 1023 DO
    n_CrcComputed := FUN_CRC32_Update(n_CrcComputed, arr_RecipeData[n_i]);
END_FOR
n_CrcComputed := n_CrcComputed XOR 16#FFFFFFFF;

b_RecipeCorrupt := n_CrcComputed <> n_CrcExpected;
n_ValidationsTotal := n_ValidationsTotal + 1;
