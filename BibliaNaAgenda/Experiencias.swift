import SwiftUI
import UIKit

// MARK: - Viver a Palavra: 7 experiências interativas com a Bíblia (cada uma com capa e cor próprias)

enum Experiencia: String, CaseIterable, Identifiable, Hashable {
    case caixa, pergunte, vela, pedras, umAno, quiz
    var id: String { rawValue }

    var nome: String {
        switch self {
        case .caixa: "Caixinha de promessas"
        case .pergunte: "Pergunte à Palavra"
        case .vela: "Velas de intercessão"
        case .pedras: "Pedras de memória"
        case .umAno: "Bíblia em 1 ano"
        case .quiz: "Quiz da Palavra"
        }
    }
    var subtitulo: String {
        switch self {
        case .caixa: "Sacuda e receba uma promessa"
        case .pergunte: "Como está seu coração?"
        case .vela: "Acenda por quem você ora"
        case .pedras: "Até aqui nos ajudou o Senhor"
        case .umAno: "No ritmo da sua agenda"
        case .quiz: "3 perguntas por dia"
        }
    }
    var simbolo: String {
        switch self {
        case .caixa: "shippingbox.fill"
        case .pergunte: "book.pages.fill"
        case .vela: "flame.fill"
        case .pedras: "mountain.2.fill"
        case .umAno: "map.fill"
        case .quiz: "questionmark.bubble.fill"
        }
    }
    var cores: [Color] {
        switch self {
        case .caixa: [Color(red: 0.55, green: 0.35, blue: 0.19), Color(red: 0.30, green: 0.17, blue: 0.08)]
        case .pergunte: [Color(red: 0.97, green: 0.93, blue: 0.82), Color(red: 0.88, green: 0.80, blue: 0.62)]
        case .vela: [Color(red: 0.16, green: 0.12, blue: 0.30), Color(red: 0.04, green: 0.03, blue: 0.10)]
        case .pedras: [Color(red: 0.58, green: 0.57, blue: 0.53), Color(red: 0.33, green: 0.32, blue: 0.30)]
        case .umAno: [Color(red: 0.55, green: 0.14, blue: 0.20), Color(red: 0.30, green: 0.05, blue: 0.10)]
        case .quiz: [Color(red: 0.20, green: 0.38, blue: 0.75), Color(red: 0.09, green: 0.18, blue: 0.45)]
        }
    }
    var tinta: Color { self == .pergunte ? Tema.marinho : Tema.ouro }
}

/// Capa única de cada experiência.
struct CapaExperiencia: View {
    let e: Experiencia
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: e.cores, startPoint: .topLeading, endPoint: .bottomTrailing))
            // desenho de fundo
            Group {
                if e == .vela {
                    Chama(altura: 54).offset(x: 96, y: -62)
                } else {
                    Image(systemName: e.simbolo).font(.system(size: 74)).foregroundStyle(e.tinta.opacity(0.22))
                        .rotationEffect(.degrees(-12)).offset(x: 82, y: -56)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: e.simbolo).font(.title3.weight(.semibold)).foregroundStyle(e.tinta)
                Spacer(minLength: 0)
                Text(e.nome).font(.system(size: 16, weight: .bold, design: .serif))
                    .foregroundStyle(e == .pergunte ? Tema.marinho : .white).lineLimit(2).minimumScaleFactor(0.85)
                Text(e.subtitulo).font(.caption).foregroundStyle(e == .pergunte ? Tema.marinho.opacity(0.7) : .white.opacity(0.75))
                    .lineLimit(2)
            }
            .padding(14)
        }
        .frame(height: 170)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
        .accessibilityElement(children: .combine)
    }
}

@ViewBuilder func telaDa(_ e: Experiencia) -> some View {
    switch e {
    case .caixa: CaixaPromessasView()
    case .pergunte: PergunteView()
    case .vela: VelasIntercessaoView()
    case .pedras: PedrasView()
    case .umAno: UmAnoView()
    case .quiz: QuizView()
    }
}

/// Guarda listas simples (carteira de promessas, grifos, selos, leitura, quiz).
enum Guardado {
    static func lista(_ k: String) -> [String] { UserDefaults.standard.stringArray(forKey: k) ?? [] }
    static func por(_ k: String, _ v: [String]) { UserDefaults.standard.set(v, forKey: k) }
    static func alternar(_ k: String, _ item: String) {
        var l = lista(k); if let i = l.firstIndex(of: item) { l.remove(at: i) } else { l.insert(item, at: 0) }; por(k, l)
    }
}

private let biblia = BibliaCompleta.compartilhada
private func rotulo(_ ref: String) -> String {
    let p = ref.split(separator: " ", maxSplits: 1).map(String.init)
    return p.count == 2 ? "\(biblia.nome(p[0])) \(p[1])" : ref
}

// MARK: - Sacudir o celular

extension Notification.Name { static let sacudiu = Notification.Name("bna.sacudiu") }
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { NotificationCenter.default.post(name: .sacudiu, object: nil) }
        super.motionEnded(motion, with: event)
    }
}

// MARK: - 1. Caixinha de promessas

