import SwiftUI
import Photos
import CoreImage

/// Contador thread-safe para descartar renders obsoletos.
final class RenderGeneration: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func next() -> Int {
        lock.lock(); defer { lock.unlock() }
        value += 1
        return value
    }

    var current: Int {
        lock.lock(); defer { lock.unlock() }
        return value
    }
}

@MainActor
final class EditorModel: ObservableObject {
    let engine = RenderEngine()

    @Published var state = EditState() {
        didSet {
            if !isApplyingPreset { activePresetID = nil }
            scheduleRender()
        }
    }
    @Published var preview: UIImage?
    @Published var before: UIImage?
    @Published var hasPhoto = false
    @Published var isBusy = false
    @Published var isRAWPhoto = false
    @Published var showBefore = false
    @Published var toast: String?

    // Presets
    @Published var activePresetID: String?
    @Published var presetIntensity = 1.0

    // Máscaras
    @Published var selectedMaskID: UUID?
    @Published var showMaskOverlay = true
    @Published var editingMasks = false
    @Published var brushMode = false
    @Published var erasing = false

    private var source: PhotoSource?
    private var previewImage: CIImage?
    private(set) var analysis: PhotoAnalysis = .fallback
    private var presetBase: EditState?
    private var isApplyingPreset = false

    private var undoStack: [EditState] = []
    private var redoStack: [EditState] = []
    private var editActive = false

    private let renderQueue = DispatchQueue(label: "astroedit.render", qos: .userInitiated)
    private let generation = RenderGeneration()

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    static let rawExtensions: Set<String> = ["dng", "cr2", "cr3", "nef", "nrw", "arw", "raf", "orf", "rw2", "pef", "srw", "raw"]

    // MARK: Abrir foto

    func load(data: Data, isRAW: Bool) async {
        isBusy = true
        defer { isBusy = false }
        let src = PhotoSource(data: data, isRAW: isRAW)
        let engine = self.engine
        let result = await Task.detached(priority: .userInitiated) { () -> (UncheckedBox<CIImage>, UncheckedBox<CGImage?>, PhotoAnalysis)? in
            guard let img = src.image(maxDimension: 1800) else { return nil }
            let ana = ImageAnalysis.analyze(img, context: engine.context)
            let cg = engine.cgImage(from: img)
            return (UncheckedBox(value: img), UncheckedBox(value: cg), ana)
        }.value
        guard let result else {
            toast = "Não foi possível abrir esta imagem."
            return
        }
        engine.resetPhoto()
        source = src
        previewImage = result.0.value
        analysis = result.2
        isRAWPhoto = isRAW
        presetBase = nil
        undoStack.removeAll()
        redoStack.removeAll()
        selectedMaskID = nil
        brushMode = false
        before = result.1.value.map { UIImage(cgImage: $0) }
        isApplyingPreset = true
        state = EditState()
        isApplyingPreset = false
        activePresetID = nil
        hasPhoto = true
        scheduleRender()
    }

    func closePhoto() {
        hasPhoto = false
        preview = nil
        before = nil
        previewImage = nil
        source = nil
    }

    // MARK: Render

    func scheduleRender() {
        guard let src = previewImage else { return }
        let gen = generation.next()
        let generation = self.generation
        let st = state
        let overlay: UUID? = (editingMasks && showMaskOverlay) ? selectedMaskID : nil
        let engine = self.engine
        let box = UncheckedBox(value: src)
        renderQueue.async { [weak self] in
            if generation.current != gen { return }
            let out = engine.render(state: st, source: box.value, overlayMaskID: overlay)
            guard let cg = engine.cgImage(from: out) else { return }
            let cgBox = UncheckedBox(value: cg)
            Task { @MainActor in
                if generation.current == gen {
                    self?.preview = UIImage(cgImage: cgBox.value)
                }
            }
        }
    }

    // MARK: Undo / Redo

    func beginEdit() {
        if !editActive {
            pushUndo()
            editActive = true
        }
    }

    func endEdit() { editActive = false }

    func pushUndo() {
        undoStack.append(state)
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(state)
        state = prev
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(state)
        state = next
    }

    func resetAll() {
        pushUndo()
        presetBase = nil
        state = EditState()
        selectedMaskID = nil
    }

