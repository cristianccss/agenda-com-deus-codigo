import Foundation
import NaturalLanguage

// Aprendizado do cérebro, todo no próprio iPhone (nada sai do aparelho):
// 1. Gosto: cada palavra mostrada ganha ou perde pontos pelo que a pessoa faz com ela
//    (lê o trecho maior, manda para alguém, responde bem o "Como foi?", pede "Outra palavra").
//    Os pontos vão para o versículo, o livro e o tom. Com o tempo, a escolha puxa para o que toca a pessoa.
// 2. Buscador: quando o título não bate com nenhuma palavra-chave, procura pelo sentido
//    (vetores de palavras do português da Apple) o tema mais parecido, para não cair no genérico.
// 3. Pacote mensal: versículos, frases e orações novas baixados do site uma vez por mês.

/// O que a pessoa fez com a palavra.
public enum Sinal: String, Sendable {
    case abriuAviso, leuMais, mandou, comoFoiBom, comoFoiDificil, guardou, outra

    var peso: Double {
        switch self {
        case .abriuAviso: return 0.3
        case .leuMais: return 0.8
        case .mandou: return 1.5
        case .guardou: return 1.2
        case .comoFoiBom: return 0.6
        case .comoFoiDificil: return 0.3   // a palavra acompanhou um momento duro: ainda é bom sinal
        case .outra: return -1.5
        }
    }
}

/// Memória de gosto da pessoa (pesos com esquecimento lento: o gosto de hoje pesa mais que o de 1 ano atrás).
public struct Gosto: Codable, Sendable {
    public var refs: [String: Double] = [:]
    public var livros: [String: Double] = [:]
    public var tons: [String: Double] = [:]
    public var sinais = 0
    var atualizado = Date.now

    public static let chave = "cerebro.gosto.v1"

    public static func ler() -> Gosto {
        guard let d = UserDefaults.standard.data(forKey: chave),
              let g = try? JSONDecoder().decode(Gosto.self, from: d) else { return Gosto() }
        return g
    }

    func gravar() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.chave) }
    }

    /// Quem mais quer saber dos sinais (o app usa para calibrar o jeito de falar).
    nonisolated(unsafe) public static var aoRegistrar: ((Sinal, Palavra) -> Void)?

    /// Registra um sinal sobre a palavra mostrada.
    public static func registrar(_ sinal: Sinal, _ p: Palavra) {
        aoRegistrar?(sinal, p)
        var g = ler()
        g.esquecer()
        let livro = String(p.referencia.prefix(3))
        g.refs[p.referencia, default: 0] += sinal.peso
        g.livros[livro, default: 0] += sinal.peso * 0.35
        g.tons[p.tom, default: 0] += sinal.peso * 0.2
        g.sinais += 1
        // Guarda só os 600 versículos com mais história (o resto volta a zero).
        if g.refs.count > 600 {
            g.refs = Dictionary(uniqueKeysWithValues: g.refs.sorted { abs($0.value) > abs($1.value) }.prefix(600).map { ($0.key, $0.value) })
        }
        g.gravar()
    }

    /// Ponto de partida vindo do teste "Sua jornada com Deus" (substitui a semente anterior, mantém o aprendido).
    public static func semear(livros: [String: Double], tons: [String: Double]) {
        var g = ler()
        for (l, v) in livros { g.livros[l] = max(g.livros[l] ?? 0, v) }
        for (t, v) in tons { g.tons[t] = max(g.tons[t] ?? 0, v) }
        g.gravar()
    }

    /// Os gestos da pessoa (oração, leitura, culto, envio) reforçam aos poucos os livros ligados a eles (teto 3).
    public static func reforcar(livros: [String: Double]) {
        var g = ler()
        for (l, v) in livros { g.livros[l] = min(3, (g.livros[l] ?? 0) + v) }
        g.gravar()
    }

    /// Os livros que mais tocam a pessoa (para o ADM).
    public var livrosPreferidos: [(String, Double)] { livros.sorted { $0.value > $1.value }.prefix(6).map { ($0.key, $0.value) } }

    /// A cada 30 dias, os pesos perdem 10% (o gosto acompanha a fase de vida da pessoa).
    mutating func esquecer() {
        let meses = Date.now.timeIntervalSince(atualizado) / (30 * 86_400)
        guard meses >= 1 else { return }
        let f = pow(0.9, meses)
        refs = refs.mapValues { $0 * f }; livros = livros.mapValues { $0 * f }; tons = tons.mapValues { $0 * f }
        atualizado = .now
    }

    /// Nota de afinidade entre -1 e 1 para um versículo.
    func afinidade(ref: String, tom: String) -> Double {
        let r = tanh((refs[ref] ?? 0) / 2), l = tanh((livros[String(ref.prefix(3))] ?? 0) / 3), t = tanh((tons[tom] ?? 0) / 4)
        return 0.55 * r + 0.30 * l + 0.15 * t
    }
}

