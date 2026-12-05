---
version: 1
slug: "macos-sources-invariantmac"
primary_target: "macos/Sources/InvariantMac"
related_targets: []
---

# Surface: INVARIANT macOS app shell (all screens)

Mode: Operate. Audience: workspace owners/security admins and members (both first-class, role per workspace from the host). Task: answer held changes, stop and restore publication, author policy, watch decisions/transfers, see what is not configured. Constraints: never fabricate metrics; unavailable modules say "Not configured" / "In development"; EN/FR/SV following macOS; dark-first, light legible; Reduce Motion honoured.

## Direction contract

THESIS: A custody register, not a dashboard. Every governed thing (workspace, device, agent, policy revision, held change) carries a stamped tag and a custody state; every action countersigns a ruled register line. Refuses the KPI-tile grid and the marketing hero.

OWN-WORLD: Blued-steel night surfaces (#0B0E16 ground, #11182A panels, #1A2236 raised), 1px hairline rules, 4–6px radii, no cards-in-cards. One electric cobalt (#3D63FF, sky #B6C4FF on dark) for live/selected only. Stamped tags: tabular SF Mono caps in a 1px outlined chip. Space Grotesk for page titles and entity numbers; SF Pro for UI. State = glyph + rule weight + word, colour last.

STORY: Admin opens, sees what needs a signature now (held changes ranked by expiry), whether the gate is live, and one lever to seal everything. Members see the same register read-only plus their own lines.

FIRST VIEWPORT: Left: 232px sidebar, org/workspace switcher on top, four cabinet sections (Organisation, Security, Observability, Administration), profile + language at foot. Top bar: breadcrumb, search, notifications, Emergency stop lever. Content: Security Overview = header strip of stamped state tags (gate, policy revision, detector, members online) then the "Awaiting signature" register full width, then latest decisions register.

FORM: Custody Register, candidate 6 of 7 grounded list, seed key 55ef634b. Raises: rerank-in-place and lit-until-seen rows (gate board); glyph-not-colour states (exposure record); no card chrome (metro); live overlay on fixed map (orienteering); 1px ruling (centre rail); entity number as headline (catalog sleeve). Signature interaction: signing a held change stamps the row (tag flips to APPROVED/REJECTED) and a new register line slides in at the top.

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
