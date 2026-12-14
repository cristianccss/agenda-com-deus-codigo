import SwiftUI

// MARK: - Luz

struct LightPanel: View {
    @ObservedObject var model: EditorModel
    @Binding var adj: Adjustments

    var body: some View {
        VStack(spacing: 2) {
            model.row("Exposição", $adj.exposure, -4...4, format: "%+.2f")
            model.row("Contraste", $adj.contrast)
            model.row("Realces", $adj.highlights)
            model.row("Sombras", $adj.shadows)
            model.row("Brancos", $adj.whites)
            model.row("Pretos", $adj.blacks)
            model.row("Clareza", $adj.clarity, 0...100)
            model.row("Dehaze", $adj.dehaze)
        }
    }
}

// MARK: - Cor (balanço de branco + HSL)

struct ColorPanel: View {
    @ObservedObject var model: EditorModel
    @Binding var adj: Adjustments
    @State private var band: HSLBand = .orange

    private static let dots: [Color] = [
        .red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink
    ]

    private func hsl(_ kp: WritableKeyPath<HSLShift, Double>) -> Binding<Double> {
        Binding(get: { adj.hsl[band.rawValue][keyPath: kp] },
                set: { adj.hsl[band.rawValue][keyPath: kp] = $0 })
    }

    var body: some View {
        VStack(spacing: 2) {
            model.row("Temperatura", $adj.temperature)
            model.row("Tint", $adj.tint)
            model.row("Vibrance", $adj.vibrance)
            model.row("Saturação", $adj.saturation)

            Divider().padding(.vertical, 6)

            HStack(spacing: 12) {
                ForEach(HSLBand.allCases) { b in
                    Circle()
                        .fill(Self.dots[b.rawValue])
                        .frame(width: 26, height: 26)
                        .overlay(Circle().stroke(.white, lineWidth: band == b ? 2.5 : 0))
                        .overlay(
                            Circle().fill(.white).frame(width: 5, height: 5)
                                .opacity(adj.hsl[b.rawValue].isZero ? 0 : 1)
                        )
                        .onTapGesture { band = b }
                }
            }
            .frame(maxWidth: .infinity)
            Text(band.title.uppercased())
                .font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.gold)
                .padding(.vertical, 4)
            model.row("Matiz", hsl(\.hue))
            model.row("Saturação", hsl(\.sat))
            model.row("Luminância", hsl(\.lum))
        }
    }
}

// MARK: - Presets

struct PresetsPanel: View {
    @ObservedObject var model: EditorModel
    @State private var category: PresetCategory = .milkyWay

    var body: some View {
        VStack(spacing: 10) {
            Picker("Categoria", selection: $category) {
                ForEach(PresetCategory.allCases) { c in Text(c.rawValue).tag(c) }
            }
            .pickerStyle(.segmented)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Presets.all.filter { $0.category == category }) { p in
                        Button { model.applyPreset(p) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: p.symbol).font(.system(size: 22)).foregroundStyle(Theme.gold)
                                Text(p.name).font(.system(size: 14, weight: .semibold))
                                Text(p.subtitle).font(.system(size: 11)).foregroundStyle(.gray)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(width: 150, height: 104, alignment: .topLeading)
                            .padding(12)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Theme.gold, lineWidth: model.activePresetID == p.id ? 2 : 0)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if model.activePresetID != nil {
                HStack {
                    Text("Intensidade").font(.system(size: 13)).foregroundStyle(.white.opacity(0.85))
                    Slider(value: Binding(get: { model.presetIntensity },
                                          set: { model.setPresetIntensity($0) }), in: 0...1.5)
                        .tint(Theme.gold)
                    Text("\(Int(model.presetIntensity * 100))%")
                        .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.gold)
                        .frame(width: 44, alignment: .trailing)
                }
            } else {
                Text("Escolha um preset — depois ajuste cada máscara e curva à vontade.")
                    .font(.system(size: 11)).foregroundStyle(.gray)
            }
            Button(role: .destructive) { model.resetAll() } label: {
                Label("Zerar edição", systemImage: "arrow.counterclockwise").font(.system(size: 12))
            }
        }
    }
}

// MARK: - Máscaras

struct MasksPanel: View {
    @ObservedObject var model: EditorModel
    @State private var sub = 0

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(MaskKind.allCases, id: \.self) { k in
                            Button { model.addMask(k) } label: { Label(k.title, systemImage: k.symbol) }
                        }
                    } label: {
                        Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                            .frame(width: 36, height: 36)
                            .background(Theme.gold, in: Circle()).foregroundStyle(.black)
                    }
                    ForEach(model.state.masks) { m in
                        Button {
                            model.selectedMaskID = m.id
                            model.brushMode = false
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: m.kind.symbol).font(.system(size: 12))
                                Text(m.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            }
                            .padding(.horizontal, 10).frame(height: 36)
                            .background(Theme.card, in: Capsule())
                            .overlay(Capsule().stroke(Theme.gold, lineWidth: model.selectedMaskID == m.id ? 2 : 0))
                            .opacity(m.enabled ? 1 : 0.45)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let id = model.selectedMaskID, let mask = model.maskBinding(id) {
                MaskEditor(model: model, mask: mask, sub: $sub)
            } else {
                Text(model.state.masks.isEmpty
                     ? "Toque em + para criar uma máscara (gradiente, luminância, pincel, céu…)."
                     : "Selecione uma máscara.")
                    .font(.system(size: 12)).foregroundStyle(.gray).padding(.top, 24)
            }
        }
    }
}