struct CaixaPromessasView: View {
    static let promessas = ["JER 29:11", "ISA 41:10", "ROM 8:28", "PSA 23:1", "2CO 12:9", "PHP 4:19", "PSA 37:5", "ISA 40:31",
                            "JOS 1:9", "MAT 11:28", "PSA 91:11", "PRO 3:5-6", "ISA 43:2", "LAM 3:22-23", "PSA 121:7-8", "JHN 14:27",
                            "PHP 4:13", "PSA 46:1", "ISA 54:10", "DEU 31:8", "PSA 34:18", "MAT 6:33", "ROM 8:38-39", "PSA 30:5",
                            "ISA 26:3", "JHN 16:33", "PSA 55:22", "HEB 13:5", "PSA 27:1", "NUM 6:24-26", "ZEP 3:17", "PSA 145:18",
                            "ISA 40:29", "PSA 32:8", "MAT 28:20", "1PE 5:7", "PSA 84:11", "JAS 1:5", "PSA 16:8", "EXO 14:14"]
    @State private var ref: String?
    @State private var aberto = false
    @State private var sacode = false
    @State private var carteira = Guardado.lista("carteiraPromessas")

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Sacuda o celular ou toque na caixa.").font(.callout).foregroundStyle(.secondary)
                caixa.onTapGesture { sacudir() }
                if let ref {
                    papel(ref)
                        .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .scale(scale: 0.3)), removal: .opacity))
                }
                if !carteira.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Minha carteira de promessas", systemImage: "wallet.pass.fill").font(.headline).foregroundStyle(Tema.tinta)
                        ForEach(carteira, id: \.self) { r in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(biblia.texto(r)).font(.callout).fontDesign(.serif)
                                Text(rotulo(r)).font(.caption.bold()).foregroundStyle(Tema.ouro)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(red: 0.98, green: 0.95, blue: 0.87), in: RoundedRectangle(cornerRadius: 12))
                            .contextMenu { Button("Tirar da carteira", systemImage: "trash", role: .destructive) { Guardado.alternar("carteiraPromessas", r); carteira = Guardado.lista("carteiraPromessas") } }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Caixinha de promessas").navigationBarTitleDisplayMode(.inline)
        .onReceive(NotificationCenter.default.publisher(for: .sacudiu)) { _ in sacudir() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: sacode)
    }

    private var caixa: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: Experiencia.caixa.cores, startPoint: .top, endPoint: .bottom))
                .frame(width: 210, height: 130)
            // tampa
            RoundedRectangle(cornerRadius: 10).fill(Color(red: 0.62, green: 0.40, blue: 0.22))
                .frame(width: 222, height: 34).offset(y: -66)
                .rotationEffect(.degrees(aberto ? -14 : 0), anchor: .bottomLeading)
            // veios da madeira
            VStack(spacing: 18) { ForEach(0..<3) { _ in Capsule().fill(.black.opacity(0.12)).frame(width: 170, height: 2) } }
            // fecho dourado
            RoundedRectangle(cornerRadius: 3).fill(Tema.ouro).frame(width: 22, height: 26).offset(y: -44)
            Text("Promessas").font(.system(size: 15, weight: .semibold, design: .serif)).foregroundStyle(Tema.ouro.opacity(0.9)).offset(y: 30)
        }
        .rotationEffect(.degrees(sacode ? 4 : -4))
        .animation(sacode ? .easeInOut(duration: 0.07).repeatCount(7, autoreverses: true) : .default, value: sacode)
        .padding(.top, 30)
    }

    private func papel(_ r: String) -> some View {
        VStack(spacing: 12) {
            if aberto {
                Text("“\(biblia.texto(r))”").font(.system(size: 19, weight: .medium, design: .serif)).multilineTextAlignment(.center)
                    .foregroundStyle(Tema.marinho)
                Text(rotulo(r)).font(.subheadline.bold()).foregroundStyle(Tema.ouro)
                HStack(spacing: 10) {
                    Button { Guardado.alternar("carteiraPromessas", r); carteira = Guardado.lista("carteiraPromessas") } label: {
                        Label(carteira.contains(r) ? "Na carteira" : "Guardar", systemImage: carteira.contains(r) ? "checkmark" : "wallet.pass")
                    }.buttonStyle(.borderedProminent).tint(Tema.marinho)
                    ShareLink(item: "“\(biblia.texto(r))”\n— \(rotulo(r))\n\n\(Convite.texto)") { Label("Mandar", systemImage: "paperplane.fill") }
                        .buttonStyle(.bordered).tint(Tema.marinho)
                }
            } else {
                Image(systemName: "hand.tap.fill").font(.title).foregroundStyle(Tema.ouro)
                Text("Toque para desdobrar").font(.subheadline.weight(.semibold)).foregroundStyle(Tema.marinho)
            }
        }
        .padding(22).frame(maxWidth: .infinity)
        .background(Color(red: 0.99, green: 0.96, blue: 0.88), in: RoundedRectangle(cornerRadius: 6))
        .overlay(Rectangle().fill(.black.opacity(0.06)).frame(height: 1).opacity(aberto ? 1 : 0))
        .shadow(color: .black.opacity(0.15), radius: 6, y: 3)
        .scaleEffect(x: 1, y: aberto ? 1 : 0.6)
        .onTapGesture { withAnimation(.spring(duration: 0.5)) { aberto = true } }
    }

    private func sacudir() {
        sacode.toggle()
        withAnimation(.snappy) { ref = nil; aberto = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            withAnimation(.spring(duration: 0.6, bounce: 0.35)) { ref = Self.promessas.filter { $0 != ref }.randomElement() }
        }
    }
}

