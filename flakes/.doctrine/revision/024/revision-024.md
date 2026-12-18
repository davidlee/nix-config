# REV REV-024 — SPEC-003: a Claude, Codex or pi jail registers as a postal launch

Revision — a pending revise-intent against authored governance/spec
truth. The structured `[[change]]` payload lives in the sister `revision-NNN.toml`;
this prose companion carries the rationale and the free-text before/after excerpts
for prose-body section edits.

## Rationale

Operator, 2026-12-18: a Claude, Codex or pi jail registers its harness as a postal launch from its
launcher, before bwrap (postal SL-004, DEC-014), so the harness can send and receive project mail.
SPEC-003's surface table gains a row (jails only: Claude, Codex and pi), and § Degrade and refuse
gains four rows, each caught by `checks.postal-launch`. No host-facts row: `/run/postal` is a
constant of the module, like `/run/zmx-state` (DEC-109).
