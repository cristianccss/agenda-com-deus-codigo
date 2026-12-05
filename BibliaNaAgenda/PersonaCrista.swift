import SwiftUI

// Persona cristã: vai se formando com os gestos da pessoa (presença, leitura, envio, oração e quiz).
// Cada traço tem 4 níveis com um apelido bíblico. O traço mais forte dá o apelido principal.
// Os mesmos gestos alimentam o cérebro: cada gesto reforça os livros da Bíblia ligados a ele
// e a IA recebe o apelido e o traço forte para escrever o "por que ler agora".

struct TracoCristao: Identifiable {
    let id: String
    let nome: String
    let icone: String
    let pontos: Int
    let apelidos: [String]       // 4 níveis
    let explica: String
    let comoGanha: [(String, String)]   // gesto, pontos
    static let metas = [3, 12, 30, 60]

    var nivel: Int { Self.metas.lastIndex(where: { pontos >= $0 }).map { $0 + 1 } ?? 0 }
    var apelido: String { apelidos[max(0, nivel - 1)] }
    /// 0 a 1 até o próximo nível.
    var progresso: Double {
        let n = nivel
        if n >= 4 { return 1 }
        let de = n == 0 ? 0 : Self.metas[n - 1], ate = Self.metas[n]
        return Double(pontos - de) / Double(ate - de)
    }
    var faltam: Int { nivel >= 4 ? 0 : Self.metas[nivel] - pontos }
}

@MainActor
enum PersonaCrista {
    static var tracos: [TracoCristao] {
        let quiz = UserDefaults.standard.integer(forKey: "jogo.quiz.pontos") / 5
        let g = Gestos.ler().n
        func t(_ x: Gesto) -> Int { g[x.rawValue] ?? 0 }
        return [
            TracoCristao(id: "oracao", nome: "Oração", icone: "hands.and.sparkles.fill", pontos: t(.oracao),
                         apelidos: ["Joelho dobrado", "Intercessor", "Guerreiro de oração", "Atalaia de Deus"],
                         explica: "Cresce quando você acende uma vela ou escreve uma oração.",
                         comoGanha: [("Acender uma vela", "+1"), ("Escrever uma oração no Livro", "+1")]),
            TracoCristao(id: "leitura", nome: "Palavra", icone: "book.fill", pontos: t(.leitura) + quiz,
                         apelidos: ["Sementinha da Palavra", "Bereano", "Escriba fiel", "Coração de Esdras"],
                         explica: "Cresce quando você abre e lê as palavras e acerta o quiz.",
                         comoGanha: [("Abrir e ler a palavra de um compromisso", "+1"), ("Ler mais (\"Leia mais\")", "+1"), ("5 acertos no quiz", "+1")]),
            TracoCristao(id: "presenca", nome: "Comunhão", icone: "building.columns.fill", pontos: t(.presenca) * 3,
                         apelidos: ["Ovelha do rebanho", "Peregrino de Emaús", "Coluna da casa", "Pedra viva"],
                         explica: "Cresce quando você toca \"Eu fui\" no culto.",
                         comoGanha: [("Tocar \"Eu fui\" no compromisso do culto", "+3")]),
            TracoCristao(id: "envio", nome: "Missão", icone: "paperplane.fill", pontos: t(.envio) * 2,
                         apelidos: ["Semeador", "Mensageiro", "Evangelista", "Luz do mundo"],
                         explica: "Cresce quando você envia uma palavra para alguém.",
                         comoGanha: [("Enviar uma palavra pelo WhatsApp", "+2")]),
            TracoCristao(id: "caridade", nome: "Caridade", icone: "heart.circle.fill", pontos: t(.caridade) * 2,
                         apelidos: ["Mão estendida", "Bom samaritano", "Servo de todos", "Coração de Dorcas"],
                         explica: "Cresce quando você anota no Diário de gestos de amor o bem que fez.",
                         comoGanha: [("Anotar um gesto de amor no Diário (pelos outros, pela igreja, pela comunidade ou pela humanidade)", "+2")])
        ]
    }

    /// Nível total: soma dos níveis dos 5 traços (0 a 20). O objetivo é chegar a 20.
    static let nivelMaximo = 20
    static var nivelTotal: Int { tracos.reduce(0) { $0 + $1.nivel } }
    static let objetivo = "Servo bom e fiel"
    static let objetivoRef = "Muito bem, servo bom e fiel. Entra no gozo do teu senhor. (Mateus 25:21)"

    static var forte: TracoCristao? { forte(em: tracos) }
    static func forte(em l: [TracoCristao]) -> TracoCristao? {
        let t = l.max { $0.pontos < $1.pontos }
        return (t?.pontos ?? 0) > 0 ? t : nil
    }