// MARK: - 2. Pergunte à Palavra

struct PergunteView: View {
    static let sentimentos: [(String, String, [String])] = [
        ("😟", "Ansioso", ["PHP 4:6-7", "MAT 6:34", "1PE 5:7", "PSA 94:19", "ISA 26:3"]),
        ("😢", "Triste", ["PSA 34:18", "PSA 30:5", "MAT 5:4", "PSA 42:11", "REV 21:4"]),
        ("😨", "Com medo", ["ISA 41:10", "PSA 27:1", "JOS 1:9", "2TI 1:7", "PSA 56:3"]),
        ("😩", "Cansado", ["MAT 11:28", "ISA 40:31", "PSA 23:2-3", "ISA 40:29", "GAL 6:9"]),
        ("🙏", "Grato", ["PSA 100:4", "1TH 5:18", "PSA 107:1", "PSA 103:2", "COL 3:17"]),
        ("😔", "Culpado", ["1JN 1:9", "ROM 8:1", "PSA 103:12", "ISA 1:18", "PSA 51:10"]),
        ("😤", "Com raiva", ["EPH 4:26", "JAS 1:19-20", "PRO 15:1", "ROM 12:19", "COL 3:13"]),
        ("🤔", "Em dúvida", ["JAS 1:5", "PRO 3:5-6", "PSA 32:8", "ISA 30:21", "PSA 119:105"]),
        ("😞", "Sozinho", ["DEU 31:8", "HEB 13:5", "MAT 28:20", "PSA 68:6", "ISA 43:2"]),
        ("🤒", "Doente", ["JER 17:14", "PSA 41:3", "JAS 5:15", "ISA 53:5", "PSA 103:3"]),
        ("😃", "Alegre", ["PSA 118:24", "NEH 8:10", "PHP 4:4", "PSA 16:11", "PSA 126:3"]),
        ("💸", "Aperto financeiro", ["PHP 4:19", "MAT 6:33", "PSA 37:25", "PRO 3:9-10", "MAL 3:10"]),
    ]
    @State private var trecho: Trecho?
    @State private var vira = 0.0
    @State private var grifos = Set(Guardado.lista("grifos"))

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Como está seu coração agora?").font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(Tema.tinta)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(Self.sentimentos, id: \.1) { emoji, nome, refs in
                        Button { abrir(refs) } label: {
                            VStack(spacing: 2) { Text(emoji).font(.title2); Text(nome).font(.caption.weight(.semibold)) }
                                .frame(maxWidth: .infinity, minHeight: 62).foregroundStyle(Tema.tinta)
                                .background(Tema.ouro.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain)
                    }
                }
                if let trecho {
                    pagina(trecho).rotation3DEffect(.degrees(vira), axis: (0, 1, 0), anchor: .leading, perspective: 0.5)
                }
            }
            .padding()
        }
        .navigationTitle("Pergunte à Palavra").navigationBarTitleDisplayMode(.inline)
    }

    private func pagina(_ t: Trecho) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t.titulo).font(.headline).fontDesign(.serif).foregroundStyle(Tema.tinta)
            Text("Toque num versículo para grifar.").font(.caption).foregroundStyle(.secondary)
            ForEach(t.versos) { v in
                let chave = "\(t.titulo.split(separator: ":").first ?? ""):\(v.id)"
                let grifado = v.destaque || grifos.contains(chave)
                (Text("\(v.id) ").font(.caption2.bold()).foregroundStyle(Tema.ouro) + Text(v.texto).font(.system(size: 17, design: .serif)))
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(grifado ? Color.yellow.opacity(v.destaque ? 0.45 : 0.3) : .clear, in: RoundedRectangle(cornerRadius: 4))
                    .onTapGesture {
                        guard !v.destaque else { return }
                        Guardado.alternar("grifos", chave); grifos = Set(Guardado.lista("grifos"))
                    }
            }
        }
        .padding(18)
        .background(LinearGradient(colors: Experiencia.pergunte.cores, startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
    }

    private func abrir(_ refs: [String]) {
        guard let r = refs.randomElement(), let t = biblia.trecho(de: r) else { return }
        withAnimation(.easeIn(duration: 0.25)) { vira = -90 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            trecho = t; vira = 90
            withAnimation(.easeOut(duration: 0.35)) { vira = 0 }
        }
    }
}