struct MaskEditor: View {
    @ObservedObject var model: EditorModel
    @Binding var mask: MaskLayer
    @Binding var sub: Int

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                toggle("eye", mask.enabled ? "Ativa" : "Off", on: mask.enabled) { mask.enabled.toggle() }
                toggle("circle.lefthalf.filled", "Inverter", on: mask.invert) { mask.invert.toggle() }
                toggle("square.on.square.intersection.dashed", "Intersec.", on: mask.intersect) { mask.intersect.toggle() }
                toggle("rectangle.dashed", "Overlay", on: model.showMaskOverlay) {
                    model.showMaskOverlay.toggle(); model.scheduleRender()
                }
                Spacer()
                Button(role: .destructive) { model.deleteMask(mask.id) } label: {
                    Image(systemName: "trash").font(.system(size: 16))
                }
            }
            Picker("", selection: $sub) {
                Text("Forma").tag(0)
                Text("Luz").tag(1)
                Text("Cor").tag(2)
                Text("Curvas").tag(3)
            }
            .pickerStyle(.segmented)

            switch sub {
            case 1: LightPanel(model: model, adj: $mask.adjustments)
            case 2: ColorPanel(model: model, adj: $mask.adjustments)
            case 3: CurvesPanel(model: model, adj: $mask.adjustments)
            default: shape
            }
        }
    }

    private func toggle(_ symbol: String, _ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            model.pushUndo()
            action()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 15))
                Text(title).font(.system(size: 9))
            }
            .foregroundStyle(on ? Theme.gold : .gray)
        }
        .buttonStyle(.plain)
    }

    private var angleDegrees: Binding<Double> {
        Binding(get: { mask.angle * 180 / .pi }, set: { mask.angle = $0 * .pi / 180 })
    }

    @ViewBuilder private var shape: some View {
        switch mask.kind {
        case .linear, .sky:
            Text("Arraste as duas alças na foto: branco (efeito total) → preto (sem efeito).")
                .font(.system(size: 12)).foregroundStyle(.gray).padding(.top, 12)
        case .radial, .milkyWay:
            VStack(spacing: 2) {
                Text("Arraste o centro na foto. Ajuste o tamanho abaixo.")
                    .font(.system(size: 11)).foregroundStyle(.gray)
                model.row("Largura", $mask.radiusX, 0.03...1.0, format: "%.2f", reset: 0.3)
                model.row("Altura", $mask.radiusY, 0.02...0.8, format: "%.2f", reset: 0.15)
                model.row("Ângulo", angleDegrees, -90...90, format: "%.0f°")
                model.row("Suavidade", $mask.feather, 0.05...1.0, format: "%.2f", reset: 0.6)
            }
        case .luminance:
            VStack(spacing: 2) {
                Text("Seleciona pixels por brilho. Combine com \"Intersec.\" para limitar à máscara anterior.")
                    .font(.system(size: 11)).foregroundStyle(.gray)
                model.row("De", $mask.lumLow, 0...1, format: "%.2f", reset: 0.45)
                model.row("Até", $mask.lumHigh, 0...1, format: "%.2f", reset: 1)
                model.row("Suavidade", $mask.lumSmooth, 0...0.5, format: "%.2f", reset: 0.1)
            }
        case .brush:
            VStack(spacing: 2) {
                HStack {
                    Toggle(isOn: $model.brushMode) { Text("Pintar na foto").font(.system(size: 13)) }
                        .tint(Theme.gold)
                    Toggle(isOn: $model.erasing) { Text("Apagar").font(.system(size: 13)) }
                        .tint(.red)
                }
                model.row("Tamanho", $mask.brushSize, 0.01...0.2, format: "%.2f", reset: 0.05)
                model.row("Suavidade", $mask.feather, 0...1, format: "%.2f", reset: 0.6)
                Button("Limpar pinceladas") { model.pushUndo(); mask.strokes.removeAll() }
                    .font(.system(size: 12)).tint(Theme.gold)
            }
        case .subject:
            Text("Máscara automática do sujeito principal (Vision). Requer iPhone com Neural Engine.")
                .font(.system(size: 12)).foregroundStyle(.gray).padding(.top, 12)
        }
    }
}
