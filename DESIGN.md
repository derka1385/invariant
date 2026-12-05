---
name: INVARIANT
description: Native macOS custody register for governed workspace changes, decisions and publication.
colors:
  cobalt: "#3D63FF"
  cobalt-light: "#2448DB"
  accent-dark: "#8FA4FF"
  night-ground: "#0B0E16"
  night-panel: "#11182A"
  night-raised: "#182033"
  night-chrome: "#0E1220"
  ink-dark: "#E8EAF0"
  muted-dark: "#8D97AD"
  faint-dark: "#5F6A80"
  rule-dark: "#222A3C"
  rule-strong-dark: "#323C52"
  paper: "#F5F2EA"
  paper-surface: "#FFFCF6"
  paper-raised: "#ECE9E0"
  paper-chrome: "#EDEBE4"
  ink-light: "#101420"
  muted-light: "#555E72"
  faint-light: "#7A8293"
  rule-light: "#D7D9DE"
  rule-strong-light: "#B9BDC7"
  alarm-dark: "#FF6B76"
  alarm-light: "#9C2E39"
  live-dark: "#7FD6AA"
  live-dark-bg: "#14291F"
  live-light: "#176344"
  live-light-bg: "#E7F2E9"
  held-dark: "#F2C27A"
  held-dark-bg: "#2E2414"
  held-light: "#805108"
  held-light-bg: "#F8EBD3"
  sealed-dark: "#FF9AA2"
  sealed-dark-bg: "#33181D"
  sealed-light: "#9C2E39"
  sealed-light-bg: "#F8E7E8"
typography:
  display:
    fontFamily: "Space Grotesk, SF Pro Display, system-ui, sans-serif"
    fontSize: "26px"
    fontWeight: 500
    letterSpacing: "-0.5px"
  headline:
    fontFamily: "Space Grotesk, SF Pro Display, system-ui, sans-serif"
    fontSize: "19px"
    fontWeight: 500
  title:
    fontFamily: "SF Pro Text, system-ui, sans-serif"
    fontSize: "15px"
    fontWeight: 600
  body:
    fontFamily: "SF Pro Text, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 400
  body-strong:
    fontFamily: "SF Pro Text, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 500
  small:
    fontFamily: "SF Pro Text, system-ui, sans-serif"
    fontSize: "12px"
    fontWeight: 400
  caption:
    fontFamily: "SF Pro Text, system-ui, sans-serif"
    fontSize: "11px"
    fontWeight: 400
  label:
    fontFamily: "SF Pro Text, system-ui, sans-serif"
    fontSize: "10.5px"
    fontWeight: 600
    letterSpacing: "0.8px"
  mono:
    fontFamily: "SF Mono, ui-monospace, monospace"
    fontSize: "12px"
    fontWeight: 400
  tag:
    fontFamily: "SF Mono, ui-monospace, monospace"
    fontSize: "10px"
    fontWeight: 600
    letterSpacing: "0.5px"
rounded:
  stamp: "3px"
  lever: "5px"
  panel: "6px"
spacing:
  xs: "4px"
  s: "8px"
  m: "12px"
  l: "16px"
  xl: "24px"
  xxl: "32px"
components:
  tag:
    textColor: "{colors.ink-dark}"
    typography: "{typography.tag}"
    rounded: "{rounded.stamp}"
    padding: "3px 6px"
  tag-filled:
    backgroundColor: "{colors.cobalt}"
    textColor: "{colors.night-ground}"
    typography: "{typography.tag}"
    rounded: "{rounded.stamp}"
    padding: "3px 6px"
  button-primary:
    backgroundColor: "{colors.cobalt}"
    textColor: "#FFFFFF"
    typography: "{typography.small}"
    rounded: "{rounded.lever}"
  register:
    backgroundColor: "{colors.night-panel}"
    rounded: "{rounded.panel}"
  register-header:
    backgroundColor: "{colors.night-raised}"
    textColor: "{colors.muted-dark}"
    typography: "{typography.label}"
    padding: "0 12px"
    height: "32px"
  register-line:
    textColor: "{colors.ink-dark}"
    typography: "{typography.mono}"
    padding: "9px 12px"
  fact-strip-cell:
    backgroundColor: "{colors.night-panel}"
    textColor: "{colors.ink-dark}"
    typography: "{typography.small}"
    padding: "12px 14px"
  module-status:
    textColor: "{colors.ink-dark}"
    typography: "{typography.headline}"
    rounded: "{rounded.panel}"
    padding: "24px"
  emergency-lever:
    textColor: "{colors.alarm-dark}"
    typography: "{typography.small}"
    rounded: "{rounded.lever}"
    padding: "0 10px"
    height: "24px"
  emergency-lever-engaged:
    backgroundColor: "{colors.alarm-dark}"
    textColor: "#FFFFFF"
    rounded: "{rounded.lever}"
    height: "24px"