struct FluxoPalavras: View {
    let itens: [String]
    let destaque: Int?
    var body: some View {
        // Texto corrido com as lacunas destacadas.
        itens.enumerated().reduce(Text("")) { acc, par in
            let (i, w) = par
            let t = Text(w + " ").font(.system(size: 21, weight: w == "____" ? .bold : .regular, design: .serif))
                .foregroundColor(i == destaque ? Tema.ouro : (w == "____" ? .secondary : .primary))
            return acc + t
        }
        .lineSpacing(6)
    }
}

struct Tremer: ViewModifier {
    let ativo: Bool
    @State private var x: CGFloat = 0
    func body(content: Content) -> some View {
        content.offset(x: x).onChange(of: ativo) { _, _ in
            withAnimation(.easeInOut(duration: 0.06).repeatCount(5, autoreverses: true)) { x = 8 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { x = 0 }
        }
    }
}

// MARK: - 4. Velas de intercessão + céu de testemunhos

struct VelasIntercessaoView: View {
    @EnvironmentObject var livro: LivroStore
    @State private var nome = ""
    @State private var motivo = ""
    @State private var escolhida: Registro?
    @State private var verCeu = false

    private var acesas: [Registro] { livro.de("intercessao").filter { $0.respondidoEm == nil } }
    private var estrelas: [Registro] { livro.registros.filter { $0.respondidoEm != nil } }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    TextField("Nome", text: $nome).frame(maxWidth: 110)
                    TextField("Motivo (cura, emprego…)", text: $motivo)
                    Button {
                        livro.adicionar(motivo.isEmpty ? "Em oração" : motivo, caderno: "intercessao", pessoa: nome); nome = ""; motivo = ""
                    } label: { Image(systemName: "flame.fill").foregroundStyle(.white).frame(width: 40, height: 40).background(Circle().fill(.orange)) }
                    .disabled(nome.isEmpty)
                }
                .padding(12).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(.white)

                if acesas.isEmpty {
                    Text("Acenda uma vela por alguém. Ela fica acesa 7 dias enquanto você ora.").font(.callout).foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center).padding(.top, 20)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 22) {
                    ForEach(acesas) { r in
                        let dias = Calendar.current.dateComponents([.day], from: r.data, to: .now).day ?? 0
                        let resta = max(0.15, 1 - Double(dias) / 7)
                        Button { escolhida = r } label: {
                            VStack(spacing: 0) {
                                Chama(altura: 30).frame(height: 32)
                                Rectangle().fill(Color(white: 0.2)).frame(width: 1.5, height: 4)
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(LinearGradient(colors: [.white, Color(red: 0.92, green: 0.86, blue: 0.74)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: 26, height: 70 * resta)
                                Text(r.pessoa).font(.caption.bold()).foregroundStyle(.white).padding(.top, 6).lineLimit(1)
                                Text(r.texto).font(.caption2).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                            }.frame(height: 150, alignment: .bottom)
                        }.buttonStyle(.plain)
                    }
                }
                Button { verCeu = true } label: {
                    Label("Céu de testemunhos (\(estrelas.count) \(estrelas.count == 1 ? "estrela" : "estrelas"))", systemImage: "sparkles")
                        .font(.headline).foregroundStyle(Tema.ouro).padding(.vertical, 12).frame(maxWidth: .infinity)
                        .background(.white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain)
            }
            .padding()
        }
        .background(LinearGradient(colors: Experiencia.vela.cores, startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .navigationTitle("Velas de intercessão").navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .confirmationDialog(escolhida.map { "\($0.pessoa): \($0.texto)" } ?? "", isPresented: Binding(get: { escolhida != nil }, set: { if !$0 { escolhida = nil } }), titleVisibility: .visible) {
            Button("Deus respondeu! Virar estrela") { if let r = escolhida { livro.responder(r); verCeu = true } }
            Button("Acender de novo (mais 7 dias)") { if let r = escolhida { livro.apagar(r); livro.adicionar(r.texto, caderno: "intercessao", pessoa: r.pessoa) } }
            Button("Apagar vela", role: .destructive) { if let r = escolhida { livro.apagar(r) } }
        }
        .sheet(isPresented: $verCeu) { CeuView(estrelas: estrelas) }
    }
}

struct CeuView: View {
    let estrelas: [Registro]
    @State private var tocada: Registro?
    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(red: 0.02, green: 0.03, blue: 0.12), Color(red: 0.10, green: 0.08, blue: 0.25)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(estrelas) { r in
                            let h = Cerebro.fnv(r.id.uuidString)
                            let x = CGFloat(h % 1000) / 1000 * (g.size.width - 60) + 30
                            let y = CGFloat((h / 1000) % 1000) / 1000 * (g.size.height - 260) + 120
                            let brilho = 0.6 + 0.4 * sin(t * 2 + Double(h % 7))
                            Image(systemName: "sparkle").font(.system(size: 22 + CGFloat(h % 10)))
                                .foregroundStyle(Tema.ouro.opacity(brilho)).shadow(color: Tema.ouro, radius: 8)
                                .position(x: x, y: y)
                                .onTapGesture { tocada = r }
                        }
                    }
                }
                VStack {
                    Text("Céu de testemunhos").font(.system(size: 24, weight: .bold, design: .serif)).foregroundStyle(.white).padding(.top, 30)
                    Text(estrelas.isEmpty ? "Cada oração respondida vira uma estrela aqui." : "Toque numa estrela para ver e compartilhar o testemunho.")
                        .font(.callout).foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    if let r = tocada {
                        VStack(spacing: 6) {
                            if !r.pessoa.isEmpty { Text(r.pessoa).font(.headline).foregroundStyle(Tema.ouro) }
                            Text(r.texto).font(.body).fontDesign(.serif).foregroundStyle(.white)
                            Text("Pedi em \(r.data.formatted(.dateTime.day().month(.abbreviated))) · Deus respondeu em \(r.respondidoEm?.formatted(.dateTime.day().month(.abbreviated)) ?? "")")
                                .font(.caption).foregroundStyle(.white.opacity(0.7))
                            ShareLink(item: "🙏 Testemunho: \(r.pessoa.isEmpty ? "" : r.pessoa + " — ")\(r.texto)\nPedi em \(r.data.formatted(date: .abbreviated, time: .omitted)) e Deus respondeu em \(r.respondidoEm?.formatted(date: .abbreviated, time: .omitted) ?? ""). Glória a Deus!\n\n\(Convite.texto)") {
                                Label("Compartilhar testemunho", systemImage: "paperplane.fill").font(.callout.weight(.semibold)).foregroundStyle(Tema.ouro)
                            }
                        }
                        .padding().frame(maxWidth: .infinity).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16)).padding()
                    }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

