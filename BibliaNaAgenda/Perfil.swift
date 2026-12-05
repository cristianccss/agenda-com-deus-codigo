import SwiftUI
import WebKit
#if canImport(FoundationModels)
import FoundationModels
#endif

// "Sua jornada com Deus": teste de 8 perguntas na primeira entrada (e em Ajustes).
// Descobre o momento do coração, a fé, a entrega, o conhecimento da Bíblia, o que a pessoa quer aprender
// e o jeito que ela gosta de ouvir. O resultado calibra o cérebro (livros e tons de partida) junto com a agenda dela.
// Nos iPhones com Apple Intelligence, a IA do próprio aparelho reescreve o "por que ler agora" nesse tom.

struct Perfil: Codable, Equatable {
    var coracao = ""          // paz, ansioso, cansado, triste, grato
    var fe = 3                // 1 a 5
    var entrega = 3           // 1 a 5 (vida de oração)
    var conhecimento = 2      // 1 a 4
    var precisa = ""          // consolo, forca, sabedoria, esperanca
    var voz = ""              // carinho, direto, profundo
    var aprender: [String] = []
    var igreja = ""           // sempre, asvezes, nao
    var feitoEm = Date.now

    static let chave = "perfil.v1"
    static func ler() -> Perfil? {
        guard let d = UserDefaults.standard.data(forKey: chave) else { return nil }
        return try? JSONDecoder().decode(Perfil.self, from: d)
    }
    func gravar() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.chave) }
        // Iniciante recebe mais as passagens escolhidas à mão; quem estuda a fundo recebe mais variedade.
        UserDefaults.standard.set([0.55, 0.45, 0.3, 0.15][max(0, min(3, conhecimento - 1))], forKey: "perfil.bonusAncora")
    }

    /// Monta o perfil com as respostas das 8 perguntas, grava e calibra o cérebro.
    @discardableResult
    static func montar(_ respostas: [Int: Set<String>]) -> Perfil {
        var p = Perfil()
        func um(_ i: Int) -> String { respostas[i]?.first ?? "" }
        p.coracao = um(0); p.fe = Int(um(1)) ?? 3; p.entrega = Int(um(2)) ?? 3; p.conhecimento = Int(um(3)) ?? 2
        p.precisa = um(4); p.voz = um(5); p.aprender = Array(respostas[6] ?? []); p.igreja = um(7)
        p.gravar()
        let s = p.semente()
        Gosto.semear(livros: s.livros, tons: s.tons)
        UserDefaults.standard.set(Date.now, forKey: "perfil.calibradoEm")
        Metricas.usar("jornada.concluida")
        return p
    }

    /// Nome do jeito de ouvir Deus (aparece no resultado e no ADM).
    var nome: String {
        switch precisa {
        case "consolo": return "Coração que descansa no colo do Pai"
        case "forca": return "Guerreiro de fé"
        case "sabedoria": return "Buscador de sabedoria"
        default: return "Semeador de esperança"
        }
    }
    var versiculoDoPerfil: (String, String) {
        switch precisa {
        case "consolo": return ("Vinde a mim, todos os que estais cansados e sobrecarregados, e eu vos aliviarei.", "Mateus 11:28")
        case "forca": return ("Tudo posso naquele que me fortalece.", "Filipenses 4:13")
        case "sabedoria": return ("Se algum de vós tem falta de sabedoria, peça-a a Deus, que a todos dá liberalmente.", "Tiago 1:5")
        default: return ("Porque eu bem sei os pensamentos que penso de vós, pensamentos de paz, e não de mal, para vos dar o fim que esperais.", "Jeremias 29:11")
        }
    }
    var tomDaVoz: String {
        switch voz {
        case "direto": return "direto, firme e encorajador, frases curtas"
        case "profundo": return "profundo e meditativo, convidando a pensar na Palavra"
        default: return "carinhoso e acolhedor, como um abraço"
        }
    }

    /// Livros e tons de partida para o cérebro.
    func semente() -> (livros: [String: Double], tons: [String: Double]) {
        var l: [String: Double] = [:]
        func soma(_ d: [String: Double]) { for (k, v) in d { l[k, default: 0] += v } }
        switch precisa {
        case "consolo": soma(["PSA": 1.2, "ISA": 0.8, "MAT": 0.6, "2CO": 0.6, "JHN": 0.5])
        case "forca": soma(["JOS": 1.0, "PHP": 1.0, "ISA": 0.8, "EPH": 0.6, "DEU": 0.5])
        case "sabedoria": soma(["PRO": 1.2, "JAS": 1.0, "COL": 0.5, "ECC": 0.4])
        default: soma(["ROM": 0.9, "JER": 0.8, "HEB": 0.7, "PSA": 0.6, "LAM": 0.4])
        }
        switch coracao {
        case "ansioso": soma(["PHP": 0.5, "MAT": 0.4, "1PE": 0.4])
        case "triste": soma(["PSA": 0.6, "JHN": 0.3, "REV": 0.2])
        case "cansado": soma(["MAT": 0.5, "ISA": 0.5])
        case "grato": soma(["PSA": 0.6, "1TH": 0.3])
        default: soma(["JHN": 0.3, "PSA": 0.3])
        }
        let porTema: [String: [String: Double]] = [
            "orar": ["MAT": 0.5, "PHP": 0.4, "1TH": 0.4, "LUK": 0.4], "confiar": ["PSA": 0.5, "PRO": 0.4, "ISA": 0.4],
            "paz": ["JHN": 0.6, "PHP": 0.6, "ISA": 0.4], "decisoes": ["PRO": 0.6, "JAS": 0.6],
            "familia": ["EPH": 0.5, "COL": 0.5, "PRO": 0.4], "perdoar": ["COL": 0.5, "1JN": 0.5, "MAT": 0.4, "EPH": 0.4],
            "proposito": ["JER": 0.5, "ROM": 0.5, "EPH": 0.4], "prosperar": ["DEU": 0.5, "2CO": 0.4, "MAL": 0.4, "PRO": 0.3]]
        for a in aprender { soma(porTema[a] ?? [:]) }
        let t: [String: Double] = voz == "direto" ? ["incentivo": 1.0] : voz == "profundo" ? ["inspiracao": 1.0]
            : ["conforto": 0.8, "amor": 0.6]
        return (l, t)
    }
}

