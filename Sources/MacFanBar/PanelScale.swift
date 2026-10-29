import SwiftUI

// Scale both the rendered controls and their layout footprint. scaleEffect alone
// would leave an oversized popover with empty space around the smaller content.
private struct PanelScale: Layout {
    static let factor: CGFloat = 0.7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: size.width * Self.factor, height: size.height * Self.factor)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified)
    }
}

extension View {
    func popoverScale() -> some View {
        PanelScale {
            self.scaleEffect(PanelScale.factor, anchor: .topLeading)
        }
    }
}