// MARK: - 5. Pedras de memória (Ebenézer)

struct PedrasView: View {
    @EnvironmentObject var livro: LivroStore
    @State private var texto = ""
    @State private var aberta: Registro?
    private var pedras: [Registro] { livro.de("vitorias").reversed() }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("“Até aqui nos ajudou o Senhor.”").font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(Tema.tinta)
                Text("1 Samuel 7:12 · Samuel ergueu uma pedra para lembrar a vitória. Faça o mesmo.").font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack {
                    TextField("A vitória que Deus me deu…", text: $texto)
                    Button { withAnimation(.spring(duration: 0.6, bounce: 0.4)) { livro.adicionar(texto, caderno: "vitorias"); texto = "" } } label: {
                        Text("Erguer pedra").font(.callout.bold()).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 36)
                            .background(Experiencia.pedras.cores[1], in: Capsule())
                    }.disabled(texto.isEmpty)
                }
                .padding(12).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))

                // Altar: as pedras empilham de baixo para cima.
                VStack(spacing: -6) {
                    ForEach(Array(pedras.enumerated().reversed()), id: \.element.id) { i, r in
                        let h = Cerebro.fnv(r.id.uuidString)
                        let largura = 120 + CGFloat(h % 90) - CGFloat(i) * 2
                        Button { aberta = r } label: {
                            Ellipse()
                                .fill(LinearGradient(colors: [Color(white: 0.72 - Double(h % 20) / 100), Color(white: 0.42)], startPoint: .top, endPoint: .bottom))
                                .frame(width: max(80, largura), height: 34)
                                .overlay(Text(r.texto).font(.caption2.weight(.semibold)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 14))
                                .rotationEffect(.degrees(Double(Int(h % 9) - 4)))
                                .offset(x: CGFloat(Int(h % 21) - 10))
                                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                        }.buttonStyle(.plain)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Rectangle().fill(Color(red: 0.45, green: 0.36, blue: 0.25)).frame(height: 10).clipShape(Capsule()).padding(.top, 8)
                }
                .padding(.top, 10)
                Text("\(pedras.count) \(pedras.count == 1 ? "pedra" : "pedras") no seu altar").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Pedras de memória").navigationBarTitleDisplayMode(.inline)
        .alert(aberta?.texto ?? "", isPresented: Binding(get: { aberta != nil }, set: { if !$0 { aberta = nil } })) {
            Button("Amém") {}
            Button("Tirar pedra", role: .destructive) { if let r = aberta { livro.apagar(r) } }
        } message: { Text("Erguida em \(aberta?.data.formatted(date: .long, time: .omitted) ?? "")") }
    }
}

// MARK: - 6. Bíblia em 1 ano no ritmo da agenda

struct UmAnoView: View {
    @EnvironmentObject var agenda: AgendaStore
    static let livros = "GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SNG ISA JER LAM EZK DAN HOS JOL AMO OBA JON MIC NAM HAB ZEP HAG ZEC MAL MAT MRK LUK JHN ACT ROM 1CO 2CO GAL EPH PHP COL 1TH 2TH 1TI 2TI TIT PHM HEB JAS 1PE 2PE 1JN 2JN 3JN JUD REV".split(separator: " ").map(String.init)
    static let capitulos: [(String, Int)] = livros.flatMap { l in (1...max(1, BibliaCompleta.compartilhada.totalCapitulos(l))).map { (l, $0) } }

    @AppStorage("umAnoDia") private var diaLeitura = 0          // quantos dias de leitura já fez
    @AppStorage("umAnoUltimo") private var ultimo = 0.0
    @State private var lendo: Trecho?

