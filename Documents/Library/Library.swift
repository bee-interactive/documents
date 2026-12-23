import DocCore
import DocStore
import Foundation
import Observation

struct OutputWarning {
    let controller: DocumentController
    let request: OutputRequest
    let count: Int
}

@Observable
final class Library: SyncHost {
    static let seededKey = "seededSamples"
    static let selectionKey = "selectedDocument"
    static let lastSyncKey = "lastSync"

    var documents: [DocumentController] = []
    var selectedID: DocumentID? {
        didSet {
            defaults?.set(selectedID?.uuid.uuidString, forKey: Self.selectionKey)
        }
    }
    @ObservationIgnored var defaults: UserDefaults?
    var query = ""
    var isSidebarVisible = true
    var isTrashExpanded = false
    var searchRequest = 0
    var warning: OutputWarning?
    var history: DocumentController?
    let node: UUID
    @ObservationIgnored let images: ImageLibrary
    @ObservationIgnored let versions: HistoryStore?
    @ObservationIgnored let writer: DocumentWriter?
    @ObservationIgnored var smartTypography: () -> Bool = { true }
    @ObservationIgnored var pending: Set<DocumentID> = []
    @ObservationIgnored var generation = 0
    @ObservationIgnored var saveTask: Task<Void, Never>?
    @ObservationIgnored var saveDelay: Duration = .seconds(1)
    var cloudStatus: CloudStatus = .inactive
    var isOffline = false
    var isSyncing = false
    var notice: String?
    var lastSync: Date? {
        didSet {
            defaults?.set(lastSync, forKey: Self.lastSyncKey)
        }
    }
    @ObservationIgnored var sync: CloudSync?
    @ObservationIgnored var syncPending: Set<DocumentID> = []
    @ObservationIgnored var syncTask: Task<Void, Never>?
    @ObservationIgnored var syncDelay: Duration = .seconds(2)
    @ObservationIgnored var purged: [DocumentID] = []
    @ObservationIgnored var hasCollected = false

    init(documents: [TextDocument], store: DocumentStore? = nil, images: ImageStore? = nil, versions: HistoryStore? = nil, node: UUID = DeviceIdentity.node) {
        self.node = node
        self.versions = versions
        let library = ImageLibrary(store: images)
        self.images = library
        writer = store.map(DocumentWriter.init)
        self.documents = documents.map { DocumentController(document: $0, node: node, images: library) }
        self.documents.forEach(attach)
        selectedID = visible.first?.id
    }

    static func samples(now: Date = Date()) -> [TextDocument] {
        [SampleLetter.make(now: now.addingTimeInterval(-86_400)), TravelDocument.make(now: now)]
    }

    static func load(store: DocumentStore, images: ImageStore? = nil, versions: HistoryStore? = nil, now: Date = Date(), defaults: UserDefaults = .standard, node: UUID = DeviceIdentity.node) -> Library {
        var documents = store.loadAll()
        let retention = TrashRetention.stored(in: defaults).interval
        let expired = documents.filter { TrashPolicy.isExpired($0, now: now, after: retention) }.map(\.id)
        for id in expired {
            try? store.remove(id)
            versions?.remove(id)
        }
        documents.removeAll { expired.contains($0.id) }
        var seeded = false
        if documents.isEmpty, !defaults.bool(forKey: seededKey) {
            documents = samples(now: now)
            documents.forEach { try? store.save($0) }
            defaults.set(true, forKey: seededKey)
            seeded = true
        }
        let library = Library(documents: documents, store: store, images: images, versions: versions, node: node)
        let saved = defaults.string(forKey: selectionKey).flatMap(UUID.init(uuidString:)).map(DocumentID.init)
        if seeded {
            library.selectedID = TravelDocument.id
        } else if let saved, library.visible.contains(where: { $0.id == saved }) {
            library.selectedID = saved
        }
        library.lastSync = defaults.object(forKey: lastSyncKey) as? Date
        library.defaults = defaults
        library.purged = expired
        return library
    }

    var visible: [DocumentController] {
        documents
            .filter { !$0.isTrashed && $0.matches(query) }
            .sorted { $0.modified > $1.modified }
    }

    var trashed: [DocumentController] {
        documents
            .filter(\.isTrashed)
            .sorted { ($0.trashedAt ?? .distantPast) > ($1.trashedAt ?? .distantPast) }
    }

    var selected: DocumentController? {
        documents.first { $0.id == selectedID }
    }

    func attach(_ controller: DocumentController) {
        controller.onChange = { [weak self] changed in
            self?.scheduleSave(changed)
            self?.scheduleSync(changed)
        }
        controller.smartTypography = { [weak self] in
            self?.smartTypography() ?? true
        }
        controller.history = versions.map { HistoryRecorder(store: $0, id: controller.id) }
    }

