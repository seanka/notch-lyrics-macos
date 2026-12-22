import SwiftUI

/// The three looks described in PLAN.md, with the typeface choice for Editorial.
nonisolated enum Look: String, CaseIterable, Codable, Identifiable, Sendable {
    case quiet, moulded, editorialRounded, editorialSerif

    var id: Self { self }

    var name: String {
        switch self {
        case .quiet: "Quiet"
        case .moulded: "Moulded"
        case .editorialRounded: "Editorial, rounded"
        case .editorialSerif: "Editorial, serif"
        }
    }

    var summary: String {
        switch self {
        case .quiet: "Plain text, square inner corners, and it only fades."
        case .moulded: "Curved inner corners, so it grows out of the notch, with a soft spring."
        case .editorialRounded: "The moulded shape with a rounded typeface."
        case .editorialSerif: "The moulded shape with a serif typeface."
        }
    }

    var design: Font.Design {
        switch self {
        case .quiet, .moulded: .default
        case .editorialRounded: .rounded
        case .editorialSerif: .serif
        }
    }

    var isMoulded: Bool { self != .quiet }

    /// For measuring text. It has to match `font`.
    var measuringFont: NSFont {
        let base = NSFont.systemFont(ofSize: Self.textSize, weight: .semibold)
        let design: NSFontDescriptor.SystemDesign = switch self {
        case .quiet, .moulded: .default
        case .editorialRounded: .rounded
        case .editorialSerif: .serif
        }
        return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: Self.textSize) } ?? base
    }

    static let textSize: CGFloat = 14
}

/// Where the notch is, read from macOS.
nonisolated struct NotchGeometry: Equatable, Sendable {
    var notch: CGSize
    /// The middle of the notch, in screen coordinates.
    var centre: CGFloat
    var screenTop: CGFloat

    static let oneLineHeight: CGFloat = 28
    static let twoLineHeight: CGFloat = 48
    static let widestShelf: CGFloat = 400
    static let textPadding: CGFloat = 18

    var windowFrame: CGRect {
        let height = notch.height + Self.twoLineHeight
        return CGRect(x: centre - Self.widestShelf / 2, y: screenTop - height, width: Self.widestShelf, height: height)
    }

    @MainActor static func current() -> NotchGeometry? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { continue }
            return NotchGeometry(
                notch: CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top),
                centre: (left.maxX + right.minX) / 2,
                screenTop: screen.frame.maxY
            )
        }
        return nil
    }
}

@Observable
final class ShelfModel {
    var geometry: NotchGeometry
    var look = Look.quiet
    var isOpen = false
    /// Fixed for a whole song, so the shelf does not change size with every line.
    var width = NotchGeometry.widestShelf
    var showsNextLine = true
    private(set) var text = ""
    private(set) var next = ""
    /// Goes up by one per line, so the next line keeps its identity when it becomes the current one.
    private(set) var lineNumber = 0
    private(set) var fadesBetweenLines = true

    init(geometry: NotchGeometry) {
        self.geometry = geometry
    }

    var height: CGFloat { showsNextLine ? NotchGeometry.twoLineHeight : NotchGeometry.oneLineHeight }

    func show(_ text: String, next: String, fading: Bool = true) {
        fadesBetweenLines = fading
        self.text = text
        self.next = next
        // After a jump, neither old line may slide into a new place.
        lineNumber += fading ? 1 : 2
    }

    /// One width for all of `lines`, between the width of the notch and the widest shelf.
    func fitWidth(to lines: [String]) {
        let font = look.measuringFont
        let widest = lines.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        width = min(max(widest.rounded(.up) + 2 * NotchGeometry.textPadding, geometry.notch.width), NotchGeometry.widestShelf)
    }
}

struct ShelfView: View {
    var model: ShelfModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var slides: Bool { model.look.isMoulded && !reduceMotion }
    private var isGrown: Bool { model.isOpen || !slides }

    private var openAndClose: Animation {
        guard slides else { return .easeInOut(duration: 0.18) }
        return model.isOpen ? .spring(response: 0.38, dampingFraction: 0.82) : .easeInOut(duration: 0.28)
    }

    private struct Row: Identifiable {
        var id: Int
        var text: String
        var isNext: Bool
    }

