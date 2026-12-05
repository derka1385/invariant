# Product

<!-- impeccable:product-schema 1 -->

## Platform

macOS (native SwiftUI, macOS 14+). Not web, not iOS. Inferred from `macos/Package.swift`; the landing site under `landing/` is a separate Persuade surface.

## Users

Both roles are first-class (confirmed 2026-12-05):
- **Workspace owner / security administrator**: answers held changes, writes and activates publication policy, pauses a device or the whole team (emergency stop), watches decisions and transfers.
- **Member**: works in a governed workspace, sees their own transfers, files, held changes and what the policy decided about them. Never sees admin controls as enabled.
Role is decided per workspace by the host (`details.manager`, `overview.admin`), never by the app.

## Product Purpose

INVARIANT is a hybrid neural-symbolic security layer for collaborative AI agents. A compromised agent may change local files, but suspicious or unauthorized changes must not reach other team members. Prolog enforces explicit human rules, AgentDoG assesses contextual risk, and the SyncHack host is the mandatory publication gate. The product is growing into an enterprise AI security and governance platform (LLM gateway, agent identities, data access).

## Positioning

Control happens at the publication gate, server side, with a human-readable policy and a hash-chained audit: a change is published only when the policy allows it and the detector says safe; otherwise a human answers. It does not claim to protect local commands, local reads or anything outside the gate.

## Operating Context

Security admins and team leads on a Mac during the working day, often beside an IDE and agent sessions. Sessions are short and frequent (answer an approval, check a stop) plus occasional deep work (policy authoring, incident review). Data comes from: the local SyncHack native bridge (`synchack/client-core/invariant-native.ts`), the host's `/security` API, the LLM gateway `/healthz` (separate branch), governance agents API (in development).

## Capabilities and Constraints

- Real today: workspaces (create/join/invite), members and presence, decisions (allow/review/block), approve/reject, device pause and emergency stop, transfers and transit modes, shared files with protected-file markers, network request tracking, policy builder (preview/activate/revoke, revisions), detector settings.
- In development on other branches: LLM Security Gateway (`feature/llm-security-gateway`), governed AI agents and grants (`feature/core-security-governance`, uncommitted).
- Not implemented: authentication/SSO, organisation management, multi-org, integrations, analytics backend. Must be shown as not configured, never simulated.
- Languages: English, French, Swedish. Default follows macOS, fallback English (confirmed).
- Appearance: dark-first; light mode must stay legible (confirmed).

## Brand Commitments

- Name INVARIANT, split-parallelogram mark (`landing/assets/vector/mark-cobalt.svg`), wordmark asset.
- Palette roots: ink #101420, night #11182a, deep #101c3d, cobalt #2448db, sky #b6c4ff, paper #f5f2ea.
- Brand face: Space Grotesk (SIL OFL, `assets/charte-v2`).

## Evidence on Hand

Measured benchmark in `evaluation/summary.csv` and `docs/status-2026-12-05.txt` (small samples, stated as such). No customers, no uptime figures, no security scores exist: the UI must never invent metrics. Demo data is labelled as demonstration.

## Product Principles

1. Never fabricate protection: every number on screen comes from a host answer, with its time and source.
2. Security controls are one click from anywhere; destructive ones confirm and say what they change.
3. Admin and member see the same map; permissions change what is actionable, not what exists.
4. Unavailable modules say so plainly and name what would make them available.

## Accessibility & Inclusion

Reduce Motion honoured everywhere; VoiceOver labels on icon-only controls; status never by colour alone.