/// Uma pergunta do teste.
struct PerguntaFe {
    let titulo: String
    let sub: String
    let opcoes: [(id: String, texto: String, icone: String)]
    var varias = false
}

let perguntasFe: [PerguntaFe] = [
    PerguntaFe(titulo: "Como está seu coração hoje?", sub: "Seja sincero. Deus já sabe, e o app vai cuidar disso.",
             opcoes: [("paz", "Em paz", "leaf.fill"), ("ansioso", "Ansioso", "wind"), ("cansado", "Cansado", "moon.zzz.fill"),
                      ("triste", "Triste", "cloud.rain.fill"), ("grato", "Grato e alegre", "sun.max.fill")]),
    PerguntaFe(titulo: "Quanto você sente Deus perto no seu dia a dia?", sub: "Sua fé hoje, sem julgamento.",
             opcoes: [("5", "Sempre perto", "flame.fill"), ("4", "Na maioria dos dias", "sparkles"), ("3", "Às vezes", "cloud.sun.fill"),
                      ("2", "Estou buscando", "magnifyingglass"), ("1", "Me sinto distante", "mountain.2.fill")]),
    PerguntaFe(titulo: "Com que frequência você ora?", sub: "Sua entrega a Deus.",
             opcoes: [("5", "Várias vezes ao dia", "hands.sparkles.fill"), ("4", "Todo dia", "sunrise.fill"),
                      ("3", "Algumas vezes por semana", "calendar"), ("2", "Quando a vida aperta", "exclamationmark.heart.fill"),
                      ("1", "Quase nunca", "hourglass")]),
    PerguntaFe(titulo: "Como você conhece a Bíblia?", sub: "Para a Palavra chegar na medida certa.",
             opcoes: [("1", "Estou começando", "leaf"), ("2", "Conheço as histórias principais", "book.closed.fill"),
                      ("3", "Leio sempre", "book.fill"), ("4", "Estudo a fundo", "books.vertical.fill")]),
    PerguntaFe(titulo: "Quando a vida aperta, o que você precisa ouvir?", sub: "A voz que mais toca você.",
             opcoes: [("consolo", "Um abraço de Deus", "heart.fill"), ("forca", "Coragem para seguir", "shield.fill"),
                      ("sabedoria", "Direção clara", "signpost.right.fill"), ("esperanca", "As promessas de Deus", "rainbow")]),
    PerguntaFe(titulo: "Como você gosta que falem com você?", sub: "O jeito das palavras do app.",
             opcoes: [("carinho", "Com carinho", "heart.text.square.fill"), ("direto", "Direto ao ponto", "bolt.fill"),
                      ("profundo", "Profundo, para meditar", "water.waves")]),
    PerguntaFe(titulo: "O que você quer aprender com Deus agora?", sub: "Escolha quantas quiser.",
             opcoes: [("orar", "Orar melhor", "hands.sparkles"), ("confiar", "Confiar mais", "figure.walk"),
                      ("paz", "Ter paz", "dove.fill"), ("decisoes", "Sabedoria nas decisões", "arrow.triangle.branch"),
                      ("familia", "Família abençoada", "house.fill"), ("perdoar", "Perdoar", "hand.raised.fill"),
                      ("proposito", "Meu propósito", "scope"), ("prosperar", "Prosperar com fidelidade", "chart.line.uptrend.xyaxis")],
             varias: true),
    PerguntaFe(titulo: "Você frequenta uma igreja?", sub: "Para lembrar do que é importante para você.",
             opcoes: [("sempre", "Sim, toda semana", "building.columns.fill"), ("asvezes", "Às vezes", "building.columns"),
                      ("nao", "Não no momento", "house")]),
]