    private var hoje: [(String, Int)] {
        let total = Self.capitulos.count
        let ini = diaLeitura * total / 365, fim = min(total, (diaLeitura + 1) * total / 365)
        return ini < fim ? Array(Self.capitulos[ini..<fim]) : []
    }
    private var leuHoje: Bool { ultimo > 0 && Calendar.current.isDateInToday(Date(timeIntervalSince1970: ultimo)) }
    private var titulo: String {
        guard let a = hoje.first, let b = hoje.last else { return "Concluída! Glória a Deus!" }
        return a.0 == b.0 ? "\(biblia.nome(a.0)) \(a.1)–\(b.1)" : "\(biblia.nome(a.0)) \(a.1) a \(biblia.nome(b.0)) \(b.1)"
    }
    /// Primeiro espaço livre de 15 min ou mais hoje (das 7h às 22h).
    private var livre: (Date, Int)? {
        let cal = Calendar.current
        var t = max(Date.now, cal.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now)
        let fimDia = cal.date(bySettingHour: 22, minute: 0, second: 0, of: .now) ?? .now.addingTimeInterval(3600)
        for c in agenda.hoje.filter({ !$0.diaInteiro }).sorted(by: { $0.inicio < $1.inicio }) {
            if c.inicio.timeIntervalSince(t) >= 15 * 60 { return (t, Int(c.inicio.timeIntervalSince(t) / 60)) }
            t = max(t, c.fim)
        }
        return fimDia.timeIntervalSince(t) >= 15 * 60 ? (t, Int(fimDia.timeIntervalSince(t) / 60)) : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("DIA \(diaLeitura + 1) DE 365").font(.caption.weight(.heavy)).kerning(1).foregroundStyle(Tema.ouro)
                    Text(titulo).font(.system(size: 24, weight: .bold, design: .serif)).foregroundStyle(.white)
                    if let (h, m) = livre, !leuHoje {
                        Label("Você tem \(m >= 60 ? "\(m / 60)h" : "\(m) min") livres às \(h.formatted(date: .omitted, time: .shortened)). Que tal ler nessa hora?",
                              systemImage: "clock.badge.checkmark").font(.callout).foregroundStyle(.white.opacity(0.85))
                        Button {
                            _ = agenda.criar(titulo: "Leitura: \(titulo)", inicio: h, fim: h.addingTimeInterval(15 * 60), diaInteiro: false,
                                             calendario: nil, lembreteMin: 0, repetir: nil)
                        } label: { Label("Pôr na agenda", systemImage: "calendar.badge.plus") }
                        .buttonStyle(.borderedProminent).tint(Tema.ouro).foregroundStyle(Tema.marinho)
                    }
                    if leuHoje { Label("Leitura de hoje feita. Fiel no pouco!", systemImage: "checkmark.seal.fill").font(.callout.bold()).foregroundStyle(Tema.ouro) }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: Experiencia.umAno.cores, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))

                ForEach(hoje, id: \.1) { l, c in
                    Button { lendo = biblia.capitulo(l, c) } label: {
                        HStack { Image(systemName: "book.fill").foregroundStyle(Tema.ouro); Text("\(biblia.nome(l)) \(c)").font(.body.weight(.semibold)); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                            .padding(14).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
                if !leuHoje && !hoje.isEmpty {
                    Button { diaLeitura += 1; ultimo = Date.now.timeIntervalSince1970 } label: {
                        Text("Li hoje ✓").font(.headline).frame(maxWidth: .infinity).frame(height: 48)
                            .foregroundStyle(Tema.marinho).background(Tema.ouro, in: Capsule())
                    }.buttonStyle(.plain)
                }
                // Mapa do caminho: os 66 livros, de Gênesis a Apocalipse.
                Text("O caminho").font(.headline)
                let feitosAte = diaLeitura * Self.capitulos.count / 365
                let livroAtual = feitosAte < Self.capitulos.count ? Self.capitulos[feitosAte].0 : "REV"
                let idx = Self.livros.firstIndex(of: livroAtual) ?? 0
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 11), spacing: 4) {
                    ForEach(Array(Self.livros.enumerated()), id: \.offset) { i, l in
                        Circle().fill(i < idx ? Tema.ouro : (i == idx ? Experiencia.umAno.cores[0] : Color.primary.opacity(0.1)))
                            .frame(height: 24)
                            .overlay(Text(String(biblia.nome(l).prefix(2))).font(.system(size: 8, weight: .bold)).foregroundStyle(i <= idx ? .white : .secondary))
                    }
                }
                Text("\(idx) de 66 livros percorridos").font(.footnote).foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Bíblia em 1 ano").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $lendo) { TrechoView(trecho: $0) }
    }
}

// MARK: - 7. Quiz da Palavra

