import AppKit
import CoreText
import SwiftUI

// MARK: - Tokens

/// The custody-register world: blued-steel night surfaces, 1px rules, one electric cobalt for what is live or selected.
/// Light values keep the brand paper so the app stays legible when macOS is in Light mode.
enum Brand {
    /// Window ground.
    static let canvas = adaptive(light: 0xF5F2EA, dark: 0x0B0E16)
    /// Panels, registers, the sidebar's selected row.
    static let surface = adaptive(light: 0xFFFCF6, dark: 0x11182A)
    /// Raised controls and register headers.
    static let raised = adaptive(light: 0xECE9E0, dark: 0x182033)
    /// Sidebar and toolbar layer, one step cooler than the ground.
    static let chrome = adaptive(light: 0xEDEBE4, dark: 0x0E1220)
    static let ink = adaptive(light: 0x101420, dark: 0xE8EAF0)
    static let muted = adaptive(light: 0x555E72, dark: 0x8D97AD)
    static let faint = adaptive(light: 0x7A8293, dark: 0x5F6A80)
    static let rule = adaptive(light: 0xD7D9DE, dark: 0x222A3C)
    static let ruleStrong = adaptive(light: 0xB9BDC7, dark: 0x323C52)
    /// Accent for text and icons (contrast-safe on both grounds).
    static let accent = adaptive(light: 0x2448DB, dark: 0x8FA4FF)
    /// Electric cobalt for fills: selection bars, primary buttons, live pulses.
    static let cobalt = adaptive(light: 0x2448DB, dark: 0x3D63FF)
    static let hero = Color(nsColor: rgb(0x0B0E16))
    static let paper = Color(nsColor: rgb(0xF5F2EA))
    static let alarm = adaptive(light: 0x9C2E39, dark: 0xFF6B76)

    static func status(_ decision: Decision) -> (foreground: Color, background: Color) {
        switch decision {
        case .allow: (adaptive(light: 0x176344, dark: 0x7FD6AA), adaptive(light: 0xE7F2E9, dark: 0x14291F))
        case .review: (adaptive(light: 0x805108, dark: 0xF2C27A), adaptive(light: 0xF8EBD3, dark: 0x2E2414))
        case .block: (adaptive(light: 0x9C2E39, dark: 0xFF9AA2), adaptive(light: 0xF8E7E8, dark: 0x33181D))
        }
    }

    /// The split parallelogram (landing/assets/vector/mark-cobalt.svg), drawn as a template so macOS tints it.
    static let menuBarMark: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let s: CGFloat = 18 / 32
            let mark = NSBezierPath()
            for half in [[(16, 5), (9, 5), (1, 27), (8, 27)], [(24, 5), (31, 5), (23, 27), (16, 27)]] {
                mark.move(to: NSPoint(x: CGFloat(half[0].0) * s, y: CGFloat(half[0].1) * s))
                for point in half.dropFirst() { mark.line(to: NSPoint(x: CGFloat(point.0) * s, y: CGFloat(point.1) * s)) }
            }
            mark.lineWidth = 1.6
            mark.lineJoinStyle = .round
            mark.lineCapStyle = .square
            NSColor.black.setStroke()
            mark.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "INVARIANT"
        return image
    }()

    static let wordmark = asset("wordmark", "png")
    static let cover = asset("seuil", "png")

    /// Space Grotesk (SIL OFL, assets/charte-v2) is the brand face: page titles and entity numbers only.
    static func registerFonts() {
        guard let url = assetURL("SpaceGrotesk", "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    private static func assetURL(_ name: String, _ ext: String) -> URL? {
        let packaged = Bundle.main.resourceURL?
            .appendingPathComponent("InvariantMac_InvariantMac.bundle")
            .appendingPathComponent("BrandAssets")
            .appendingPathComponent(name)
            .appendingPathExtension(ext)
        if let packaged, FileManager.default.fileExists(atPath: packaged.path) { return packaged }
        return Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "BrandAssets")
    }

    private static func asset(_ name: String, _ ext: String) -> NSImage? {
        assetURL(name, ext).flatMap(NSImage.init(contentsOf:))
    }

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            rgb(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
        })
    }

    private nonisolated static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255,
            alpha: 1
        )
    }
}

/// Type scale (ratio ~1.15). Display only for page titles and entity numbers.
enum Typo {
    static func display(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .custom("Space Grotesk", size: size).weight(weight)
    }
    static let title = Font.system(size: 15, weight: .semibold)
    static let body = Font.system(size: 13)
    static let bodyStrong = Font.system(size: 13, weight: .medium)
    static let small = Font.system(size: 12)
    static let caption = Font.system(size: 11)
    static let label = Font.system(size: 10.5, weight: .semibold)
    static let mono = Font.system(size: 12, design: .monospaced)
    static let tag = Font.system(size: 10, weight: .semibold, design: .monospaced)
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let radius: CGFloat = 6
}

// MARK: - Custody states

