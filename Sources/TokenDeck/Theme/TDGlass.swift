import SwiftUI

extension View {
    /// Native Liquid Glass on macOS 26+ when built with the macOS 26 SDK (Swift 6.2+);
    /// material + specular rim on macOS 14–15 or older toolchains (Xcode 16).
    @ViewBuilder func tdGlass<S: InsettableShape>(in shape: S = Capsule(), interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            modifier(MaterialRim(shape: shape))
        }
        #else
        modifier(MaterialRim(shape: shape))
        #endif
    }

    @ViewBuilder func tdGlassButtonStyle() -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { buttonStyle(.glass) } else { buttonStyle(.bordered) }
        #else
        buttonStyle(.bordered)
        #endif
    }

    @ViewBuilder func tdHiddenWindowToolbarBackground() -> some View {
        if #available(macOS 15.0, *) {
            toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            toolbarBackground(.hidden, for: .windowToolbar)
        }
    }
}

private struct MaterialRim<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    let shape: S
    func body(content: Content) -> some View {
        content.background(.regularMaterial, in: shape).overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(scheme == .dark ? 0.16 : 0.6), TDColor.line],
                    startPoint: .top, endPoint: .bottom), lineWidth: 1 / scale
            )
            .allowsHitTesting(false)
        }.shadow(color: .black.opacity(0.04), radius: 2, y: 1)
    }
}

struct TDGlassContainer<Content: View>: View {
    var spacing: CGFloat? = nil
    @ViewBuilder var content: () -> Content
    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { GlassEffectContainer(spacing: spacing, content: content) } else { content() }
        #else
        content()
        #endif
    }
}