/// Histórico de versículos mostrados, com data (para não repetir em 90 dias).
public struct Vistos: Codable, Sendable {
    public var quando: [String: Date] = [:]
    public var ultimoLivro = ""

    public static let chave = "cerebro.vistos.v1"
    public static let janela: TimeInterval = 90 * 86_400

    public static func ler() -> Vistos {
        guard let d = UserDefaults.standard.data(forKey: chave),
              let v = try? JSONDecoder().decode(Vistos.self, from: d) else { return Vistos() }
        return v
    }
    public func gravar() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.chave) }
    }
    public mutating func marcar(_ ref: String, em data: Date = .now) {
        quando[ref] = max(quando[ref] ?? .distantPast, data)
        ultimoLivro = String(ref.prefix(3))
        let limite = Date.now.addingTimeInterval(-Self.janela * 2)
        if quando.count > 3_000 { quando = quando.filter { $0.value > limite } }
    }
}

/// Buscador pelo sentido: acha a palavra-chave ou o tema mais parecido com o título.
enum Buscador {
    private static let trava = NSLock()
    nonisolated(unsafe) private static var vetores: NLEmbedding? = NLEmbedding.wordEmbedding(for: .portuguese)
    nonisolated(unsafe) private static var cache: [String: String?] = [:]

    /// Palavras do título que valem a busca (sem as curtas e as comuns).
    static func termos(_ titulo: String) -> [String] {
        let comuns: Set<String> = ["para", "com", "sem", "uma", "dos", "das", "pelo", "pela", "meu", "minha", "seu", "sua",
                                   "hoje", "amanha", "dia", "hora", "horas", "fazer", "ir", "ver", "levar", "buscar", "pegar"]
        return Cerebro.normalizar(titulo).split(separator: " ").map(String.init).filter { $0.count >= 4 && !comuns.contains($0) }
    }

    /// Devolve o rótulo (de `opcoes`) mais perto de algum termo do título, se estiver perto o bastante.
    static func maisParecido(_ titulo: String, opcoes: [String: [String]], limite: Double = 0.85) -> String? {
        let chave = titulo + "|" + opcoes.keys.sorted().joined(separator: ",")
        trava.lock()
        if let c = cache[chave] { trava.unlock(); return c }
        trava.unlock()
        var melhor: (String, Double)?
        let ts = termos(titulo)
        for (rotulo, palavras) in opcoes {
            for p in palavras {
                for t in ts {
                    var d = 2.0
                    // Mesmo começo (radical): "cirurgia"/"cirurgiao", "vacinar"/"vacina".
                    if t.prefix(5) == p.prefix(5), min(t.count, p.count) >= 5 { d = 0.3 }
                    else if let v = vetores, v.contains(t), v.contains(p) { d = v.distance(between: t, and: p) }
                    if d < (melhor?.1 ?? limite) { melhor = (rotulo, d) }
                }
            }
        }
        trava.lock(); cache[chave] = melhor?.0; trava.unlock()
        return melhor?.0
    }
}

/// Pacote mensal de conteúdo novo (site/conteudo/atual.json), guardado no aparelho.
public struct Pacote: Codable, Sendable {
    public struct Extra: Codable, Sendable {
        public var ancoras: [String]? ; public var frases: [String]? ; public var porque: [String]? ; public var oracoes: [String]?
    }
    public struct Verso: Codable, Sendable { public let rotulo: String; public let texto: String }
    public let versao: String
    public let categorias: [String: Extra]
    public let versiculos: [String: Verso]

    public static let url = URL(string: "https://agendacomdeus.pages.dev/conteudo/atual.json")
    static var arquivo: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("pacote_conteudo.json")
    }

    static func local() -> Pacote? {
        guard let a = arquivo, let d = try? Data(contentsOf: a) else { return nil }
        return try? JSONDecoder().decode(Pacote.self, from: d)
    }

    /// Baixa o pacote do mês, no máximo uma vez a cada 3 dias. Devolve true se chegou conteúdo novo.
    public static func atualizarSePreciso() async -> Bool {
        let u = UserDefaults.standard
        if let ultima = u.object(forKey: "pacote.ultimaBusca") as? Date, Date.now.timeIntervalSince(ultima) < 3 * 86_400 { return false }
        guard let url, let a = arquivo else { return false }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("AgendaComDeus", forHTTPHeaderField: "User-Agent")
        guard let (d, r) = try? await URLSession.shared.data(for: req), (r as? HTTPURLResponse)?.statusCode == 200 else { return false }
        u.set(Date.now, forKey: "pacote.ultimaBusca")   // só conta como buscado se a rede respondeu
        guard d.count < 5_000_000, let novo = try? JSONDecoder().decode(Pacote.self, from: d),
              novo.versao != local()?.versao else { return false }
        try? FileManager.default.createDirectory(at: a.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? d.write(to: a, options: .atomic)) != nil else { return false }
        u.set(novo.versao, forKey: "pacote.versao")
        Cerebro.compartilhado.aplicar(novo)
        return true
    }
}
