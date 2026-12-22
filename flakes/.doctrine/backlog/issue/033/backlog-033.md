# ISS-033: Nudge's notification action is umbriel-only: fails under river and sway

<!-- Backlog item body — context, detail, links. The structured, queried fields
     live in the sister `backlog-NNN.toml`; this prose is free-form and is never
     structurally parsed (the storage rule). -->

`attention.nudge` (personal-linux) runs `features/attention/nudge/main.nu`
every ten minutes. Its notification button runs
`~/.config/umbriel/scripts/raise-cycle-or-spawn`
(`features/attention/nudge/nudge.nu:19,35,47`), which exists only in an
umbriel session. Under river (Sleipnir sometimes; Gungnir always, SL-025)
or sway, the button fails. The nudge itself works.

Found by RV-050 F-9 (Codex). Fix: raise or spawn through a
session-neutral action, or one chosen per session.
