import SwiftUI

/// Botão que aparece ao deslizar um item.
struct AcaoDeslizar: Identifiable {
    let id = UUID()
    let titulo: String
    let icone: String
    let cor: Color
    let acao: () -> Void
}

/// Deslizar um item (fora de List). Puxar para a direita mostra `esquerda` (Editar, Mudar dia) e,
/// puxando tudo, executa a primeira (Editar). Puxar para a esquerda mostra `direita` (Adiar, Excluir)
/// e, puxando tudo, executa a última (Excluir), com Desfazer. O gesto só pega movimento horizontal, então a lista rola normalmente.
struct Deslizavel: ViewModifier {
    let esquerda: [AcaoDeslizar]   // aparecem ao deslizar para a direita
    let direita: [AcaoDeslizar]    // aparecem ao deslizar para a esquerda
    @State private var deslocamento: CGFloat = 0
    @State private var base: CGFloat = 0
    private let largura: CGFloat = 76
    private let puxarTudo: CGFloat = 170
    @State private var passou = false

    func body(content: Content) -> some View {
        let fundo = ZStack {
            HStack(spacing: 0) {
                if deslocamento > 0 { botoes(esquerda) }
                Spacer(minLength: 0)
                if deslocamento < 0 {
                    if passou, let a = direita.last {
                        // Passou do ponto: o Excluir ocupa tudo e apaga ao soltar.
                        HStack { Spacer(); Label(a.titulo, systemImage: a.icone).font(.headline).foregroundStyle(.white).padding(.trailing, 24) }
                            .frame(maxHeight: .infinity).background(a.cor)
                    } else { botoes(direita) }
                }
            }
            content
                // Fundo sólido só enquanto desliza (cobre os botões); parado, a linha fica sem bordas pretas.
                .background(deslocamento == 0 ? Color.clear : Color(uiColor: .systemBackground))
                .offset(x: deslocamento)
        }
        .clipped()
        if #available(iOS 18.0, *) {
            fundo.gesture(PanHorizontal(mudou: mudou, acabou: acabou))
        } else {
            fundo.simultaneousGesture(DragGesture(minimumDistance: 20)
                .onChanged { g in if abs(g.translation.width) > abs(g.translation.height) * 1.5 { mudou(g.translation.width) } }
                .onEnded { g in acabou(g.translation.width) })
        }
    }

    private func mudou(_ dx: CGFloat) {
        var x = base + dx
        if esquerda.isEmpty { x = min(0, x) }
        if direita.isEmpty { x = max(0, x) }
        x = min(x, esquerda.isEmpty ? 0 : puxarTudo + 40)
        x = max(x, direita.isEmpty ? 0 : -(puxarTudo + 120))
        deslocamento = x
        let agora = x <= -puxarTudo || (x >= puxarTudo && !esquerda.isEmpty)
        if agora != passou { withAnimation(.snappy(duration: 0.15)) { passou = agora }; if agora && Aparencia.vibrar { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    }

    private func acabou(_ dx: CGFloat) {
        let x = deslocamento
        let maxE = CGFloat(esquerda.count) * largura, maxD = CGFloat(direita.count) * largura
        withAnimation(.snappy) {
            if x >= puxarTudo, let a = esquerda.first { fechar(); a.acao() }
            else if x <= -puxarTudo, let a = direita.last { fechar(); a.acao() }   // puxar tudo = Excluir (com Desfazer)
            else if x > maxE / 2 { deslocamento = maxE; base = maxE }
            else if x < -maxD / 2 { deslocamento = -maxD; base = -maxD }
            else { fechar() }
        }
    }

    private func fechar() { deslocamento = 0; base = 0; passou = false }

    private func botoes(_ lista: [AcaoDeslizar]) -> some View {
        HStack(spacing: 0) {
            ForEach(lista) { a in
                Button {
                    withAnimation(.snappy) { fechar() }
                    a.acao()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: a.icone).font(.body.weight(.semibold))
                        Text(a.titulo).font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: largura).frame(maxHeight: .infinity)
                    .background(a.cor)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Arrasto que só começa quando o dedo vai mais para o lado do que para cima/baixo (não trava a rolagem).
@available(iOS 18.0, *)
struct PanHorizontal: UIGestureRecognizerRepresentable {
    var mudou: (CGFloat) -> Void
    var acabou: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordenador { Coordenador() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.delegate = context.coordinator
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        let x = g.translation(in: g.view).x
        switch g.state {
        case .changed: mudou(x)
        case .ended, .cancelled, .failed: acabou(x)
        default: break
        }
    }

    final class Coordenador: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return false }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y) * 1.3
        }
    }
}

extension View {
    func deslizar(esquerda: [AcaoDeslizar] = [], direita: [AcaoDeslizar] = []) -> some View {
        modifier(Deslizavel(esquerda: esquerda, direita: direita))
    }
}

/// Escolher o novo dia de um compromisso ou tarefa (mantém a hora).
struct MudarDiaView: View {
    let titulo: String
    let atual: Date
    let mover: (Date) -> Void
    @State private var dia: Date
    @Environment(\.dismiss) private var fechar

    init(titulo: String, atual: Date, mover: @escaping (Date) -> Void) {
        self.titulo = titulo; self.atual = atual; self.mover = mover
        _dia = State(initialValue: atual)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ForEach([("Hoje", 0), ("Amanhã", 1), ("+2 dias", 2), ("+1 semana", 7)], id: \.0) { nome, n in
                        Button(nome) { escolher(Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: .now)) ?? .now) }
                            .buttonStyle(.bordered).tint(Tema.marinho).font(.callout.weight(.semibold))
                    }
                }
                DatePicker("Dia", selection: $dia, displayedComponents: .date)
                    .datePickerStyle(.graphical).tint(Tema.ouro)
                    .onChange(of: dia) { _, d in escolher(d) }
            }
            .padding()
            .navigationTitle("Mudar “\(titulo)” de dia").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { fechar() } } }
        }
        .presentationDetents([.large])
    }

    private func escolher(_ d: Date) {
        let cal = Calendar.current
        let hm = cal.dateComponents([.hour, .minute], from: atual)
        let novo = cal.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: d) ?? d
        mover(novo)
        fechar()
    }
}