/// Tela do teste, uma pergunta por vez, com resultado e calibração pela agenda.
struct JornadaView: View {
    @Environment(\.dismiss) private var dispensar
    /// Na primeira abertura (antes da tela de cobrança) quem fecha é o App, não um fullScreenCover.
    var aoTerminar: (() -> Void)? = nil
    private func fechar() { if let aoTerminar { aoTerminar() } else { dispensar() } }
    @EnvironmentObject var agenda: AgendaStore
    @State private var passo = 0
    @State private var respostas: [Int: Set<String>] = [:]
    @State private var perfil: Perfil?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if let perfil { resultado(perfil) } else { pergunta(perguntasFe[passo]) }
        }
        .tint(Tema.ouro)
        .animation(.snappy, value: passo)
        .animation(.snappy, value: perfil)
    }

    private func pergunta(_ q: PerguntaFe) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                if passo > 0 { Button { passo -= 1 } label: { Image(systemName: "chevron.left").font(.headline) } }
                ProgressView(value: Double(passo + 1), total: Double(perguntasFe.count)).tint(Tema.ouro)
                Button("Depois") { fechar() }.font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
            Text("Sua jornada com Deus").font(.caption.bold()).foregroundStyle(Tema.ouro)
            Text(q.titulo).font(.system(size: 28, weight: .bold, design: .serif)).foregroundStyle(.white)
            Text(q.sub).font(.subheadline).foregroundStyle(.white.opacity(0.75))
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(q.opcoes, id: \.id) { o in
                        let marcado = respostas[passo, default: []].contains(o.id)
                        Button {
                            if q.varias {
                                if marcado { respostas[passo, default: []].remove(o.id) } else { respostas[passo, default: []].insert(o.id) }
                            } else {
                                respostas[passo] = [o.id]
                                avancar()
                            }
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: o.icone).font(.title3).frame(width: 30).foregroundStyle(Tema.ouro)
                                Text(o.texto).font(.headline).foregroundStyle(.white)
                                Spacer()
                                if marcado { Image(systemName: "checkmark.circle.fill").foregroundStyle(Tema.ouro) }
                            }
                            .padding(16)
                            .background(.white.opacity(marcado ? 0.16 : 0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.ouro.opacity(marcado ? 0.8 : 0), lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.selection, trigger: marcado)
                    }
                }
            }
            if q.varias {
                Button { avancar() } label: {
                    Text("Continuar").font(.headline).foregroundStyle(Tema.marinho)
                        .frame(maxWidth: .infinity, minHeight: 54).background(Tema.ouro, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .padding(22)
        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
        .id(passo)
    }

    private func avancar() {
        if passo < perguntasFe.count - 1 { passo += 1; return }
        let p = Perfil.montar(respostas)
        perfil = p
        Task { await agenda.atualizar() }
    }

    /// O que a agenda mostra da vida da pessoa (os 3 assuntos que mais aparecem).
    private var assuntosDaAgenda: [String] {
        var conta: [String: Int] = [:]
        for c in agenda.compromissos where c.palavra.categoriaID != "geral" { conta[c.palavra.categoriaNome, default: 0] += 1 }
        return conta.sorted { $0.value > $1.value }.prefix(3).map(\.key)
    }

    private func resultado(_ p: Perfil) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                CruzLatina().fill(Tema.ouro).frame(width: 26, height: 40)
                    .frame(width: 80, height: 80).background(Circle().fill(Tema.ouro.opacity(0.18))).padding(.top, 30)
                Text("Seu jeito de ouvir Deus").font(.caption.bold()).foregroundStyle(Tema.ouro)
                Text(p.nome).font(.system(size: 28, weight: .bold, design: .serif)).foregroundStyle(.white).multilineTextAlignment(.center)
                VStack(spacing: 6) {
                    Text("“\(p.versiculoDoPerfil.0)”").font(.body).fontDesign(.serif).italic().foregroundStyle(.white)
                    Text(p.versiculoDoPerfil.1).font(.footnote.bold()).foregroundStyle(Tema.ouro)
                }
                .multilineTextAlignment(.center).padding(18)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                VStack(spacing: 12) {
                    barra("Fé", p.fe, 5); barra("Entrega", p.entrega, 5); barra("Conhecimento da Palavra", p.conhecimento, 4)
                }
                .padding(18).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                let assuntos = assuntosDaAgenda
                Text(assuntos.isEmpty
                     ? "A partir de agora, cada palavra chega no tom \(p.tomDaVoz.components(separatedBy: ",").first ?? ""). E a cada dia o app aprende mais com você."
                     : "Na sua agenda vi muito \(assuntos.joined(separator: ", ")). As palavras vão chegar preparadas para isso, no tom \(p.tomDaVoz.components(separatedBy: ",").first ?? ""). E a cada dia o app aprende mais com você.")
                    .font(.callout).foregroundStyle(.white.opacity(0.88)).multilineTextAlignment(.center)
                if IAPalavra.disponivel {
                    Label("A inteligência do seu iPhone vai escrever cada palavra do seu jeito.", systemImage: "sparkles")
                        .font(.footnote.bold()).foregroundStyle(Tema.ouro).multilineTextAlignment(.center)
                }
                ShareLink(item: "Fiz o teste “Sua jornada com Deus”: sou \(p.nome).\n\n“\(p.versiculoDoPerfil.0)” — \(p.versiculoDoPerfil.1)\n\n\(Convite.texto)") {
                    Label("Compartilhar meu resultado", systemImage: "square.and.arrow.up").font(.subheadline.bold())
                }
                Button { fechar() } label: {
                    Text("Começar minha jornada").font(.headline).foregroundStyle(Tema.marinho)
                        .frame(maxWidth: .infinity, minHeight: 56).background(Tema.ouro, in: RoundedRectangle(cornerRadius: 16))
                }
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 24)
        }
    }

    private func barra(_ nome: String, _ v: Int, _ max: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(nome).font(.subheadline.bold()).foregroundStyle(.white); Spacer()
                Text("\(v) de \(max)").font(.caption).foregroundStyle(.white.opacity(0.7)) }
            ProgressView(value: Double(v), total: Double(max)).tint(Tema.ouro)
        }
    }
}