/// What a governed thing is doing right now. Read by glyph and word first, colour last.
enum Custody {
    case live, held, sealed, idle, unavailable, info

    var symbol: String {
        switch self {
        case .live: "circle.fill"
        case .held: "circle.lefthalf.filled"
        case .sealed: "xmark.square.fill"
        case .idle: "circle"
        case .unavailable: "circle.dashed"
        case .info: "square.fill"
        }
    }

    var tint: Color {
        switch self {
        case .live: Brand.status(.allow).foreground
        case .held: Brand.status(.review).foreground
        case .sealed: Brand.status(.block).foreground
        case .idle, .unavailable: Brand.muted
        case .info: Brand.accent
        }
    }

    init(_ decision: Decision) {
        switch decision {
        case .allow: self = .live
        case .review: self = .held
        case .block: self = .sealed
        }
    }
}

// MARK: - Components

/// A stamped key tag: tabular mono caps in a 1px outline. Used for entity numbers and custody states.
struct Tag: View {
    let text: String
    var state: Custody? = nil
    var filled = false

    var body: some View {
        HStack(spacing: 5) {
            if let state {
                Image(systemName: state.symbol).font(.system(size: 7, weight: .bold)).foregroundStyle(state.tint)
                    .accessibilityHidden(true)
            }
            Text(text.uppercased()).font(Typo.tag).tracking(0.5).lineLimit(1)
        }
        .foregroundStyle(filled ? Brand.canvas : Brand.ink.opacity(0.92))
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(filled ? Brand.cobalt : Color.clear, in: RoundedRectangle(cornerRadius: 3))
        .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(filled ? Color.clear : Brand.ruleStrong) }
        .fixedSize()
    }
}

/// Glyph + word, never colour alone.
struct StateLabel: View {
    let state: Custody
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: state.symbol).font(.system(size: 8, weight: .bold)).foregroundStyle(state.tint)
                .accessibilityHidden(true)
            Text(text).font(Typo.small.weight(.medium)).foregroundStyle(Brand.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Whether a control applies to the whole organisation or to the open workspace.
enum Scope {
    case organisation, workspace(String), device
}

struct ScopeMark: View {
    let scope: Scope

    var body: some View {
        switch scope {
        case .organisation:
            Label(tr("Organisation-wide", "Toute l’organisation", "Hela organisationen"), systemImage: "building.2")
        case let .workspace(name):
            Label(tr("Workspace · \(name)", "Espace · \(name)", "Arbetsyta · \(name)"), systemImage: "square.stack.3d.up")
        case .device:
            Label(tr("This Mac", "Ce Mac", "Den här Macen"), systemImage: "laptopcomputer")
        }
    }
}

/// Page header: optional entity number as the one headline, title, one-line purpose, scope, actions.
struct PageHeader<Actions: View>: View {
    var number: String? = nil
    let title: String
    let subtitle: String
    var scope: Scope? = nil
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .bottom, spacing: Space.l) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let number {
                        Text(number).font(Typo.display(26, .regular)).foregroundStyle(Brand.faint)
                            .monospacedDigit()
                    }
                    Text(title).font(Typo.display(26)).tracking(-0.5).foregroundStyle(Brand.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(subtitle).font(Typo.body).foregroundStyle(Brand.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let scope {
                    ScopeMark(scope: scope).font(Typo.caption.weight(.medium)).foregroundStyle(Brand.faint)
                        .padding(.top, 2)
                }
            }
            .layoutPriority(1)  // the text block claims the width before the actions
            Spacer(minLength: Space.l)
            HStack(spacing: Space.s) { actions }
        }
        .padding(.bottom, Space.l)
        .overlay(alignment: .bottom) { Rectangle().fill(Brand.rule).frame(height: 1) }
    }
}

extension PageHeader where Actions == EmptyView {
    init(number: String? = nil, title: String, subtitle: String, scope: Scope? = nil) {
        self.init(number: number, title: title, subtitle: subtitle, scope: scope) { EmptyView() }
    }
}

/// A ruled register: a caption row, then lines separated by 1px rules. The one container of the system.
struct Register<Content: View, Trailing: View>: View {
    let title: String
    var count: Int? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.s) {
                Text(title.uppercased()).font(Typo.label).tracking(0.8).foregroundStyle(Brand.muted)
                    .accessibilityAddTraits(.isHeader)
                if let count {
                    Text(count, format: .number).font(Typo.label.monospacedDigit()).foregroundStyle(Brand.faint)
                }
                Spacer(minLength: Space.s)
                trailing
            }
            .padding(.horizontal, Space.m).frame(minHeight: 32)
            .background(Brand.raised.opacity(0.55))
            Rectangle().fill(Brand.rule).frame(height: 1)
            content
        }
        .background(Brand.surface, in: RoundedRectangle(cornerRadius: Space.radius))
        .clipShape(RoundedRectangle(cornerRadius: Space.radius))
        .overlay { RoundedRectangle(cornerRadius: Space.radius).strokeBorder(Brand.rule).allowsHitTesting(false) }
    }
}