    /// Apelido principal: o do traço mais forte. Quem ainda não fez gestos é "Recém-chegado".
    static var apelido: String { forte?.apelido ?? "Recém-chegado à jornada" }

    /// Livros que cada gesto reforça no cérebro.
    static func livros(_ g: Gesto) -> [String: Double] {
        switch g {
        case .oracao: ["PSA": 0.04, "MAT": 0.03, "PHP": 0.03, "1TH": 0.02]
        case .leitura: ["PRO": 0.03, "JHN": 0.03, "ROM": 0.03, "PSA": 0.02]
        case .presenca: ["ACT": 0.04, "HEB": 0.03, "EPH": 0.03]
        case .envio: ["MRK": 0.03, "ACT": 0.03, "ROM": 0.02, "2CO": 0.02]
        case .caridade: ["JAS": 0.04, "LUK": 0.03, "1JN": 0.03, "ISA": 0.02]
        }
    }

    /// Para a IA: quem a pessoa está se tornando.
    static var resumoParaIA: String {
        guard let f = forte else { return "começando a caminhada" }
        return "\(f.apelido) (mais forte em \(f.nome.lowercased()))"
    }
}

/// Meta do dia: "Altar aceso". Cada dia com pelo menos 1 gesto mantém o fogo.
/// Graça: 1 dia sem gesto por semana é perdoado (não quebra a sequência).
@MainActor
enum Altar {
    static let chave = "altar.dias.v1"
    static let chaveRecorde = "altar.recorde"
    private static func dia(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static var dias: Set<String> { Set(UserDefaults.standard.stringArray(forKey: chave) ?? []) }
    static var acesoHoje: Bool { dias.contains(dia(.now)) }

    /// Dias seguidos (contando a graça). Se hoje ainda não teve gesto, conta até ontem.
    static var sequencia: Int {
        let ds = dias, cal = Calendar.current, iso = Calendar(identifier: .iso8601)
        var primeiro = true
        var d = acesoHoje ? Date.now : cal.date(byAdding: .day, value: -1, to: .now)!
        var n = 0
        var gracaUsada = Set<String>()
        for _ in 0..<400 {
            if ds.contains(dia(d)) { n += 1 }
            else {
                let w = iso.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
                let k = "\(w.yearForWeekOfYear ?? 0)-\(w.weekOfYear ?? 0)"
                if n > 0 || primeiro, !gracaUsada.contains(k) { gracaUsada.insert(k) } else { break }
            }
            primeiro = false
            d = cal.date(byAdding: .day, value: -1, to: d)!
        }
        return n
    }
    static var recorde: Int { max(UserDefaults.standard.integer(forKey: chaveRecorde), sequencia) }

    /// Chamado a cada gesto: no primeiro gesto do dia acende o altar e avisa.
    static func acender() {
        guard !acesoHoje else { return }
        var l = UserDefaults.standard.stringArray(forKey: chave) ?? []
        l.append(dia(.now))
        if l.count > 800 { l.removeFirst(l.count - 800) }
        UserDefaults.standard.set(l, forKey: chave)
        let n = sequencia
        if n > UserDefaults.standard.integer(forKey: chaveRecorde) { UserDefaults.standard.set(n, forKey: chaveRecorde) }
        AgendaStore.shared.aviso = n <= 1 ? "🔥 Altar aceso hoje! Volte amanhã para manter o fogo."
            : "🔥 Altar aceso há \(n) dias seguidos!"
    }
}

/// Faixa do altar na caixa da persona.
struct FaixaAltar: View {
    let dias: Int
    let aceso: Bool
    let recorde: Int
    @State private var pulsa = false
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "flame.fill").font(.system(size: 30))
                .foregroundStyle(aceso ? AnyShapeStyle(LinearGradient(colors: [.yellow, .orange, .red], startPoint: .top, endPoint: .bottom))
                                       : AnyShapeStyle(Color.white.opacity(0.3)))
                .scaleEffect(aceso && pulsa ? 1.12 : 1)
                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulsa)
            VStack(alignment: .leading, spacing: 2) {
                Text(dias == 0 ? "Acenda o altar hoje" : "Altar aceso há \(dias) \(dias == 1 ? "dia" : "dias")")
                    .font(.headline).foregroundStyle(.white)
                Text(aceso ? "Hoje já está aceso. Volte amanhã!" : "Faça 1 gesto hoje para não apagar o fogo.")
                    .font(.caption).foregroundStyle(aceso ? Tema.ouro : .orange)
            }
            Spacer(minLength: 0)
            if recorde > 1 {
                VStack(spacing: 0) {
                    Text("\(recorde)").font(.headline.monospacedDigit()).foregroundStyle(Tema.ouro)
                    Text("recorde").font(.caption2).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(aceso ? Color.orange.opacity(0.5) : .white.opacity(0.1), lineWidth: 1))
        .onAppear { pulsa = true }
        .accessibilityElement(children: .combine)
    }
}

