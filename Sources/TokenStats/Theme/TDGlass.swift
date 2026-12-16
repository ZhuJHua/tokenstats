import SwiftUI

struct TDGlassContainer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 10) { content }
            } else {
                content
            }
        #else
            content
        #endif
    }
}

extension View {
    private func glassBase<S: InsettableShape>(_ shape: S) -> some View {
        background(TDColor.glass, in: shape)
            .overlay { shape.strokeBorder(TDColor.border).allowsHitTesting(false) }
    }

    func tdGlassSurface<S: InsettableShape>(_ shape: S) -> some View {
        glassBase(shape).background(.regularMaterial, in: shape)
    }

    @ViewBuilder func tdGlass<S: InsettableShape>(_ shape: S, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *) {
                let style: Glass = interactive ? .regular.interactive() : .regular
                glassBase(shape).glassEffect(style, in: shape)
            } else {
                tdGlassSurface(shape)
            }
        #else
            tdGlassSurface(shape)
        #endif
    }
}