---

# Design System: INVARIANT

## Overview

**Creative North Star: "The Custody Register"**

INVARIANT is a register, not a dashboard. Every governed thing (workspace, device, agent, policy revision, held change) is a ruled line with a stamped tag and a custody state, and every action countersigns a line. The window is a native macOS split view: a cabinet of sections on the left, the open register on the right, with Emergency stop always in the toolbar. Density is that of a professional ledger: 13px body, 9 to 10px vertical line padding, 1px rules between lines, no decoration between the reader and the record.

The world is blued-steel night by default. Surfaces step up in small tonal increments (ground, chrome, panel, raised) and are separated by hairline rules, never by shadow. One electric cobalt marks what is selected or live right now; everything else is ink, muted ink and rule. State is read by glyph and word first, colour last, so the register survives colour-blindness, the light appearance and three languages (EN/FR/SV, all strings through `tr()`).

The system refuses the KPI-tile grid and the marketing hero. Modules that do not exist yet or are not connected say so plainly in a dashed panel; they never show simulated data.

**Key Characteristics:**
- Dark-first; light uses the brand paper ground.
- Ruled registers are the one container; 1px rules, 4 to 6px radii.
- Cobalt only for selection and live, in-flight state.
- Stamped mono-caps tags for rules, entity numbers and custody.
- Glyph + word states; colour is the last signal.
- Honest absence: "Not configured" and "In development" panels, never fake data.
- Motion is short and functional; Reduce Motion falls back to opacity.

## Colors

A blued-steel night palette with one electric cobalt, a paper light mode, and three muted custody hues that never carry meaning alone.

### Primary
- **Electric Cobalt** (cobalt, cobalt-light in light mode): fills for selection and live, in-flight state only: the primary Approve and module action buttons, filled tags, the lit-until-seen wash on unread register lines (9% opacity), the selected Audit line (8%) and open workspace line (7%), the arrival band on the overview (10%).
- **Sky Accent** (accent-dark, cobalt-light in light mode): the contrast-safe cobalt for text and icons on the ground: links, the `info` custody glyph, hover wash on selectable rows (6%, 12% pressed), the selected node in topology.

### Neutral
- **Night Ground** (night-ground / paper): window canvas. Also the fixed `hero` colour behind the launch mark and the workspace-switcher mark tile.
- **Night Chrome** (night-chrome / paper-chrome): sidebar layer, one step cooler than the ground.
- **Night Panel** (night-panel / paper-surface): register bodies, fact strip, popovers, toasts.
- **Night Raised** (night-raised / paper-raised): register caption rows (at 55%), skeleton bars, the avatar disc.
- **Ink, Muted, Faint** (ink-*, muted-*, faint-*): primary text; secondary text, sidebar glyphs and register captions; entity numbers, scope marks and chevrons.
- **Rule, Rule Strong** (rule-*, rule-strong-*): 1px hairlines between lines and around panels; tag outlines, dashed module borders, avatar ring.

### Custody hues
- **Live / Held / Sealed** (live-*, held-*, sealed-*): tints for the custody glyph only (green allow, amber review, red block), with paired background tones reserved for decision status. They tint a glyph next to a word, never a whole row.
- **Alarm** (alarm-dark / alarm-light): the Emergency stop lever and the sealed stop band (92% fill, white text). Nothing else is alarm-coloured.

### Named Rules
**The One Cobalt Rule.** Cobalt means "selected" or "live, happening now". It is never decoration, never a section colour, never on idle chrome. Sidebar glyphs are muted at rest and only turn white on the selected row.

