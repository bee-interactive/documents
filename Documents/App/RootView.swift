import DocCore
import SwiftUI

struct RootView: View {
    let library: Library
    let preferences: Preferences
    @State private var popups: PopupCenter
    @State private var window = WindowBox()
    @State private var blank = Library(documents: [], node: UUID())
    @State private var blankController = DocumentController(document: TextDocument(), node: UUID())

    init(library: Library, preferences: Preferences, popups: PopupCenter = PopupCenter()) {
        self.library = library
        self.preferences = preferences
        _popups = State(initialValue: popups)
    }

    var body: some View {
        let presenting = preferences.showsOnboarding
        let shown = presenting ? blank : library
        HStack(spacing: 0) {
            if shown.isSidebarVisible {
                SidebarView(library: shown)
            }
            if presenting {
                VStack(spacing: 0) {
                    ToolbarView(library: blank, controller: blankController)
                    BlankDesk()
                }
            } else {
                WorkspaceView(library: library, controller: library.selected, preferences: preferences)
            }
        }
        .blur(radius: presenting ? 9 : 0)
        .allowsHitTesting(!presenting)
        .background(Color(Palette.windowBackground))
        .overlay {
            HistoryLayer(library: library)
        }
        .overlay {
            OutputWarningLayer(library: library)
        }
        .overlay(alignment: .top) {
            NoticeBanner(library: library)
        }
        .dropDestination(for: URL.self) { urls, _ in
            FileImport.open(urls, in: library)
        }
        .overlay {
            PopupLayer(center: popups)
        }
        .overlay {
            OnboardingLayer(preferences: preferences) {
                preferences.finishOnboarding()
                library.selected?.editor?.focusText()
            }
        }
        .coordinateSpace(.named(PopupCenter.space))
        .ignoresSafeArea()
        .focusEffectDisabled()
        .environment(popups)
        .environment(window)
        .background(WindowChrome(box: window))
        .onChange(of: library.selectedID) {
            popups.dismiss()
        }
    }
}

struct WorkspaceView: View {
    let library: Library
    let controller: DocumentController?
    let preferences: Preferences
    @Environment(PopupCenter.self) private var popups

    var body: some View {
        VStack(spacing: 0) {
            ToolbarView(library: library, controller: controller)
            if let controller {
                if controller.search.isShown {
                    FindBar(controller: controller)
                        .id(controller.id)
                }
                EditorRepresentable(controller: controller, library: library, preferences: preferences)
                    .id(controller.id)
                    .overlay(alignment: .bottomTrailing) {
                        StatusPill(controller: controller)
                    }
                    .clipped()
                    .onChange(of: controller.linkRequest) {
                        openLink(controller)
                    }
            } else {
                Color(Palette.deskBackground)
            }
        }
    }

    func openLink(_ controller: DocumentController) {
        guard !controller.isTrashed, controller.activeBlock.isObject == false, let anchor = controller.editor?.selectionFrame() else {
            return
        }
        popups.toggle("link", anchor: anchor, edge: .leading) {
            LinkPanel(controller: controller, popups: popups)
        }
    }
}

struct BlankDesk: View {
    var body: some View {
        GeometryReader { proxy in
            let page = PageFormat.a4.size
            let scale = DeskScrollView.fittingZoom(page: page.width + PageEditor.gap * 2, available: proxy.size.width)
            Rectangle()
                .fill(Color(Palette.pageBackground))
                .overlay(Rectangle().strokeBorder(Color(Palette.pageBorder)))
                .frame(width: page.width * scale, height: page.height * scale)
                .position(x: proxy.size.width / 2, y: (PageEditor.gap + page.height / 2) * scale)
        }
        .background(Color(Palette.deskBackground))
        .clipped()
    }
}
