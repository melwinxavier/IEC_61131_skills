# Function Block Diagram Idioms — Reference

Reference material for `iec-fbd-generator`. Network patterns, feedback handling, and the rationale for "every input wired, every block named".

---

## A. When FBD is the right form

FBD shines when:
- Signal flow is the dominant mental model (analog signal chains: raw → filter → scale → clamp → output).
- The audience reads schematics natively (instrument technicians, process engineers).
- The network is mostly fan-in / fan-out without deep conditional branching.

FBD falls down on:
- Heavy arithmetic with conditionals (use ST).
- Complex state machines (use SFC or ST `CASE`).
- Many parallel branches that need explicit execution order (use CFC).

When the spec is heavy on `IF/ELSE` chains, push back: ST will be cleaner.

---

## B. Canonical signal-conditioning chain

```
i_AnalogRaw  ──>  [SCALE]  ──>  [FILTER]  ──>  [LIMIT]  ──>  r_EngineeringValue
                  ┌─────────┐   ┌────────┐    ┌───────┐
                  │ FB_Scale│   │FB_LPF1 │    │ LIMIT │
                  │ K, B    │   │ alpha  │    │ MN MX │
                  └─────────┘   └────────┘    └───────┘
```

Each block is a named instance. The wire from `[SCALE].Out` to `[FILTER].In` carries the intermediate signal.

**ST equivalent for reviewer:**

```iecst
r_Scaled   := r_K * INT_TO_REAL(i_AnalogRaw) + r_B;
fbFilter(In := r_Scaled, Alpha := r_FilterCoef);
r_Clamped  := LIMIT(r_MinValue, fbFilter.Out, r_MaxValue);
r_EngineeringValue := r_Clamped;
```

**Why named instances rather than auto-numbered:** when a fault occurs at runtime, the diagnostic message references `FB_LPF1` (or `fbInletFilter`) — meaningful. `_FB_LPF1_001` is gibberish.

---

## C. Open-input handling (anti-pattern)

```
                  ┌──────────┐
i_Pressure   ───>│ AND      │
                  │       Out├──>  q_Permit
i_Override        │          │
   (NOT wired)    └──────────┘
```

**Symptom:** the open input defaults to `FALSE` (or `0`). `q_Permit` is always FALSE. The bug is silent — no compile error.

**Fix:** every input must be either wired to a signal or assigned an explicit constant input in the block parameters:

```
i_Override = FALSE     ← explicit constant
```

**Audit rule:** before declaring done, walk every block in every network and confirm no open inputs.

---

## D. Explicit feedback storage

```
       ┌─────────────────────────────────┐
       │                                 │
       v                                 │
   ┌─────┐    ┌───────────┐    ┌──────┐  │
i ─>│ FB1 ├──>│ Selector  ├───>│ SR   │──┘ Out
       └─────┘    └───────────┘    └──────┘
                                     ^
                                     │
                                  feedback
                                  via SR
```

**Why explicit `SR` / `RS`:** FBD networks without explicit feedback storage create one-cycle delays that depend on evaluation order. The order is deterministic but invisible. An `SR` block makes the latch behavior unambiguous and operators can reason about it.

**Anti-pattern (implicit feedback):**

```
   wire from BlockA.Out goes back to BlockA.In via a parallel path
   without any storage block in between.
```

This creates an implicit one-scan delay (the wire's value is BlockA's previous-scan output). It works, but it surprises readers.

**Fix:** insert an explicit "memory" block (`SR`, `RS`, a `FB_LastValue`, or simply a `VAR` accessed from ST). The delay is documented.

---

## E. Operators vs FBs

FBD permits IEC operators directly:

```
   a ──>┐
        │AND─> out
   b ──>┘
```

Operators are nameless. For non-trivial logic, prefer named FB instances even when an operator would suffice — the FB instance carries a label that can be referenced in diagnostics and comments.

A 3-input AND with a single output: use the operator. A 5-block conditioning chain: name each block.