**The Colour-Last Rule.** No state is expressed by colour alone. Every custody colour sits on a glyph that is paired with a word.

**The Paper Rule.** Dark is the default appearance (`invariant.appearance = dark`). Light mode keeps the brand paper (#F5F2EA) as its ground, not system white.

## Typography

**Display Font:** Space Grotesk (bundled, SIL OFL; SF Pro fallback)
**Body Font:** SF Pro (system)
**Label/Mono Font:** SF Mono (system monospaced)

**Character:** A geometric grotesk used sparingly for the page's one headline and entity numbers, against the native system face for everything operated. Mono carries anything that is a machine fact: paths, rule ids, diffs, stamps.

### Hierarchy
- **Display** (500, 26px, -0.5 tracking): page titles in PageHeader. A leading entity number may sit beside it in Display 400, faint, tabular digits.
- **Headline** (500, 19px, Space Grotesk): the title of a ModuleStatus panel only.
- **Title** (600, 15px): popover and sheet titles.
- **Body** (400 / 500, 13px): page subtitles, panel copy. Module explanations cap at 520pt line width.
- **Small** (400 / 500, 12px): register second lines, fact values, notices, FactRow labels.
- **Caption** (400, 11px): times, scope marks, switcher and footer captions; times use monospaced digits.
- **Label** (600, 10.5px, 0.8 tracking, uppercase): register captions and fact-strip cell labels.
- **Mono** (400, 12px; diffs 11px): file paths, rule ids, workspace roots.
- **Tag** (600 mono, 10px, 0.5 tracking, uppercase): stamped tags.

### Named Rules
**The One Headline Rule.** Space Grotesk appears only in page titles, entity numbers, module-status titles and the launch wordmark. Never in body, controls or tables.

**The Machine Fact Rule.** If the value is something a machine would match on (path, rule, hash, diff), it is set in mono.

## Layout

A native `NavigationSplitView`: sidebar 214 to 300pt (ideal 236), detail fills the rest. Main window minimum 900 x 600, default 1320 x 840. The sidebar holds the workspace switcher on top, four sections (Organisation, Security, Observability, Administration), and the profile footer below a 1px rule. The toolbar holds notifications and the Emergency stop lever; search sits in the toolbar and its prompt names what the current page filters.

Content pages stack a PageHeader (bottom 1px rule, 16pt below), then full-width registers. Spacing follows a 4pt base (4, 8, 12, 16, 24, 32): 12pt inside register lines, 16pt between page blocks, 24pt inside module panels. The fact strip is one ruled row of cells (min 150pt) that reflows to an adaptive grid (min 190pt) when the window narrows; text blocks in headers take layout priority over actions so FR and SV titles wrap rather than truncate at minimum width.

## Elevation & Depth

Flat. Depth comes from tonal steps (ground, chrome, panel, raised) and 1px rules. Registers, fact strip, notices and module panels carry no shadow.

### Shadow Vocabulary
- **Floating toast** (`black 35%, radius 18, y 8`): the bottom-trailing toast only, because it floats over content.
- **Launch glow** (`cobalt 55%, radius 22`): around the mark during the launch sequence only.

### Named Rules
**The Rule-Not-Shadow Rule.** Anything resting in the page is separated by a 1px rule or a tonal step. Shadow is for the one thing that floats over content.

## Shapes

Small, quiet corners: 3px on stamped tags and skeleton bars, 5px on the Emergency lever, 6px (`Space.radius`) on every register, fact strip, notice, module panel and topology node. Floating and chrome objects (workspace switcher, toast) use 8px. Borders are always 1px; dashed (3/3) only for unavailable modules. Rules are 1px lines at full panel width. The INVARIANT mark (the split parallelogram) is the only brand geometry and appears in the switcher tile and the launch sequence.

**The No Nesting Rule.** No card inside a card. A register contains ruled lines, not panels. The legacy topology canvas, whose node cards sit on a surface, is a known exception and must not be copied.

## Components

### Buttons
- **Shape:** native macOS bordered controls, small control size inside register lines.
- **Primary:** `borderedProminent` tinted cobalt: Approve, module actions. One per line or panel.
- **Secondary:** `bordered`: Reject, Restore in the stop band (tinted white there).
- **Inline:** `borderless` for Diff toggles and dismiss; `link` for "Review" in toasts.
- **Owner-only:** actions an owner alone may take are disabled for members with a help tooltip explaining why (`.ownerOnly`), never hidden.

### Stamped Tag (signature)
Mono caps in a 1px rule-strong outline, 3px corners, 3 x 6 padding, optional 7pt custody glyph. Used for policy rule ids, linked-change counts, module status and custody. A filled cobalt variant exists for selection. In a held line the tag reads HELD, then Signing…, and flips to APPROVED or REJECTED (scale-in stamp) only after the host has confirmed the answer; a host refusal raises a sealed toast and leaves the line held.

### State Label
Glyph (8pt custody symbol: filled circle live, half circle held, x-square sealed, ring idle, dashed ring unavailable, square info) plus a 12pt medium word. Used in the fact strip and FactRow, where readability wins over a stamp.

### Register (the one container)
Panel background, 6px corners, 1px rule border. Caption row 32pt high on raised at 55%, uppercase label plus a faint count, optional trailing link. Lines below are separated by 1px rules: custody glyph (9pt, 12pt column), mono path over a small muted second line, trailing tags and a monospaced time. Unread lines carry a cobalt wash until seen, then fade over 0.8s. Empty state is a RegisterEmpty line (light glyph, strong title, muted reason and what fills it); loading is three skeleton lines that pulse unless Reduce Motion is on.

### Fact Strip
One ruled row of cells, each an uppercase label over a StateLabel, divided by vertical 1px rules. Not KPI tiles: no big numbers, no charts.

### Module Status
For modules not configured, in development, needing a workspace, owner-only, or offline: a dashed 1px rule-strong outline, 6px corners, 24pt padding, a status tag, a 19pt display title, a body explanation, an optional requirement line with a turn-arrow, and at most one cobalt action. Never simulated data.

### Notice
Inline error or host refusal: custody tint at 8% fill, 35% outline, 6px corners, warning or octagon glyph, selectable 12pt text.

### Navigation
Native sidebar list. Glyphs muted at rest, white on the selected row; counts as native badges (pending approvals, unseen blocks). Workspace switcher is a menu button with the mark on a hero tile.

### Emergency Lever
Toolbar button, 24pt high, 5px corners. At rest: alarm text and octagon on alarm 10% with a 55% outline. Engaged: solid alarm, white "Stopped · Restore" with a lock, and a sealed band slides in across the top of content. Always confirmed by a dialog.

### Motion
Page changes cross-fade with a 6pt lift (0.22s smooth); new register lines slide in from the top on a low-bounce spring (0.4 to 0.45s); stamps scale in (0.35s spring); hover wash is snappy (0.18s). With Reduce Motion every transition becomes opacity or no animation, the launch sequence shortens, and the opening film shows its poster.

## Do's and Don'ts

### Do:
- **Do** put every list in a Register with a 32pt caption row and 1px rules between lines.
- **Do** pair every custody colour with a glyph and a word.
- **Do** set paths, rule ids and diffs in SF Mono; set stamps as uppercase mono tags.
- **Do** keep radii at 3px (tags), 5px (lever) and 6px (panels).
- **Do** show unavailable modules as a dashed ModuleStatus with "Not configured" or "In development".
- **Do** stamp APPROVED/REJECTED only after the host confirms.
- **Do** route every string through `tr()` with EN, FR and SV, and check titles at minimum width in SV.
- **Do** gate every animation on Reduce Motion with an opacity fallback.

### Don't:
- **Don't** use cobalt for anything that is not selected or live right now; keep sidebar glyphs muted.
- **Don't** nest cards inside cards or registers; the topology canvas is a legacy exception.
- **Don't** build KPI tiles, big-number cards or charts of invented metrics.
- **Don't** show sample or simulated data outside the explicitly labelled demonstration workspace.
- **Don't** add shadows to anything resting in the page.
- **Don't** use Space Grotesk below page-title level or in controls.
- **Don't** use system white as the light-mode ground; use the brand paper.
