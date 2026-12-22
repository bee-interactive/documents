import SwiftUI

struct EditorRepresentable: NSViewRepresentable {
    let controller: DocumentController
    let library: Library
    let preferences: Preferences
    @Environment(PopupCenter.self) private var popups

    func makeCoordinator() -> PageEditor {
        PageEditor(controller: controller)
    }

    func makeNSView(context: Context) -> DeskScrollView {
        let editor = context.coordinator
        controller.editor = editor
        let popups = popups
        let controller = controller
        let library = library
        let preferences = preferences
        editor.onContextMenu = { [weak editor] point, target in
            guard let editor else {
                return
            }
            popups.toggle("context", anchor: CGRect(origin: point, size: .zero), edge: .leading) {
                EditorContextMenu(controller: controller, editor: editor, target: target, popups: popups)
            }
        }
        editor.onImport = { FileImport.open($0, in: library) }
        editor.onLetter = { controller.fill(with: $0.letter(sender: preferences.sender)) }
        return editor.scroll
    }

    func updateNSView(_ scroll: DeskScrollView, context: Context) {}

    static func dismantleNSView(_ scroll: DeskScrollView, coordinator: PageEditor) {
        coordinator.commitEditing()
        coordinator.close()
    }
}

struct PagePreview: NSViewRepresentable {
    let controller: DocumentController

    func makeCoordinator() -> PageEditor {
        PageEditor(controller: controller)
    }

    func makeNSView(context: Context) -> DeskScrollView {
        context.coordinator.takesFocus = false
        return context.coordinator.scroll
    }

    func updateNSView(_ scroll: DeskScrollView, context: Context) {}
}
