# Spec: Split Inbox 2.0 & VIP Senders

## Problem Statement

Unified Inbox previously collapsed Plume Mail's four deterministic triage categories (`primary`, `updates`, `newsletters`, `promotions`) into three coarse tabs (`Focused`, `All`, `Promotions & Newsletters`), mixing transactional notices (`updates`) with real human conversations (`primary`), mixing subscribed digests (`newsletters`) with marketing ads (`promotions`), and leaving a prominent layout gap caused by asymmetric `layoutPriority` on the third tab. In addition, users had no first-class way to designate VIP senders so critical people stay one click away across inbox triage, search, reading, and settings.

## Solution

Upgrade Unified Inbox into **Split Inbox 2.0 & VIP Senders**:

1. **Six-Way Split Inbox Bar (Apple Mail Sequoia + Plume Atelier)**
   - Unified Inbox exposes six cleanly balanced tabs: **Primary (`主要`)**, **VIP (`VIP`)**, **Updates (`通知`)**, **Digests (`订阅`)**, **Promos (`推广`)**, and **All (`全部`)**.
   - The active tab expands smoothly (critically damped `matchedGeometryEffect`, 0ms on keyboard switch) to display its icon, localized label, semantic tint, and live count; inactive tabs distribute evenly with crisp icon + compact monospaced count (and native hover tooltip + `⌃1`–`⌃6` shortcut hint), eliminating any empty void across `300pt–440pt` column widths in both Simplified Chinese and English.
   - Contextual per-tab batch actions right in the compact metadata bar:
     - **Promos (`推广`)**: non-destructive **Archive All** (archives promotional ads only, without touching subscribed newsletters).
     - **Updates (`通知`)** & **Digests (`订阅`)**: **Mark All Read** when unread items exist in that tab.
2. **Full-Stack VIP Senders**
   - Extend `SenderPreference` with `is_vip: Option<bool>` (SQLite `sender_preferences.is_vip`, safe idempotent migration) and `MessageSummary` with `is_vip: bool` (live joined on message queries).
   - Extend `SmartFolderCounts` with `inbox_primary`, `inbox_vip`, and `inbox_updates` alongside `inbox_promotions` and `inbox_newsletters` (all backwards-compatible `#[serde(default)]`).
   - Add `senders.set_vip` RPC (and preserve `is_vip` in `sender_prefs.upsert`), which persists VIP status, rescues non-manual promotional/newsletter mail from that sender into `primary` when enabling VIP, and broadcasts updated smart counts.
   - Support `category_filter: "vip"` in `messages.list` and `is:vip` in Search 2.0 (Rust + Swift parser + Quick Filter popover + remote search post-filter).
   - Surface VIP controls in `MessageDetailView` (header crown toggle pill), `MessageRowView` (subtle gold crown badge + right-click VIP & triage menu), `SettingsView` (Remembered Senders VIP badge), and `CommandPaletteView` (`⌘K` split-tab switching & toggle VIP).
   - Pre-seed two realistic VIP senders in Demo Mode (`zhiyao.lin@studio.example.com`, `alex.chen@gmail.com`) and support `--inbox-tab primary|vip|updates|newsletters|promotions|all` for deterministic Zero-Hijack UI testing.