---

## F. Fan-out (single signal, multiple consumers)

```
                ┌───>  FB_Pump_A.SP
   r_Setpoint ──┤
                ├───>  FB_Pump_B.SP
                │
                └───>  FB_Display.r_Value
```

Fan-out is free in FBD — one wire feeds multiple block inputs. No copy cost.

**Anti-pattern:** running the same signal through three separate `MOVE` blocks to "distribute" it. The wire already does that.

---

## G. Fan-in (multiple sources, one consumer)

FBD does not allow two wires to converge on one input. Use an explicit selector:

```
   src_A ──>┐
   src_B ──>│MUX  ───>  consumer.In
   src_C ──>┘
            ^
            |
            n_Select
```

`MUX` selects one of N inputs based on the selector. `SEL` is the 2-input variant (boolean selector).

---

## H. Type compatibility at block borders

```
   i_AnalogInt (INT)  ──>  FB_Scale.In_REAL    ← TYPE MISMATCH
```

FBD does not silently coerce. Insert an explicit converter:

```
   i_AnalogInt  ──>  INT_TO_REAL  ──>  FB_Scale.In_REAL
```

**Why explicit:** the conversion is a real cost (no-op in most cases, but `LREAL_TO_INT` truncates and can overflow). Making it explicit forces the reviewer to think about precision and range.

---

## I. Library FB version drift

FBD references block types by name. CODESYS `Standard.TON` is not the same as a vendor library's `TON`; the parameters may differ. Pin the library in the project's Library Manager and document the version in the POU header.

**Smell:** the same network compiles on one project and breaks on another. The library version differs. Pin it.

---

## J. Page layout best-effort

The `mcp__codesys__create_pou` MCP call creates an empty FBD shell. Body injection via PLCopenXML carries optional layout hints (grid coordinates per block). When the spec includes layout hints:

- Minimize wire crossings.
- Group related blocks into one network rather than one block per network.
- Page break naturally at a fan-out junction or a step boundary.

When the spec is layout-agnostic, emit a flat left-to-right layout with one network per logical operation. CODESYS will accept it and the operator can re-arrange in the editor.

---

## K. Common smells

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Open inputs on instantiated blocks | Defaults to FALSE/0; silent bug | Wire every input or assign explicit constant |
| Auto-numbered block instances | `_FB_TON_001` in diagnostics | Name every instance (`fbDebounce`, `fbStartupDelay`) |
| Implicit feedback wire | One-scan delay; reader-confusing | Insert explicit storage (`SR`, `RS`, `FB_LastValue`) |
| Type-mismatched wires | Compile error or silent truncation | Explicit conversion block |
| Library version drift | Network works in one project, fails in another | Pin library version in Library Manager + header comment |
| 50-block network | Unreadable | Split into networks by functional area |
| `IF/ELSE` chain emulated in FBD | Each conditional is a `SEL` block; readability degrades | Refactor to ST |

---

## L. R18 fallback

If `mcp__codesys__set_pou_code` rejects PLCopenXML FBD body (R18 still open):

1. Emit the network topology as PLCopenXML in a sidecar `.xml` file.
2. Document the equivalent ST in the response.
3. Offer the user the same three options as `iec-ld-generator` (manual paste, switch to ST, or wait for Phase 4).

The action body (per-block parameters, type info) is preserved in the sidecar so the operator can recreate the network in the FBD editor.

---

## See also

- `iec-fb-architect/references/fb-design-checklist.md` — applies to FBD too.
- `iec-st-generator/references/st-idioms.md` — ST equivalents for review.
- `iec-cfc-generator/references/cfc-idioms.md` — CFC alternative when explicit execution order is needed.
- `iec-ld-generator/references/ld-idioms.md` — LD alternative for boolean logic.
- IEC 61131-3 standard, 3rd edition (2013), §3 Function Block Diagram — authoritative grammar.
- CODESYS Online Help — FBD editor, standard library blocks.