    /// The current line, and the next one if wanted. When lines slide, the next line moves up and becomes
    /// the current one. Otherwise each place gets a new view, which fades in where it is.
    private var rows: [Row] {
        let number = model.lineNumber
        var rows = [Row(id: slides ? number : 2 * number, text: model.text, isNext: false)]
        if model.showsNextLine {
            rows.append(Row(id: slides ? number + 1 : 2 * number + 1, text: model.next, isNext: true))
        }
        return rows
    }

    var body: some View {
        ZStack(alignment: .top) {
            ShelfShape(
                notch: model.geometry.notch,
                width: isGrown ? model.width : model.geometry.notch.width,
                drop: isGrown ? model.height : 0,
                innerRadius: model.look.isMoulded ? 12 : 0
            )
            .fill(.black)

            ZStack(alignment: .top) {
                ForEach(rows) { row in
                    Text(row.text)
                        .font(.system(size: Look.textSize, weight: .semibold, design: model.look.design))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(height: 18)
                        .scaleEffect(row.isNext ? 0.86 : 1)
                        .opacity(row.isNext ? 0.6 : 1)
                        .offset(y: row.isNext ? 19 : 0)
                        .transition(.asymmetric(insertion: .opacity,
                                                removal: slides ? .opacity.combined(with: .offset(y: -8)) : .opacity))
                }
            }
            .animation(model.fadesBetweenLines ? .easeInOut(duration: slides ? 0.24 : 0.18) : nil, value: model.lineNumber)
            .frame(width: model.width - 2 * NotchGeometry.textPadding, height: model.height - 5, alignment: .top)
            .offset(y: model.geometry.notch.height + 5)
            .opacity(model.isOpen ? 1 : 0)
            .animation(.easeOut(duration: model.isOpen ? 0.18 : 0.10).delay(model.isOpen && slides ? 0.12 : 0), value: model.isOpen)
        }
        .frame(width: NotchGeometry.widestShelf, height: model.geometry.windowFrame.height, alignment: .top)
        // A closed moulded shelf has shrunk back into the notch, where black on black cannot be seen.
        .opacity(model.isOpen || slides ? 1 : 0)
        .animation(openAndClose, value: model.isOpen)
        .animation(slides ? .spring(response: 0.45, dampingFraction: 0.9) : nil, value: model.width)
    }
}

/// The outline of the notch with a shelf hanging below it.
nonisolated struct ShelfShape: Shape {
    var notch: CGSize
    var width: CGFloat
    var drop: CGFloat
    /// The curve where the side of the notch turns into the top of the shelf.
    var innerRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(width, AnimatablePair(drop, innerRadius)) }
        set { (width, drop, innerRadius) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    func path(in rect: CGRect) -> Path {
        let half = max(width, notch.width) / 2
        let notchHalf = notch.width / 2
        let drop = max(drop, 0)
        let bottom = notch.height + drop
        let inner = min(innerRadius, half - notchHalf)
        // The real notch has rounded bottom corners of about 9.5 pt. A closed shelf has to stay inside them.
        let opening = min(drop / NotchGeometry.oneLineHeight, 1)
        let corner = 9.5 + (14 - 9.5) * opening

        var path = Path()
        path.move(to: CGPoint(x: -notchHalf, y: 0))
        path.addLine(to: CGPoint(x: notchHalf, y: 0))
        if half > notchHalf {
            // `addArc(tangent1End:)` rounds the corner between two lines, whichever way it turns.
            path.addArc(tangent1End: CGPoint(x: notchHalf, y: notch.height),
                        tangent2End: CGPoint(x: half, y: notch.height), radius: inner)
            path.addLine(to: CGPoint(x: half, y: notch.height))
        }
        path.addArc(tangent1End: CGPoint(x: half, y: bottom), tangent2End: CGPoint(x: -half, y: bottom), radius: corner)
        path.addArc(tangent1End: CGPoint(x: -half, y: bottom), tangent2End: CGPoint(x: -half, y: 0), radius: corner)
        if half > notchHalf {
            path.addLine(to: CGPoint(x: -half, y: notch.height))
            path.addArc(tangent1End: CGPoint(x: -notchHalf, y: notch.height),
                        tangent2End: CGPoint(x: -notchHalf, y: 0), radius: inner)
        }
        path.closeSubpath()
        return path.offsetBy(dx: rect.midX, dy: rect.minY)
    }
}