    // MARK: Presets

    func applyPreset(_ p: Preset) {
        pushUndo()
        let base = p.build(analysis)
        presetBase = base
        presetIntensity = 1
        isApplyingPreset = true
        state = base
        isApplyingPreset = false
        activePresetID = p.id
        selectedMaskID = nil
        if base.masks.contains(where: { $0.kind == .subject }) { ensureSubjectMatte() }
    }

    func setPresetIntensity(_ k: Double) {
        guard let base = presetBase, let id = activePresetID else { return }
        presetIntensity = k
        isApplyingPreset = true
        state = base.scaled(k)
        isApplyingPreset = false
        activePresetID = id
    }

    // MARK: Máscaras

    func addMask(_ kind: MaskKind) {
        pushUndo()
        let a = analysis
        var m = MaskLayer(name: kind.title, kind: kind)
        switch kind {
        case .sky:
            m = .sky(a, Adjustments())
        case .milkyWay:
            m = .milkyWay(a, Adjustments())
        case .linear:
            m.p0 = CGPoint(x: 0.5, y: max(0.02, a.horizon - 0.25))
            m.p1 = CGPoint(x: 0.5, y: a.horizon)
        case .radial:
            m.center = CGPoint(x: 0.5, y: 0.4)
        case .luminance:
            m.name = "Luminância"
        case .brush:
            m.name = "Pincel"
            brushMode = true
        case .subject:
            ensureSubjectMatte()
        }
        state.masks.append(m)
        selectedMaskID = m.id
        showMaskOverlay = true
    }

    func deleteMask(_ id: UUID) {
        pushUndo()
        state.masks.removeAll { $0.id == id }
        if selectedMaskID == id { selectedMaskID = state.masks.last?.id }
        brushMode = false
    }

    func maskBinding(_ id: UUID) -> Binding<MaskLayer>? {
        guard state.masks.contains(where: { $0.id == id }) else { return nil }
        return Binding<MaskLayer>(
            get: {
                MainActor.assumeIsolated {
                    self.state.masks.first(where: { $0.id == id }) ?? MaskLayer(name: "", kind: .linear)
                }
            },
            set: { newValue in
                MainActor.assumeIsolated {
                    if let i = self.state.masks.firstIndex(where: { $0.id == id }) {
                        self.state.masks[i] = newValue
                    }
                }
            })
    }

    func ensureSubjectMatte() {
        guard let src = previewImage, !engine.hasSubjectMatte else { return }
        let engine = self.engine
        let box = UncheckedBox(value: src)
        Task { [weak self] in
            await Task.detached(priority: .userInitiated) {
                engine.computeSubjectMatte(for: box.value)
            }.value
            self?.scheduleRender()
        }
    }

    // Pincel
    func beginStroke(at p: CGPoint) {
        guard let id = selectedMaskID, let i = state.masks.firstIndex(where: { $0.id == id }) else { return }
        beginEdit()
        let size = state.masks[i].brushSize
        state.masks[i].strokes.append(BrushStroke(points: [p], size: size, erase: erasing))
    }

    func extendStroke(to p: CGPoint) {
        guard let id = selectedMaskID, let i = state.masks.firstIndex(where: { $0.id == id }),
              !state.masks[i].strokes.isEmpty else { return }
        let last = state.masks[i].strokes.count - 1
        state.masks[i].strokes[last].points.append(p)
    }

    // MARK: Exportar

    func exportToPhotos() async {
        guard let src = source else { return }
        isBusy = true
        defer { isBusy = false }
        let st = state
        let engine = self.engine
        let data: Data? = await Task.detached(priority: .userInitiated) { () -> Data? in
            guard let full = src.image(maxDimension: nil) else { return nil }
            let out = engine.render(state: st, source: full, overlayMaskID: nil)
            return engine.jpegData(from: out)
        }.value
        guard let data else {
            toast = "Falha ao renderizar a foto."
            return
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            toast = "Permita o acesso à Fototeca em Ajustes para salvar."
            return
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, data: data, options: nil)
            }
            toast = "Salva na Fototeca ✓"
        } catch {
            toast = "Não foi possível salvar: \(error.localizedDescription)"
        }
    }
}