/// Livro: caixa "Minha persona cristã" que vai se formando (apelido, 4 traços, próximo apelido).
struct SecaoMinhaJornadaLivro: View {
    @Environment(\.colorScheme) private var esquema
    @State private var perfil = Perfil.ler()
    @State private var abrir = false
    @State private var tracos: [TracoCristao] = []
    @State private var apareceu = false
    @State private var regras = false
    @State private var altar = (dias: 0, aceso: false, recorde: 0)
    private var nivelTotal: Int { tracos.reduce(0) { $0 + $1.nivel } }

    func caixa(_ t: String, _ icone: String, _ pontos: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icone).font(.title2).foregroundStyle(Tema.ouro)
            Text(t).font(.subheadline.bold()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            Text(pontos).font(.caption2).foregroundStyle(Tema.ouro.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tema.ouro.opacity(0.35), lineWidth: 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("A boa obra em mim")
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(esquema == .dark ? Tema.ouro : Tema.marinho)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Tema.ouro.opacity(0.18)).frame(width: 58, height: 58)
                            .scaleEffect(apareceu ? 1.08 : 0.92)
                            .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: apareceu)
                        Image(systemName: PersonaCrista.forte(em: tracos)?.icone ?? "sparkles").font(.title2).foregroundStyle(Tema.ouro)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("VOCÊ ESTÁ SE TORNANDO").font(.caption2.bold()).foregroundStyle(Tema.ouro.opacity(0.9))
                        Text(PersonaCrista.forte(em: tracos)?.apelido ?? "Recém-chegado à jornada").font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(.white)
                        if let p = perfil {
                            Text(p.nome).font(.caption).italic().foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
                FaixaAltar(dias: altar.dias, aceso: altar.aceso, recorde: altar.recorde)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label("Nível \(nivelTotal) de \(PersonaCrista.nivelMaximo)", systemImage: "crown.fill").font(.caption.bold()).foregroundStyle(Tema.ouro)
                        Spacer()
                        Text("Meta: \(PersonaCrista.objetivo)").font(.caption2.bold()).foregroundStyle(.white.opacity(0.85))
                    }
                    HStack(spacing: 3) {
                        ForEach(0..<PersonaCrista.nivelMaximo, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 2).fill(i < nivelTotal ? Tema.ouro : .white.opacity(0.14)).frame(height: 8)
                        }
                    }
                }
                .padding(10).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                ForEach(tracos) { t in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Label(t.nome, systemImage: t.icone).font(.caption.bold()).foregroundStyle(.white)
                            Spacer()
                            Text(t.nivel == 0 ? "faltam \(t.faltam)" : t.apelido).font(.caption2).foregroundStyle(Tema.ouro)
                        }
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.white.opacity(0.12))
                                Capsule().fill(LinearGradient(colors: [Tema.ouro.opacity(0.7), Tema.ouro], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(6, g.size.width * (apareceu ? t.progresso : 0)))
                            }
                        }.frame(height: 6)
                    }
                }
                Text("Oração, Palavra, Comunhão e Missão somam sozinhos pela agenda. Estes dois você faz aqui:")
                    .font(.caption2).foregroundStyle(.white.opacity(0.75))
                HStack(spacing: 10) {
                    NavigationLink { TelaJornada(jornada: .quiz) } label: {
                        caixa("Quiz da Palavra", "questionmark.bubble.fill", "+1 a cada 5 acertos")
                    }.buttonStyle(.plain)
                    NavigationLink { DiarioCaridadeView() } label: {
                        caixa("Gestos de amor", "heart.circle.fill", "+2 por gesto")
                    }.buttonStyle(.plain)
                }
                Button { regras = true } label: {
                    Label("Como Deus completa a obra", systemImage: "hammer.fill").font(.subheadline.bold())
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Tema.ouro, in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(Tema.marinho)
                }.buttonStyle(.plain)
                Button { abrir = true } label: {
                    Label(perfil == nil ? "Fazer o teste de 8 perguntas" : "Refazer o teste de 8 perguntas", systemImage: "arrow.clockwise")
                        .font(.caption.bold())
                }.tint(Tema.ouro)
            }
            .padding(16)
            .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
        }
        .onAppear {
            tracos = PersonaCrista.tracos
            altar = (Altar.sequencia, Altar.acesoHoje, Altar.recorde)
            withAnimation(.spring(duration: 1.2).delay(0.2)) { apareceu = true }
        }
        .sheet(isPresented: $regras) { RegrasDoJogo(tracos: tracos) }
        .fullScreenCover(isPresented: $abrir, onDismiss: { perfil = Perfil.ler() }) {
            JornadaView().environmentObject(AgendaStore.shared)
        }
    }
}