/// IA do próprio iPhone (Apple Intelligence): reescreve o "por que ler agora" no tom da pessoa.
/// Sem Apple Intelligence, o app segue com o aprendizado de máquina do cérebro (gosto + perfil).
enum IAPalavra {
    static var disponivel: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }

    static func porque(titulo: String, palavra: Palavra, perfil: Perfil?, voz: String) async -> String? {
        #if canImport(FoundationModels)
        guard #available(iOS 26.0, *), disponivel else { return nil }
        var p = perfil ?? Perfil()
        p.voz = voz
        let instrucoes = """
        Você é um pastor evangélico acolhedor que escreve para uma pessoa antes de um compromisso da agenda dela.
        Escreva em português do Brasil, falando com ela por "você", em 1 ou 2 frases (no máximo 200 caracteres).
        Ligue o versículo ao compromisso de forma concreta e mostre como Deus fala com ela neste momento.
        Tom: \(p.tomDaVoz). Não cite outros versículos, não invente fatos, não use aspas, sem clichês.
        """
        let pedido = """
        Compromisso: \(titulo)
        Versículo (\(palavra.rotulo)): \(palavra.texto)
        Coração dela agora: \(p.coracao.isEmpty ? "não informado" : p.coracao)
        O que ela quer aprender com Deus: \(p.aprender.isEmpty ? "confiar mais" : p.aprender.joined(separator: ", "))
        Caminhada dela no app: \(await PersonaCrista.resumoParaIA)
        Escreva só o texto.
        """
        do {
            let sessao = LanguageModelSession(instructions: instrucoes)
            let r = try await sessao.respond(to: pedido)
            let t = r.content.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”")))
            return (20...280).contains(t.count) ? t : nil
        } catch { return nil }
        #else
        return nil
        #endif
    }
}