    func select(_ controller: DocumentController) {
        guard selectedID != controller.id else {
            controller.editor?.focusText()
            return
        }
        selected?.editor?.commitEditing()
        selectedID = controller.id
    }

    @discardableResult
    func create(now: Date = Date()) -> DocumentController {
        selected?.editor?.commitEditing()
        var clock = HybridLogicalClock(node: node)
        return open(TextDocument(created: now, stamp: clock.tick()))
    }

    @discardableResult
    func create(_ template: LetterTemplate, sender: Sender, now: Date = Date()) -> DocumentController {
        selected?.editor?.commitEditing()
        var clock = HybridLogicalClock(node: node)
        let letter = template.letter(sender: sender, date: now)
        let controller = open(TextDocument(created: now, contents: letter.blocks, stamp: clock.tick()))
        if let first = controller.engine.placeholders.first {
            controller.selection = first
        }
        return controller
    }

    @discardableResult
    func open(_ document: TextDocument) -> DocumentController {
        let controller = DocumentController(document: document, node: node, images: images)
        add(controller)
        query = ""
        return controller
    }

    @discardableResult
    func importFile(at url: URL, now: Date = Date()) -> DocumentController? {
        selected?.editor?.commitEditing()
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let imported: ImportedDocument
        do {
            imported = try FileImport.read(url)
        } catch ImportError.empty {
            notice = String(localized: "Fichier vide")
            return nil
        } catch {
            notice = String(localized: "Fichier illisible")
            return nil
        }
        let format = imported.format ?? .a4
        var clock = HybridLogicalClock(node: node)
        let contents = images.adopt(imported, in: format)
        let document = TextDocument(created: now, format: format, font: imported.font ?? .helveticaNeue, contents: contents, stamp: clock.tick())
        if !imported.omissions.isEmpty {
            notice = String(localized: "Non importé : \(imported.omissions.map { String(localized: String.LocalizationValue($0)) }.joined(separator: ", "))")
        }
        return open(document)
    }

    @discardableResult
    func duplicate(_ controller: DocumentController, now: Date = Date()) -> DocumentController {
        controller.editor?.commitEditing()
        var clock = HybridLogicalClock(node: node)
        let title = controller.title.isEmpty ? String(localized: "Sans titre copie") : String(localized: "\(controller.title) copie")
        let copy = DocumentController(document: controller.document.duplicate(title: title, now: now, clock: &clock), node: node, images: images)
        add(copy)
        return copy
    }

    func add(_ controller: DocumentController, selecting: Bool = true) {
        attach(controller)
        documents.append(controller)
        if selecting || selectedID == nil {
            selectedID = controller.id
        }
        scheduleSave(controller)
        scheduleSync(controller)
    }

    func delete(_ controller: DocumentController, now: Date = Date()) {
        let order = visible
        let index = order.firstIndex { $0 === controller }
        controller.trash(at: now)
        guard selectedID == controller.id else {
            return
        }
        let remaining = order.filter { $0 !== controller }
        if let index, !remaining.isEmpty {
            selectedID = remaining[min(index, remaining.count - 1)].id
        } else {
            selectedID = nil
        }
    }

    func restore(_ controller: DocumentController) {
        controller.restore()
        controller.editor?.modelChanged()
        selectedID = controller.id
    }

    func destroy(_ controller: DocumentController) {
        remove(controller)
        versions?.remove(controller.id)
        if selectedID == controller.id {
            selectedID = trashed.first?.id ?? visible.first?.id
        }
        guard let sync else {
            return
        }
        let id = controller.id
        Task {
            await sync.documentsDeleted([id])
        }
    }

    func emptyTrash() {
        let doomed = trashed
        guard !doomed.isEmpty else {
            return
        }
        doomed.forEach(remove)
        doomed.forEach { versions?.remove($0.id) }
        if let selectedID, doomed.contains(where: { $0.id == selectedID }) {
            self.selectedID = visible.first?.id
        }
        guard let sync else {
            return
        }
        let ids = doomed.map(\.id)
        Task {
            await sync.documentsDeleted(ids)
        }
    }

    func remove(_ controller: DocumentController) {
        documents.removeAll { $0 === controller }
        pending.remove(controller.id)
        syncPending.remove(controller.id)
        guard let writer else {
            return
        }
        let id = controller.id
        generation += 1
        let removal = generation
        Task {
            try? await writer.remove(id, generation: removal)
        }
    }

    func toggleSidebar() {
        isSidebarVisible.toggle()
    }

    func focusSearch() {
        isSidebarVisible = true
        searchRequest += 1
    }

