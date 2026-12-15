import SwiftUI

private struct TDGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                if interactive {
                    base(content).glassEffect(.regular.interactive(), in: shape)
                } else {
                    base(content).glassEffect(.regular, in: shape)
                }
            } else {
                fallback(content)
            }
        #else
            fallback(content)
        #endif
    }

    private func base(_ content: Content) -> some View {
        content.background(TDColor.glass, in: shape)
            .overlay { shape.strokeBorder(TDColor.border).allowsHitTesting(false) }
    }

    private func fallback(_ content: Content) -> some View {
        base(content).background(.regularMaterial, in: shape)
    }
}

extension View {
    func tdGlass<S: InsettableShape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(TDGlass(shape: shape, interactive: interactive))
    }
}