/// Calibra o jeito de falar pelo impacto: cada "por que ler agora" escrito pela IA guarda a voz usada;
/// os sinais da pessoa (leu mais, mandou, respondeu, pediu outra) somam pontos para essa voz.
/// 8 em cada 10 vezes usa a voz que mais tocou; 2 em 10 experimenta outra (para seguir aprendendo).
enum Voz {
    static let todas = ["carinho", "direto", "profundo"]
    private static let chavePontos = "voz.pontos", chaveUsada = "voz.usada"

    static func escolher(perfil: Perfil?, semente: String) -> String {
        let u = UserDefaults.standard
        let pontos = u.dictionary(forKey: chavePontos) as? [String: Double] ?? [:]
        let base = perfil?.voz.isEmpty == false ? perfil!.voz : "carinho"
        var nota: [String: Double] = [:]
        for v in todas { nota[v] = (pontos[v] ?? 0) + (v == base ? 1.0 : 0) }
        let h = semente.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        if h % 10 < 2 { return todas[Int(h / 10 % UInt64(todas.count))] }   // explora
        return nota.max { $0.value < $1.value }?.key ?? base
    }

    static func marcar(_ voz: String, ref: String) {
        var usada = UserDefaults.standard.dictionary(forKey: chaveUsada) as? [String: String] ?? [:]
        usada[ref] = voz
        if usada.count > 400 { usada = Dictionary(uniqueKeysWithValues: usada.suffix(300).map { ($0.key, $0.value) }) }
        UserDefaults.standard.set(usada, forKey: chaveUsada)
    }

    static func registrar(_ s: Sinal, _ p: Palavra) {
        let u = UserDefaults.standard
        guard let voz = (u.dictionary(forKey: chaveUsada) as? [String: String])?[p.referencia] else { return }
        var pontos = u.dictionary(forKey: chavePontos) as? [String: Double] ?? [:]
        pontos[voz, default: 0] += s.peso * 0.3
        u.set(pontos, forKey: chavePontos)
    }

    static var pontos: [String: Double] { UserDefaults.standard.dictionary(forKey: chavePontos) as? [String: Double] ?? [:] }

    static func tom(_ voz: String) -> String {
        var p = Perfil(); p.voz = voz; return p.tomDaVoz
    }
}

// MARK: ADM