/// Explica o jogo: objetivo, como ganha pontos, os apelidos de cada traço e as jornadas.
struct RegrasDoJogo: View {
    let tracos: [TracoCristao]
    @Environment(\.dismiss) private var fechar
    private var nivelTotal: Int { tracos.reduce(0) { $0 + $1.nivel } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Objetivo
                    VStack(spacing: 8) {
                        Image(systemName: "hands.and.sparkles.fill").font(.system(size: 44)).foregroundStyle(Tema.ouro)
                        Text("A boa obra em mim").font(.system(size: 24, weight: .bold, design: .serif)).foregroundStyle(.white)
                        Text("Deus começou uma boa obra em você. A cada gesto ela cresce, até os 5 traços chegarem ao nível mais alto: \(PersonaCrista.objetivo).")
                            .font(.subheadline).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.85))
                        Text("Aquele que começou a boa obra em vós há de completá-la até o dia de Cristo Jesus. (Filipenses 1:6)").font(.caption).italic().multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.75))
                        Text(PersonaCrista.objetivoRef).font(.caption).italic().multilineTextAlignment(.center).foregroundStyle(Tema.ouro)
                        Text("Você está no nível \(nivelTotal) de \(PersonaCrista.nivelMaximo)").font(.headline).foregroundStyle(.white).padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity).padding(18)
                    .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 18))

                    passo("🔥", "Mantenha o altar aceso", "Faça pelo menos 1 gesto por dia e veja os dias seguidos subirem. Se falhar 1 dia na semana, a graça perdoa e o fogo não apaga.")
                    passo("1", "Faça gestos de fé no dia a dia", "Ir ao culto, ler a palavra, orar, enviar palavras e fazer o bem a alguém. Cada gesto vale pontos.")
                    passo("2", "Os pontos sobem 5 traços", "Oração, Palavra, Comunhão, Missão e Caridade. Cada traço tem 4 níveis, e cada nível dá um apelido novo.")
                    passo("3", "O traço mais forte vira seu apelido", "É quem você está se tornando. Ele muda conforme você cresce.")
                    passo("4", "Chegue ao nível 20", "Os 5 traços no nível 4 = \(PersonaCrista.objetivo). Essa é a obra completa.")

                    ForEach(tracos) { t in traco(t) }

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Jornadas da Fé", systemImage: "map.fill").font(.headline).foregroundStyle(Tema.ouro)
                        Text("São 5 histórias da Bíblia (Emaús, Armadura de Deus, Sementes, Muralhas de Jericó e o Quiz). Os mesmos gestos que sobem seus traços também avançam as jornadas e liberam conquistas. Estão no Livro, no botão \"Jornadas da Fé\".")
                            .font(.subheadline)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))

                    Text("Bônus: cada gesto também ensina o app a escolher a palavra certa para você.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("A boa obra em mim").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Entendi") { fechar() } } }
        }
        .tint(Tema.ouro)
    }

    func passo(_ n: String, _ t: String, _ d: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(n).font(.headline).foregroundStyle(Tema.marinho).frame(width: 30, height: 30).background(Tema.ouro, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.subheadline.bold())
                Text(d).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    func traco(_ t: TracoCristao) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(t.nome, systemImage: t.icone).font(.headline).foregroundStyle(Tema.ouro)
                Spacer()
                Text("\(t.pontos) pontos").font(.caption.bold().monospacedDigit()).foregroundStyle(.secondary)
            }
            ForEach(Array(t.comoGanha.enumerated()), id: \.offset) { _, g in
                HStack {
                    Text(g.0).font(.footnote)
                    Spacer()
                    Text(g.1).font(.footnote.bold()).foregroundStyle(Tema.ouro)
                }
            }
            Divider()
            ForEach(0..<4, id: \.self) { i in
                HStack(spacing: 8) {
                    Image(systemName: t.nivel > i ? "checkmark.seal.fill" : "lock.fill")
                        .foregroundStyle(t.nivel > i ? Tema.ouro : .secondary).frame(width: 20)
                    Text("Nível \(i + 1): \(t.apelidos[i])").font(.footnote.weight(t.nivel == i + 1 ? .bold : .regular))
                    Spacer()
                    Text("\(TracoCristao.metas[i]) pts").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            if t.nivel < 4 {
                Text("Faltam \(t.faltam) pontos para \"\(t.apelidos[t.nivel])\".").font(.caption.bold()).foregroundStyle(Tema.ouro)
            }
        }
        .padding(14)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