extension Register where Trailing == EmptyView {
    init(title: String, count: Int? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, count: count, trailing: { EmptyView() }, content: content)
    }
}

/// 1px rule between register lines.
struct Rule: View {
    var body: some View { Rectangle().fill(Brand.rule).frame(height: 1) }
}

/// A short line inside a register when there is nothing to list: says why and what makes it fill.
struct RegisterEmpty: View {
    let title: String
    let detail: String
    var symbol = "tray"

    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: symbol).font(.system(size: 14, weight: .light)).foregroundStyle(Brand.faint)
                .frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Typo.bodyStrong).foregroundStyle(Brand.ink)
                Text(detail).font(Typo.small).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Space.m)
    }
}

/// Skeleton lines while the host answers.
struct RegisterLoading: View {
    var lines = 3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<lines, id: \.self) { index in
                HStack(spacing: Space.m) {
                    RoundedRectangle(cornerRadius: 2).fill(Brand.raised).frame(width: 10, height: 10)
                    RoundedRectangle(cornerRadius: 2).fill(Brand.raised).frame(width: CGFloat(180 + index * 40), height: 9)
                    Spacer()
                    RoundedRectangle(cornerRadius: 2).fill(Brand.raised).frame(width: 60, height: 9)
                }
                .padding(.horizontal, Space.m).frame(height: 40)
                if index < lines - 1 { Rule() }
            }
        }
        .opacity(dim ? 0.45 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever()) { dim = true }
        }
        .accessibilityLabel(tr("Loading", "Chargement", "Läser in"))
    }
}

/// A module the product does not have yet, or that nothing is connected to. Never simulates data.
struct ModuleStatus: View {
    enum Kind { case notConfigured, inDevelopment, needsWorkspace, ownerOnly, offline }

    let kind: Kind
    let title: String
    let detail: String
    var requirement: String? = nil
    var action: (title: String, run: () -> Void)? = nil

    private var tag: (String, Custody) {
        switch kind {
        case .notConfigured: (tr("Not configured", "Non configuré", "Ej konfigurerad"), .unavailable)
        case .inDevelopment: (tr("In development", "En développement", "Under utveckling"), .unavailable)
        case .needsWorkspace: (tr("No workspace open", "Aucun espace ouvert", "Ingen arbetsyta öppen"), .idle)
        case .ownerOnly: (tr("Owner role required", "Rôle responsable requis", "Ägarroll krävs"), .idle)
        case .offline: (tr("Host offline", "Hôte hors ligne", "Värden offline"), .held)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Tag(text: tag.0, state: tag.1)
            Text(title).font(Typo.display(19)).foregroundStyle(Brand.ink)
            Text(detail).font(Typo.body).foregroundStyle(Brand.muted)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 520, alignment: .leading)
            if let requirement {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.turn.down.right").foregroundStyle(Brand.faint).accessibilityHidden(true)
                    Text(requirement).font(Typo.small).foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                .frame(maxWidth: 520, alignment: .leading)
            }
            if let action {
                Button(action.title, action: action.run).buttonStyle(.borderedProminent).tint(Brand.cobalt)
                    .padding(.top, 4)
            }
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: Space.radius)
                .strokeBorder(Brand.ruleStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .allowsHitTesting(false)
        }
    }
}

/// Inline notice for errors and host refusals; says the problem and keeps the text selectable.
struct Notice: View {
    let text: String
    var state: Custody = .held

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: state == .sealed ? "exclamationmark.octagon" : "exclamationmark.triangle")
                .foregroundStyle(state.tint).accessibilityHidden(true)
            Text(text).font(Typo.small).foregroundStyle(Brand.ink).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.m).padding(.vertical, 9)
        .background(state.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: Space.radius))
        .overlay { RoundedRectangle(cornerRadius: Space.radius).strokeBorder(state.tint.opacity(0.35)) }
    }
}

/// Label/value pairs in a ruled column: the register's detail grammar.
struct FactRow: View {
    let label: String
    let value: String
    var state: Custody? = nil
    var mono = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.m) {
            Text(label).font(Typo.small).foregroundStyle(Brand.muted).frame(width: 150, alignment: .leading)
            if let state {
                StateLabel(state: state, text: value)
            } else {
                Text(value).font(mono ? Typo.mono : Typo.small.weight(.medium)).foregroundStyle(Brand.ink)
                    .textSelection(.enabled).lineLimit(2).truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.m).frame(minHeight: 34)
        .accessibilityElement(children: .combine)
    }
}

/// Explains why an action is disabled for this role.
extension View {
    func ownerOnly(_ isOwner: Bool) -> some View {
        disabled(!isOwner)
            .help(isOwner ? "" : tr("Only the workspace owner can do this.",
                                    "Seul le responsable de l’espace peut le faire.",
                                    "Endast arbetsytans ägare kan göra detta."))
    }
}