    func output(_ request: OutputRequest, of controller: DocumentController, checking: Bool = true) {
        controller.editor?.commitEditing()
        let count = controller.engine.placeholders.count
        guard checking, count > 0 else {
            warning = nil
            DocumentOutput.run(request, for: controller, in: self)
            return
        }
        select(controller)
        warning = OutputWarning(controller: controller, request: request, count: count)
    }

    func completeWarning() {
        let controller = warning?.controller
        warning = nil
        if let controller, let first = controller.engine.placeholders.first {
            controller.select(first)
            controller.editor?.focusText()
        }
    }

    func scheduleSave(_ controller: DocumentController) {
        guard writer != nil else {
            return
        }
        pending.insert(controller.id)
        saveTask?.cancel()
        let delay = saveDelay
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else {
                return
            }
            await self?.flush()
        }
    }

    func flush() async {
        guard let writer else {
            return
        }
        saveTask?.cancel()
        saveTask = nil
        let snapshots = pending.compactMap { id in documents.first { $0.id == id }?.document }
        pending = []
        for snapshot in snapshots {
            generation += 1
            do {
                try await writer.save(snapshot, generation: generation)
            } catch {
                pending.insert(snapshot.id)
                notice = String(localized: "Enregistrement impossible")
            }
        }
    }

    func prepareToQuit() async {
        selected?.editor?.commitEditing()
        for controller in documents {
            if let waiting = controller.waiting {
                controller.absorb(waiting, immediately: true)
            }
        }
        await flush()
        await flushSync(sending: false)
    }

    func connect(_ sync: CloudSync) {
        self.sync = sync
        let purged = purged
        self.purged = []
        Task {
            await sync.start(deleted: purged)
        }
    }

    func scheduleSync(_ controller: DocumentController) {
        guard sync != nil else {
            return
        }
        syncPending.insert(controller.id)
        syncTask?.cancel()
        let delay = syncDelay
        syncTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else {
                return
            }
            await self?.flushSync()
        }
    }

    func flushSync(sending: Bool = true) async {
        syncTask?.cancel()
        syncTask = nil
        guard let sync, !syncPending.isEmpty else {
            return
        }
        let ids = syncPending.sorted()
        syncPending = []
        await sync.documentsChanged(ids, sending: sending)
    }

    func syncNow() async {
        guard let sync, !isSyncing else {
            return
        }
        isSyncing = true
        await flushSync(sending: false)
        await sync.synchronize()
        isSyncing = false
    }

    func resolveAccountChange(_ choice: AccountChoice) {
        guard let sync else {
            return
        }
        Task {
            await sync.resolveAccountChange(choice)
        }
    }

    var usedImages: Set<ImageID> {
        documents.reduce(into: []) { $0.formUnion($1.usedImages) }
    }

    func collectImages(now: Date = Date()) async {
        guard !hasCollected, let store = images.store else {
            return
        }
        hasCollected = true
        let versions = versions
        let remembered = await Task.detached { versions?.images ?? [] }.value
        let unused = store.candidates(besides: usedImages.union(remembered), now: now)
        guard !unused.isEmpty else {
            return
        }
        images.remove(unused)
        await sync?.imagesDeleted(unused)
    }

    var documentIDs: [DocumentID] {
        documents.map(\.id)
    }

    func snapshot(of id: DocumentID) -> TextDocument? {
        documents.first { $0.id == id }?.document
    }

    func images(of ids: [DocumentID]) -> Set<ImageID> {
        documents.filter { ids.contains($0.id) }.reduce(into: []) { $0.formUnion($1.document.images) }
    }

    func imageData(for id: ImageID) -> Data? {
        images.data(for: id)
    }

    func absorb(_ received: [ImageID: Data]) {
        images.receive(received)
    }

    func absorb(_ incoming: [TextDocument]) {
        for remote in incoming {
            if let controller = documents.first(where: { $0.id == remote.id }) {
                if controller.absorb(remote) {
                    scheduleSave(controller)
                }
                continue
            }
            let controller = DocumentController(document: remote, node: node, images: images)
            attach(controller)
            documents.append(controller)
            scheduleSave(controller)
            if selectedID == nil, !controller.isTrashed {
                selectedID = controller.id
            }
        }
    }

    func forget(_ ids: [DocumentID]) {
        for controller in documents where ids.contains(controller.id) {
            remove(controller)
            versions?.remove(controller.id)
        }
        if let selectedID, ids.contains(selectedID) {
            self.selectedID = visible.first?.id
        }
    }

    func removeAllDocuments() {
        documents.forEach(remove)
        versions?.removeAll()
        images.removeAll()
        selectedID = nil
    }

    func cloudStatusChanged(_ status: CloudStatus) {
        cloudStatus = status
    }

    func syncCompleted(at date: Date) {
        lastSync = date
        Task {
            await collectImages()
        }
    }
}
