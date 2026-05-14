(*
    ============================================================
    Skill:    iec-scan-cycle
    POU:      FB_RecipeValidator   (AFTER — edge-triggered + periodic tamper check)
    Purpose:  CRC32-verify a recipe blob on change, with a slow background
              re-verification every t_BgInterval (tamper detection).
    Author:   iec-61131-skills v0.1.0
    Date:     2026-05-14
    Rev:      0.2 — refactored per scan-anti-patterns.md §H
    Status:   PRODUCTION TEMPLATE.
    Cost:     ~120 us on the (rare) edge or background tick;
              ~0.2 us per scan otherwise (one branch + one TON instance).
              Budget reduction vs. _before: ~600x on a 10 ms cyclic task.
    Behaviour preserved:
              - same output b_RecipeCorrupt on every recipe load.
              - same output on tamper (within t_BgInterval).
              - same CRC algorithm; outputs match _before bit-exact at
                the edges where _before would have computed.
    Determinism:
              - bounded FOR loop (compile-time constant).
              - one-shot computation on edge / background tick.
              - no unbounded loops, no recursion, no dynamic memory.
    ============================================================
*)

FUNCTION_BLOCK FB_RecipeValidator
VAR_INPUT
    n_RecipeID         : UDINT;
    arr_RecipeData     : ARRAY[0..1023] OF BYTE;
    n_CrcExpected      : DWORD;
    b_RecipeReloaded   : BOOL;                          (* operator / system pulse on reload *)
    t_BgInterval       : TIME := T#30s;                 (* periodic tamper check; 0 disables *)
END_VAR
VAR_OUTPUT
    b_RecipeCorrupt    : BOOL;
    n_CrcComputed      : DWORD;
    n_ValidationsTotal : UDINT;
END_VAR
VAR
    n_RecipeID_prev    : UDINT;
    fbRecipeReloadedEdge : R_TRIG;
    fbBgTimer          : TON;
    b_RunValidation    : BOOL;
    n_i                : INT;
END_VAR

(* ---- gate the validation on actual change or background tick ---- *)
fbRecipeReloadedEdge(CLK := b_RecipeReloaded);
fbBgTimer(IN := t_BgInterval > T#0s, PT := t_BgInterval);

b_RunValidation := (n_RecipeID <> n_RecipeID_prev)
                OR fbRecipeReloadedEdge.Q
                OR fbBgTimer.Q;

IF b_RunValidation THEN
    n_CrcComputed := 16#FFFFFFFF;
    FOR n_i := 0 TO 1023 DO
        n_CrcComputed := FUN_CRC32_Update(n_CrcComputed, arr_RecipeData[n_i]);
    END_FOR
    n_CrcComputed := n_CrcComputed XOR 16#FFFFFFFF;

    b_RecipeCorrupt := n_CrcComputed <> n_CrcExpected;
    n_ValidationsTotal := n_ValidationsTotal + 1;

    n_RecipeID_prev := n_RecipeID;

    (* WHY: restart the TON so the next background check happens t_BgInterval from now,
       not t_BgInterval from the previous tick — avoids drift after edge-triggered runs. *)
    fbBgTimer(IN := FALSE);
END_IF
