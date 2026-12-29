# 02: Per-Sender Translation & Light-Paper Memory UX + Settings Management

**What to build:** Connect per-sender reading preferences into the macOS Reading Pane and Settings so that toggling Light Paper in Dark Mode remembers the sender automatically, the translation capsule menu allows remembering or resetting per-sender translation behavior, opening future emails restores saved preferences seamlessly (hitting the SQLite translation cache first), and Settings lists all remembered senders with one-click reset.

**Blocked by:** 01: Per-Sender Reading Preferences — Store, RPC & Resolution Engine

**Status:** done

- [x] Toggling Light Paper vs. Dark Adaptive on an HTML email in Dark Mode persists that sender's `force_light_paper` preference and automatically restores it when opening other emails from the same sender.
- [x] Translation capsule's `🌐` menu provides clear per-sender actions (Remember current mode/engine & always translate for this sender, Never auto-translate this sender, Reset sender preference) with a visual indicator when a sender rule is active.
- [x] Opening an email applies `SenderPreferenceResolver` cleanly without race conditions during rapid `j`/`k` navigation; per-sender auto-translation hits the SQLite translation cache first, and manual in-session mode/dismissal actions always override the remembered rule for the active session.
- [x] Settings displays all senders with saved reading preferences alongside one-click removal/reset and an empty state when none are saved, with full EN/ZH localization parity and zero orphaned keys.
- [x] Passes Zero-Hijack background macOS UI verification (`peekaboo` + `decision-gate --preset ui-qa` `PASS`, `exit_code: 0`) in Dark and Light appearances.