struct QuizView: View {
    struct Pergunta { let q: String; let opcoes: [String]; let certa: Int; let ref: String }
    static let banco: [Pergunta] = [
        .init(q: "Quem disse: “Eu e a minha casa serviremos ao Senhor”?", opcoes: ["Moisés", "Josué", "Davi"], certa: 1, ref: "Josué 24:15"),
        .init(q: "Qual é o primeiro livro da Bíblia?", opcoes: ["Êxodo", "Gênesis", "Salmos"], certa: 1, ref: "Gênesis 1:1"),
        .init(q: "Quantos livros tem a Bíblia?", opcoes: ["66", "72", "50"], certa: 0, ref: "Bíblia protestante"),
        .init(q: "Quem foi engolido por um grande peixe?", opcoes: ["Elias", "Jonas", "Pedro"], certa: 1, ref: "Jonas 1:17"),
        .init(q: "“O Senhor é o meu pastor, nada me faltará” está em qual livro?", opcoes: ["Provérbios", "Isaías", "Salmos"], certa: 2, ref: "Salmos 23:1"),
        .init(q: "Quem venceu o gigante Golias?", opcoes: ["Saul", "Davi", "Sansão"], certa: 1, ref: "1 Samuel 17"),
        .init(q: "Em quantos dias Deus criou o mundo e descansou?", opcoes: ["7", "6", "40"], certa: 0, ref: "Gênesis 2:2"),
        .init(q: "Qual discípulo negou Jesus três vezes?", opcoes: ["João", "Judas", "Pedro"], certa: 2, ref: "Lucas 22:61"),
        .init(q: "Qual foi o primeiro milagre de Jesus?", opcoes: ["Água em vinho", "Andar sobre as águas", "Multiplicar pães"], certa: 0, ref: "João 2:11"),
        .init(q: "Quem construiu a arca?", opcoes: ["Abraão", "Noé", "Moisés"], certa: 1, ref: "Gênesis 6:14"),
        .init(q: "Qual o menor versículo da Bíblia (em português)?", opcoes: ["Jesus chorou", "Orai sem cessar", "Deus é amor"], certa: 0, ref: "João 11:35"),
        .init(q: "Quem foi lançado na cova dos leões?", opcoes: ["Daniel", "José", "Elias"], certa: 0, ref: "Daniel 6:16"),
        .init(q: "“Tudo posso naquele que me fortalece” está em:", opcoes: ["Romanos", "Filipenses", "Gálatas"], certa: 1, ref: "Filipenses 4:13"),
        .init(q: "Quantos discípulos Jesus escolheu?", opcoes: ["10", "12", "7"], certa: 1, ref: "Marcos 3:14"),
        .init(q: "Quem foi vendido pelos irmãos e virou governador do Egito?", opcoes: ["José", "Benjamim", "Jacó"], certa: 0, ref: "Gênesis 41:41"),
        .init(q: "Qual mar Moisés abriu?", opcoes: ["Mar Morto", "Mar Vermelho", "Mar da Galileia"], certa: 1, ref: "Êxodo 14:21"),
        .init(q: "Em que cidade Jesus nasceu?", opcoes: ["Nazaré", "Jerusalém", "Belém"], certa: 2, ref: "Mateus 2:1"),
        .init(q: "Qual é o fruto do Espírito que vem primeiro na lista?", opcoes: ["Alegria", "Amor", "Paz"], certa: 1, ref: "Gálatas 5:22"),
        .init(q: "Quem escreveu a maioria dos Salmos?", opcoes: ["Salomão", "Davi", "Asafe"], certa: 1, ref: "Salmos"),
        .init(q: "Qual mulher foi rainha e salvou seu povo?", opcoes: ["Rute", "Ester", "Débora"], certa: 1, ref: "Ester 4:14"),
        .init(q: "Quem andou sobre as águas com Jesus?", opcoes: ["Pedro", "Tomé", "André"], certa: 0, ref: "Mateus 14:29"),
        .init(q: "Qual é o último livro da Bíblia?", opcoes: ["Judas", "Apocalipse", "Malaquias"], certa: 1, ref: "Apocalipse"),
        .init(q: "Quantos dias Jesus jejuou no deserto?", opcoes: ["7", "40", "3"], certa: 1, ref: "Mateus 4:2"),
        .init(q: "Quem ressuscitou após 4 dias no túmulo?", opcoes: ["Lázaro", "Jairo", "Estêvão"], certa: 0, ref: "João 11:43-44"),
        .init(q: "“Deus amou o mundo de tal maneira…” está em:", opcoes: ["João 3:16", "Romanos 5:8", "1 João 4:8"], certa: 0, ref: "João 3:16"),
        .init(q: "Qual profeta foi levado ao céu num carro de fogo?", opcoes: ["Eliseu", "Elias", "Isaías"], certa: 1, ref: "2 Reis 2:11"),
        .init(q: "Quem traiu Jesus por 30 moedas de prata?", opcoes: ["Judas", "Pilatos", "Caifás"], certa: 0, ref: "Mateus 26:15"),
        .init(q: "Qual livro tem 150 capítulos?", opcoes: ["Provérbios", "Isaías", "Salmos"], certa: 2, ref: "Salmos"),
        .init(q: "Rute era de qual povo?", opcoes: ["Moabita", "Egípcia", "Filisteia"], certa: 0, ref: "Rute 1:4"),
        .init(q: "Quem recebeu os Dez Mandamentos?", opcoes: ["Arão", "Moisés", "Josué"], certa: 1, ref: "Êxodo 20"),
    ]
    @EnvironmentObject var agenda: AgendaStore
    @AppStorage("quizUltimo") private var ultimo = 0.0
    @AppStorage("quizSeguidos") private var seguidos = 0
    @AppStorage("quizAcertos") private var acertos = 0
    @State private var passo = 0
    @State private var escolha: Int?
    @State private var pontos = 0

