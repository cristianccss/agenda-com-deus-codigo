import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var model = EditorModel()
    @State private var pickerItem: PhotosPickerItem?
    @State private var showImporter = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.hasPhoto {
                EditorView(model: model, pickerItem: $pickerItem, showImporter: $showImporter)
            } else {
                WelcomeView(pickerItem: $pickerItem, showImporter: $showImporter)
            }
            if model.isBusy {
                Color.black.opacity(0.45).ignoresSafeArea()
                ProgressView().controlSize(.large).tint(.white)
            }
            if let t = model.toast {
                VStack {
                    Spacer()
                    Text(t)
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.ultraThickMaterial, in: Capsule())
                        .padding(.bottom, 110)
                }
                .transition(.opacity)
                .task(id: t) {
                    try? await Task.sleep(nanoseconds: 2_600_000_000)
                    model.toast = nil
                }
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.2), value: model.toast)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let isRaw = item.supportedContentTypes.contains { $0.conforms(to: .rawImage) }
                    await model.load(data: data, isRAW: isRaw)
                } else {
                    model.toast = "Não foi possível carregar a foto."
                }
                pickerItem = nil
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                model.toast = "Não foi possível ler o arquivo."
                return
            }
            let type = UTType(filenameExtension: url.pathExtension)
            let isRaw = (type?.conforms(to: .rawImage) ?? false)
                || EditorModel.rawExtensions.contains(url.pathExtension.lowercased())
            Task { await model.load(data: data, isRAW: isRaw) }
        }
    }
}

// MARK: - Boas-vindas

struct WelcomeView: View {
    @Binding var pickerItem: PhotosPickerItem?
    @Binding var showImporter: Bool

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 54)).foregroundStyle(Theme.gold)
            Text("AstroEdit").font(.system(size: 34, weight: .bold, design: .serif))
            Text("Via Láctea · Golden hour · Pôr e nascer do sol · Lua")
                .font(.system(size: 13)).foregroundStyle(.gray).multilineTextAlignment(.center)
            Spacer()
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Escolher da Fototeca", systemImage: "photo.on.rectangle")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Theme.gold, in: RoundedRectangle(cornerRadius: 14))
                    .foregroundStyle(.black)
            }
            Button { showImporter = true } label: {
                Label("Importar arquivo (RAW / JPEG)", systemImage: "folder")
                    .font(.system(size: 15, weight: .medium))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            Text("Aceita JPEG, HEIC, PNG e RAW (DNG/ProRAW e formatos suportados pelo iOS).")
                .font(.system(size: 11)).foregroundStyle(.gray).multilineTextAlignment(.center)
                .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Editor

enum PanelTab: String, CaseIterable, Identifiable {
    case presets = "Presets", light = "Luz", color = "Cor", curves = "Curvas", masks = "Máscaras"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .presets: return "wand.and.stars"
        case .light: return "sun.max"
        case .color: return "paintpalette"
        case .curves: return "chart.line.uptrend.xyaxis"
        case .masks: return "circle.dashed.inset.filled"
        }
    }
}

struct EditorView: View {
    @ObservedObject var model: EditorModel
    @Binding var pickerItem: PhotosPickerItem?
    @Binding var showImporter: Bool
    @State private var tab: PanelTab = .presets

    var body: some View {
        VStack(spacing: 0) {
            topBar
            PreviewArea(model: model)
            VStack(spacing: 0) {
                ScrollView {
                    panel
                        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
                }
                .frame(height: 300)
                HStack(spacing: 0) {
                    ForEach(PanelTab.allCases) { t in
                        TabButton(title: t.rawValue, symbol: t.symbol, selected: tab == t) {
                            tab = t
                            model.editingMasks = (t == .masks)
                            if t != .masks { model.brushMode = false }
                            model.scheduleRender()
                        }
                    }
                }
                .padding(.bottom, 2)
            }
            .background(Theme.panel)
        }
    }

    private var topBar: some View {
        HStack(spacing: 18) {
            Button { model.closePhoto() } label: { Image(systemName: "xmark") }
            if model.isRAWPhoto {
                Text("RAW").font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Theme.gold, in: Capsule()).foregroundStyle(.black)
            }
            Spacer()
            Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!model.canUndo)
            Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!model.canRedo)
            Image(systemName: "eye")
                .foregroundStyle(model.showBefore ? Theme.gold : .white)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in model.showBefore = true }
                        .onEnded { _ in model.showBefore = false }
                )
            Spacer()
            Button { Task { await model.exportToPhotos() } } label: {
                Text("Salvar").font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(Theme.gold, in: Capsule()).foregroundStyle(.black)
            }
        }
        .font(.system(size: 17))
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    @ViewBuilder private var panel: some View {
        switch tab {
        case .presets: PresetsPanel(model: model)
        case .light: LightPanel(model: model, adj: $model.state.global)
        case .color: ColorPanel(model: model, adj: $model.state.global)
        case .curves: CurvesPanel(model: model, adj: $model.state.global)
        case .masks: MasksPanel(model: model)
        }
    }
}

// MARK: - Prévia

struct PreviewArea: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        GeometryReader { geo in
            let img = model.showBefore ? (model.before ?? model.preview) : model.preview
            ZStack {
                if let img {
                    let rect = fit(img.size, in: geo.size)
                    Image(uiImage: img)
                        .resizable()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    MaskHandlesView(model: model, size: rect.size)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    if model.showBefore {
                        Text("ANTES")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.black.opacity(0.6), in: Capsule())
                            .position(x: geo.size.width / 2, y: (geo.size.height - rect.height) / 2 + 20)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func fit(_ img: CGSize, in box: CGSize) -> CGRect {
        guard img.width > 0, img.height > 0, box.width > 0, box.height > 0 else { return .zero }
        let s = min(box.width / img.width, box.height / img.height)
        let w = img.width * s, h = img.height * s
        return CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
    }
}
