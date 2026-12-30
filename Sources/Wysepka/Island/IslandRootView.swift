import SwiftUI
import WysepkaCore

struct IslandRootView: View {
    @ObservedObject var model: IslandModel

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            island
            bubble
        }
        .frame(
            width: IslandLayout.canvas.width, height: IslandLayout.canvas.height, alignment: .top)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .environment(\.locale, Language.locale)
    }

    private var island: some View {
        let size = model.size
        let outline = currentOutline
        return ZStack(alignment: .top) {
            outline.fill(.black)
            content
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(outline)
        .shadow(color: .black.opacity(isExpanded ? 0.45 : 0), radius: 18, y: 8)
        .padding(.top, model.notch.topInset)
        .opacity(model.isVisible ? 1 : 0)
    }

    @ViewBuilder private var content: some View {
        switch model.mode {
        case .idle:
            EmptyView()
        case .live(let activity):
            LiveView(model: model, activity: activity)
                .id(activity)
                .transition(.surface)
        case .banner(let banner):
            BannerView(notch: model.notch, banner: banner)
                .id(banner.kind)
                .transition(.surface)
        case .expanded(let page):
            ExpandedView(model: model, page: page)
                .transition(.surface)
        }
    }

    @ViewBuilder private var bubble: some View {
        if let activity = model.state.bubble {
            let diameter = IslandLayout.bubbleDiameter(notch: model.notch)
            let offset = Double(model.size.width) / 2 + IslandLayout.bubbleGap + diameter / 2
            ActivityGlyph(model: model, activity: activity, size: diameter - 10)
                .frame(width: diameter, height: diameter)
                .background(.black, in: Circle())
                .padding(.top, model.notch.topInset + 2)
                .offset(x: offset)
                .transition(.scale(scale: 0.2).combined(with: .opacity))
        }
    }

    private var isExpanded: Bool { model.state.isExpanded }

    private var currentOutline: IslandShape {
        let hasNotch = model.notch.hasNotch
        switch model.mode {
        case .expanded: return IslandShape(top: hasNotch ? -10 : 28, bottom: 28)
        case .banner(let banner) where IslandLayout.dropHeight(for: banner) > 0:
            return IslandShape(top: hasNotch ? -7 : 20, bottom: 18)
        case .idle where hasNotch && !model.isHovering:
            // Exactly the notch itself, so nothing may stick out.
            return IslandShape(top: 0, bottom: 9)
        default:
            return IslandShape(top: hasNotch ? -6 : 100, bottom: hasNotch ? 11 : 100)
        }
    }
}

/// Content comes up as if from under water.
private struct Surfacing: ViewModifier {
    let hidden: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(hidden ? 0.88 : 1, anchor: .top)
            .blur(radius: hidden ? 10 : 0)
            .opacity(hidden ? 0 : 1)
    }
}

extension AnyTransition {
    static let surface = AnyTransition.modifier(
        active: Surfacing(hidden: true), identity: Surfacing(hidden: false))
}