    private var perguntas: [Pergunta] {
        let dia = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0
        var l = (0..<3).map { Self.banco[(dia * 3 + $0) % Self.banco.count] }
        // Pergunta pessoal: o versículo que você recebeu para um compromisso de hoje.
        if let c = agenda.hoje.first {
            let livroCerto = c.palavra.rotulo.components(separatedBy: " ").dropLast().joined(separator: " ")
            let outros = ["Salmos", "Isaías", "Provérbios", "Romanos", "João", "Mateus"].filter { $0 != livroCerto }.shuffled().prefix(2)
            let ops = ([livroCerto] + outros).sorted()
            l[2] = .init(q: "De qual livro é a palavra que Deus separou para “\(c.titulo)”?", opcoes: ops,
                         certa: ops.firstIndex(of: livroCerto) ?? 0, ref: c.palavra.rotulo)
        }
        return l
    }
    private var feitoHoje: Bool { ultimo > 0 && Calendar.current.isDateInToday(Date(timeIntervalSince1970: ultimo)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    selo("flame.fill", "\(seguidos)", "dias seguidos")
                    selo("checkmark.seal.fill", "\(acertos)", "acertos")
                    selo("medal.fill", medalha, "medalha")
                }
                if feitoHoje && passo == 0 {
                    Label("Quiz de hoje feito! Volte amanhã para manter a sequência.", systemImage: "checkmark.circle.fill")
                        .font(.headline).foregroundStyle(Tema.ouro)
                } else if passo < 3 {
                    let p = perguntas[passo]
                    Text("Pergunta \(passo + 1) de 3").font(.caption.weight(.heavy)).foregroundStyle(Experiencia.quiz.cores[0])
                    Text(p.q).font(.system(size: 21, weight: .bold, design: .serif))
                    ForEach(p.opcoes.indices, id: \.self) { i in
                        Button { responder(i) } label: {
                            HStack {
                                Text(p.opcoes[i]).font(.body.weight(.semibold))
                                Spacer()
                                if let e = escolha, i == p.certa { Image(systemName: "checkmark.circle.fill") }
                                else if escolha == i { Image(systemName: "xmark.circle.fill") }
                            }
                            .padding(14).foregroundStyle(cor(i, p).1)
                            .background(cor(i, p).0, in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain).disabled(escolha != nil)
                    }
                    if escolha != nil {
                        Text("📖 \(p.ref)").font(.callout).foregroundStyle(.secondary)
                        Button(passo < 2 ? "Próxima" : "Ver resultado") { withAnimation { escolha = nil; passo += 1; if passo == 3 { terminar() } } }
                            .buttonStyle(.borderedProminent).tint(Experiencia.quiz.cores[1])
                    }
                } else {
                    VStack(spacing: 8) {
                        Text("\(pontos) de 3").font(.system(size: 44, weight: .bold, design: .serif)).foregroundStyle(Tema.ouro)
                        Text(pontos == 3 ? "Perfeito! Você conhece a Palavra." : pontos == 2 ? "Muito bem, servo fiel!" : "Amanhã tem mais. Continue lendo!")
                            .font(.headline)
                    }.frame(maxWidth: .infinity)
                }
            }
            .padding()
        }
        .navigationTitle("Quiz da Palavra").navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(trigger: escolha) { _, n in
            guard let n else { return nil }
            return n == perguntas[min(passo, 2)].certa ? .success : .error
        }
    }

    private var medalha: String { seguidos >= 30 ? "Ouro" : seguidos >= 7 ? "Prata" : seguidos >= 3 ? "Bronze" : "—" }

    private func selo(_ i: String, _ v: String, _ t: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: i).foregroundStyle(Tema.ouro)
            Text(v).font(.headline)
            Text(t).font(.caption2).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 10).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private func cor(_ i: Int, _ p: Pergunta) -> (Color, Color) {
        guard let e = escolha else { return (Color.primary.opacity(0.06), .primary) }
        if i == p.certa { return (Color.green.opacity(0.75), .white) }
        if i == e { return (Color.red.opacity(0.7), .white) }
        return (Color.primary.opacity(0.04), .secondary)
    }

    private func responder(_ i: Int) {
        withAnimation(.snappy) { escolha = i }
        if i == perguntas[passo].certa { pontos += 1; acertos += 1 }
    }

    private func terminar() {
        let cal = Calendar.current
        let ontem = ultimo > 0 && cal.isDateInYesterday(Date(timeIntervalSince1970: ultimo))
        seguidos = ontem ? seguidos + 1 : 1
        ultimo = Date.now.timeIntervalSince1970
    }
}
