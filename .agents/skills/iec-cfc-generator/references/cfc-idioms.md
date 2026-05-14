# CFC (Continuous Function Chart) Idioms — Reference

Reference material for `iec-cfc-generator`. CFC is a **CODESYS extension**, not standard IEC 61131-3. Included because it is widely used in CODESYS shops for cascaded loops and complex signal flow.

---

## A. CFC vs FBD — the key differences

| Feature | FBD (IEC) | CFC (CODESYS) |
| --- | --- | --- |
| Block placement | Grid-locked | Free positioning anywhere on the page |
| Execution order | Implicit (left-to-right, top-to-bottom on the grid) | **Explicit tag per block** |
| Feedback | Allowed but discouraged without storage | Allowed with explicit feedback box |
| Page layout | One block per network or per page | Multiple subnetworks per page; macros for hierarchy |
| Portability | Standard IEC | **CODESYS-specific** |

**The big idea:** CFC lets you draw the topology naturally, then **explicitly tag** the execution order. This is powerful for control loops where evaluation order matters (cascaded PIDs) but also a foot-gun for engineers who forget the tags.

---

## B. Execution-order tags

Every block in a CFC network has a numeric execution-order tag. The runtime evaluates blocks in ascending order, regardless of visual layout.

```
                           Order tag
   ┌─────────┐                 1
   │ Sensor  ├─────┐
   └─────────┘     │
                   v
              ┌─────────┐      2
              │ Filter  ├──┐
              └─────────┘  │
                           v
                      ┌─────────┐   3
                      │ PID     ├──>  q_Output
                      └─────────┘
```

**Anti-pattern:** missing tags. CODESYS defaults to an undefined order; the network compiles but the runtime behavior depends on the editor's internal ordering, which is fragile.

**Best practice:**
- Every block has an explicit tag.
- Tags are dense (1, 2, 3, ...) with gaps reserved for future insertion (10, 20, 30, ... is a common convention).
- The order is documented in a sidecar diagram or POU comment when it is non-obvious.

---

## C. Feedback box

CFC requires an explicit **feedback box** marker on any wire that creates a feedback path:

```
   ┌─────────┐     ┌─────────┐
   │  Sum    ├────>│ Filter  ├──>  output
   └─────────┘     └────┬────┘
       ^               (FB)               ← feedback box marker
       │                │
       └────────────────┘
```

Without the marker, CFC refuses to compile a feedback loop (or — worse — silently introduces a one-cycle delay).

**Why explicit:** the one-scan delay through the feedback is now visible to the reviewer. Implicit feedback in FBD hides the delay; CFC forces you to document it.

---

## D. Cascaded control loop (the canonical CFC use case)

```
  r_LevelSP   ──>┐                                         ┌──> q_FlowSP
                  │   ┌──────────┐    ┌──────────┐         │
                  ├──>│ PID_outer├───>│ PID_inner├─────────┤
  r_LevelPV   ──>┘   │ (level)  │    │ (flow)   │         └──> q_ValveCmd
                      └──────────┘    └──────────┘
                          ^                 ^
                          │                 │
                  Order: 10            Order: 20
```

Outer loop (slow, level) drives the inner loop's setpoint (fast, flow). The inner loop drives the actuator. Tags ensure outer runs first.

**Wiring cues:**
- Outer SP saturates at inner's setpoint range; insert `LIMIT`.
- Bumpless cascade: inner manual mode tracks back into outer to prevent windup.
- Each loop has its own `ST_PIDParams` instance; do not share.

---

## E. Macros (subnetwork encapsulation)

CFC supports macros — graphical subnetworks that bundle a logically coherent block of logic. They look like a single block on the parent page but expand to their own network.

**When to use:**
- Repeated signal-conditioning patterns (raw → scale → filter → clamp).
- Logically distinct subsystems on a single chart.

**When not to use:**
- Cross-cutting concerns that need to be unrolled for readability.
- Performance-critical paths (macros may add a layer of indirection; profile if it matters).

Each macro carries its own execution-order numbering, scoped to within the macro.

---

## F. Layout best-effort

Unlike FBD's grid, CFC blocks can sit anywhere. This is freedom; it is also a maintenance hazard. Guidelines:

- Left-to-right signal flow on the main axis.
- Group blocks by execution order in vertical bands (column 1 = order 1–10, column 2 = order 11–20, etc.).
- Minimize wire crossings.
- Name every block instance, not auto-numbered.
- Comments per macro or per subnetwork header.

---

## G. Anti-patterns

### Implicit execution order

```
   block A     (no tag)
   block B     (no tag)
```

Compiles. Runtime order depends on editor internal sequencing. Fix: tag both.

### Feedback without feedback box

```
   block.Out ─────────────┐
            ^             │  (no FB marker)
            └─────────────┘
```

CODESYS either rejects this or silently inserts a one-cycle delay. Fix: mark the wire as feedback.

### CFC chosen for portable code

CFC is CODESYS-only. If the project may move to a different IEC vendor (Schneider Unity, Siemens, Beckhoff TwinCAT 3 — which supports CFC too actually, but variants differ), CFC bodies don't port. Use ST or FBD when portability matters.

### Macro hiding a state machine

Macros are graphical encapsulation, not flow control. A macro containing 12 nested conditionals belongs in ST or SFC.

---

## H. Common smells

| Smell | Diagnosis | Fix |
| --- | --- | --- |
| Missing execution-order tags | Runtime order undefined | Tag every block; use dense numbering |
| Feedback without `(FB)` marker | Implicit one-cycle delay | Add explicit feedback box |
| Auto-numbered block names | Diagnostics opaque | Name every instance |
| Macro doing IF/ELSE chains | Wrong tool | Move to ST |
| 50+ blocks on one page | Unreadable | Split via macros |
| Cross-page wires without page references | Hard to follow | Use named connectors with clear destinations |

---

## I. R18 fallback

If `mcp__codesys__set_pou_code` rejects the CFC body XML (R18 open):

1. Emit the topology + execution-order tags as PLCopenXML (or CODESYS-specific XML) in a sidecar `.xml` file.
2. Provide an ST equivalent in the response when feasible (CFC topologies usually map cleanly to ST sequences with explicit assignment order).
3. Offer the operator: paste the XML into the CODESYS editor, switch to ST, or wait for Phase 4 R18 resolution.

---

## J. Where CFC genuinely wins

- Cascaded PID loops where evaluation order is part of the design.
- Signal-flow networks that don't fit FBD's grid (asymmetric branches, retrofitted blocks).
- Process-engineering shops that have standardized on CFC for "loop drawings".
- Teaching diagrams where free positioning aids visual storytelling.

When the operator team has not standardized on CFC, **prefer ST** for new work — it ports, it diffs cleanly in git, and it survives library version churn.

---

## See also

- `iec-fbd-generator/references/fbd-idioms.md` — IEC-portable alternative for graphical signal flow.
- `iec-pid-control/references/pid-tuning.md` §J Cascade — the typical CFC use case.
- `iec-fb-architect/references/fb-design-checklist.md` — applies to CFC too.
- `iec-st-generator/references/st-idioms.md` — ST equivalents for migration.
- CODESYS Online Help — CFC editor, execution-order tags, feedback boxes.