/// ADM: o perfil da pessoa, o que o cérebro aprendeu e a voz que mais toca.
struct AdmJornada: View {
    var body: some View {
        let p = Perfil.ler()
        let g = Gosto.ler()
        VStack(alignment: .leading, spacing: 8) {
            if let p {
                Text(p.nome).font(.headline)
                Text("Coração: \(p.coracao) · Fé \(p.fe)/5 · Entrega \(p.entrega)/5 · Conhecimento \(p.conhecimento)/4").font(.caption)
                Text("Precisa ouvir: \(p.precisa) · Voz escolhida: \(p.voz) · Igreja: \(p.igreja)").font(.caption)
                Text("Quer aprender: \(p.aprender.joined(separator: ", "))").font(.caption)
            } else {
                Text("A pessoa ainda não fez o teste “Sua jornada com Deus”.").font(.caption)
            }
            Divider()
            Text("Sinais aprendidos: \(g.sinais)").font(.caption.bold())
            Text("Livros que mais tocam: " + g.livrosPreferidos.map { "\($0.0) \(String(format: "%.1f", $0.1))" }.joined(separator: " · ")).font(.caption)
            Text("Voz que mais toca: " + Voz.pontos.sorted { $0.value > $1.value }.map { "\($0.key) \(String(format: "%.1f", $0.value))" }.joined(separator: " · ")).font(.caption)
            Text("Apple Intelligence: \(IAPalavra.disponivel ? "ligada (escreve o “por que ler agora”)" : "não disponível neste iPhone (usa o aprendizado de máquina)")").font(.caption)
            Text("Pacote de conteúdo: \(UserDefaults.standard.string(forKey: "pacote.versao") ?? "nenhum ainda") · versículos no banco: \(Cerebro.compartilhado.totalVersiculos)").font(.caption)
            Text("Não repete versículo por 90 dias · \(Vistos.ler().quando.count) já mostrados").font(.caption)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// ADM: Top 20 gospel do Brasil ao vivo (lista pública da Apple, refeita todo dia pelas vendas e reproduções).
/// Cada música tem "Ouvir no Spotify" (abre a busca da música no Spotify da pessoa).
struct MusicaRanking: Identifiable {
    let id: Int
    let nome: String
    let artista: String
    let capa: URL?
}

struct RankingGospel: View {
    @State private var musicas: [MusicaRanking] = []
    @State private var atualizado = ""
    @State private var falhou = false
    @State var todas = false
    @Environment(\.openURL) private var abrir

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if musicas.isEmpty {
                if falhou {
                    Button("Sem internet? Tentar de novo") { Task { await carregar() } }.font(.footnote)
                } else { ProgressView().frame(maxWidth: .infinity) }
            }
            ForEach(todas ? musicas : Array(musicas.prefix(5))) { m in
                HStack(spacing: 10) {
                    Text("\(m.id)").font(.caption.bold().monospacedDigit()).foregroundStyle(m.id <= 3 ? Tema.ouro : .secondary).frame(width: 22)
                    AsyncImage(url: m.capa) { i in i.resizable().scaledToFill() } placeholder: { Color.secondary.opacity(0.15) }
                        .frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.nome).font(.footnote.weight(.semibold)).lineLimit(1)
                        Text(m.artista).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button { ouvir(m) } label: {
                        Label("Spotify", systemImage: "play.circle.fill").font(.caption2.bold())
                    }
                    .buttonStyle(.borderedProminent).tint(Tema.ouro).controlSize(.small)
                    .accessibilityLabel("Ouvir \(m.nome) no Spotify")
                }
            }
            if musicas.count > 5 {
                Button(todas ? "Ver só as 5 primeiras" : "Ver as 20") { withAnimation { todas.toggle() } }
                    .font(.footnote.bold()).foregroundStyle(Tema.ouro).frame(maxWidth: .infinity)
            }
            Text("Fonte: Top Músicas Gospel Brasil da Apple, ao vivo\(atualizado.isEmpty ? "" : " (atualizado \(atualizado))"). O botão abre a música no Spotify.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .task { if musicas.isEmpty { await carregar() } }
        .refreshable { await carregar() }
    }

    func ouvir(_ m: MusicaRanking) {
        let q = "\(m.nome) \(m.artista)".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
        if let u = URL(string: "https://open.spotify.com/search/\(q)") { abrir(u) }
    }

    func carregar() async {
        falhou = false
        guard let url = URL(string: "https://itunes.apple.com/br/rss/topsongs/limit=20/genre=22/json"),
              let (d, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let feed = json["feed"] as? [String: Any],
              let itens = feed["entry"] as? [[String: Any]] else { falhou = true; return }
        func rotulo(_ o: Any?) -> String { (o as? [String: Any])?["label"] as? String ?? "" }
        musicas = itens.enumerated().map { i, e in
            let capas = e["im:image"] as? [[String: Any]] ?? []
            return MusicaRanking(id: i + 1, nome: rotulo(e["im:name"]), artista: rotulo(e["im:artist"]),
                                 capa: URL(string: capas.last?["label"] as? String ?? ""))
        }
        if let iso = rotulo(feed["updated"]).split(separator: "T").first {
            let p = iso.split(separator: "-"); if p.count == 3 { atualizado = "\(p[2])/\(p[1])" }
        }
    }
}

/// Player oficial do Spotify (página de incorporar) dentro do app.
struct SpotifyPlayer: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .clear
        w.load(URLRequest(url: url))
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) { if w.url?.path != url.path { w.load(URLRequest(url: url)) } }
}

/// Botão ao lado da Bíblia: Top 20 gospel ao vivo, cada música abre no Spotify.
struct TelaTopGospel: View {
    @Environment(\.dismiss) private var fechar
    var body: some View {
        NavigationStack {
            ScrollView { RankingGospel(todas: true).padding() }
                .navigationTitle("Top 20 gospel").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fechar") { fechar() } } }
        }
        .tint(Tema.ouro)
    }
}
