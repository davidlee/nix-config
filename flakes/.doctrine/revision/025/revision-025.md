# REV REV-025 — SPEC-002: the aarch64 guest's headless profile is moot

Revision — a pending revise-intent against authored governance/spec
truth. The structured `[[change]]` payload lives in the sister `revision-NNN.toml`;
this prose companion carries the rationale and the free-text before/after excerpts
for prose-body section edits.

## Rationale

<!-- Why this revision: what authored truth needs to change and why, the scope of
     the staged delta, and (for ADR/POL/STD/prose rows) the before/after excerpts
     the structured payload only labels. Seeded at `revision new`. -->

SL-025 built the RFC-001 W7 guest as Gungnir, a graphical host that selects
`workstation` + `personal-linux`. No headless profile is planned (RFC-001
revised in SL-025). SPEC-002 § Open questions still lists one as a pending
extension of the author contract. Applied at SL-025 `/reconcile`.

SPEC-002, § Open questions, "Lean defaults and new hosts" (prose):

Before:

> A headless profile for the planned aarch64 guest (RFC-001 W7), lean
> selection defaults (IMP-006) and a username per host (IMP-011) would each
> extend the author contract.

After:

> Lean selection defaults (IMP-006) and a username per host (IMP-011) would
> each extend the author contract. The aarch64 guest (RFC-001 W7) became
> Gungnir, a graphical host on the existing profiles (SL-025); it needed no
> headless profile.
