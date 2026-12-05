// Cérebro da Bíblia na Agenda.
// Módulo isolado (só Foundation): lê Cerebro/temas.json e escolhe, para o título de um
// compromisso, uma frase curta, um trecho da Bíblia e uma interpretação ligada ao compromisso.
// Para levar ao Hiperfoco: copie esta pasta inteira (Cerebro.swift + temas.json).

import Foundation

public struct Palavra: Codable, Hashable, Sendable {
    public let categoriaID: String
    public let categoriaNome: String
    public let tom: String          // conforto, incentivo, amor, inspiracao
    public let frase: String
    public let referencia: String   // ex.: "ISA 41:10"
    public let rotulo: String       // ex.: "Isaías 41:10"
    public let texto: String
    public let porque: String

    /// Texto pronto para mandar a alguém (WhatsApp etc.).
    public func textoParaEnviar(convite: String) -> String {
        "\(frase)\n\n“\(texto)”\n— \(rotulo)\n\n\(porque)\n\n\(convite)"
    }
}

public final class Cerebro: @unchecked Sendable {
    public static let compartilhado = Cerebro()

    struct Categoria: Decodable {
        let id, nome, tom: String
        let palavras: [String]
        let temas: [String]
        var ancoras: [String]
        let pool: [String]
        var frases: [String]
        var porque: [String]
        var oracoes: [String]?
    }
    struct Tema: Decodable { let nome: String; let refs: [String] }
    struct Versiculo: Decodable { let rotulo: String; let texto: String }
    struct Traducao: Decodable { let nome, licenca, credito: String }
    struct Banco: Decodable {
        let traducao: Traducao
        var categorias: [Categoria]
        let temas: [String: Tema]
        var versiculos: [String: Versiculo]
    }

    private var bancoGuardado: Banco?
    private let travaBanco = NSLock()
    private var banco: Banco? { travaBanco.lock(); defer { travaBanco.unlock() }; return bancoGuardado }
    /// Para cada categoria: passagens possíveis (âncoras primeiro, depois as dos temas).
    private var cacheRefs: [String: (ancoras: [String], temas: [String])] = [:]
    private let trava = NSLock()

    public var credito: String { banco?.traducao.credito ?? "" }
    public var totalTemas: Int { banco?.temas.count ?? 0 }
    public var totalVersiculos: Int { banco?.versiculos.count ?? 0 }
    /// Para o ADM: categorias com quantas palavras-chave, âncoras e frases cada uma tem.
    public var categoriasResumo: [(id: String, nome: String, palavras: Int, ancoras: Int, frases: Int)] {
        (banco?.categorias ?? []).map { ($0.id, $0.nome, $0.palavras.count, $0.ancoras.count, $0.frases.count) }
    }

    public init(bundle: Bundle = .main) {
        if let url = bundle.url(forResource: "temas", withExtension: "json"),
           let dados = try? Data(contentsOf: url) {
            bancoGuardado = try? JSONDecoder().decode(Banco.self, from: dados)
        } else {
            bancoGuardado = nil
        }
        if let p = Pacote.local() { aplicar(p) }
    }

    /// Junta o pacote mensal ao banco (versículos, âncoras, frases, "por que" e orações novas).
    public func aplicar(_ p: Pacote) {
        travaBanco.lock()
        if var b = bancoGuardado {
            for (r, v) in p.versiculos where b.versiculos[r] == nil { b.versiculos[r] = Versiculo(rotulo: v.rotulo, texto: v.texto) }
            for i in b.categorias.indices {
                guard let e = p.categorias[b.categorias[i].id] else { continue }
                func junta(_ a: [String], _ n: [String]?) -> [String] { a + (n ?? []).filter { !a.contains($0) } }
                b.categorias[i].ancoras = junta(b.categorias[i].ancoras, e.ancoras?.filter { b.versiculos[$0] != nil })
                b.categorias[i].frases = junta(b.categorias[i].frases, e.frases)
                b.categorias[i].porque = junta(b.categorias[i].porque, e.porque)
                b.categorias[i].oracoes = junta(b.categorias[i].oracoes ?? [], e.oracoes)
            }
            bancoGuardado = b
        }
        travaBanco.unlock()
        trava.lock(); cacheRefs = [:]; trava.unlock()
    }

    // MARK: Entender o título

    static func normalizar(_ s: String) -> String {
        let semAcento = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
        let so = semAcento.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return " " + String(so).split(separator: " ").joined(separator: " ") + " "
    }

    /// Categoria que melhor combina com o título (a palavra mais longa encontrada vence).
    func categoria(para titulo: String) -> Categoria? {
        guard let banco else { return nil }
        let t = Self.normalizar(titulo)
        var melhor: (Categoria, Int)?
        for c in banco.categorias {
            for p in c.palavras where t.contains(" \(p) ") {
                if p.count > (melhor?.1 ?? 0) { melhor = (c, p.count) }
            }
        }
        if let m = melhor?.0 { return m }
        // Buscador pelo sentido: nenhuma palavra-chave bateu, procura a categoria de palavras parecidas.
        let opcoes = Dictionary(uniqueKeysWithValues: banco.categorias.filter { $0.id != "geral" }
            .map { ($0.id, $0.palavras.filter { !$0.contains(" ") && $0.count >= 4 }) })
        if let id = Buscador.maisParecido(titulo, opcoes: opcoes, limite: 0.7),
           let c = banco.categorias.first(where: { $0.id == id }) { return c }
        return banco.categorias.first { $0.id == "geral" }
    }

    /// Para títulos fora das categorias: o tema da Bíblia (dos 80 temas de vida) mais parecido com o título.
    private func temaAuxiliar(_ titulo: String, banco: Banco) -> [String]? {
        let opcoes = Dictionary(uniqueKeysWithValues: banco.temas.filter { $0.key.hasPrefix("my:") }
            .map { ($0.key, Buscador.termos($0.value.nome)) })
        guard let id = Buscador.maisParecido(titulo, opcoes: opcoes, limite: 0.75),
              let refs = banco.temas[id]?.refs.filter({ banco.versiculos[$0] != nil }), !refs.isEmpty else { return nil }
        return refs
    }

    public func nomeCategoria(para titulo: String) -> String { categoria(para: titulo)?.nome ?? "Dia comum" }

    // MARK: Escolher

    /// Escolhe a palavra para um compromisso.
    /// - semente: algo estável do compromisso (id + dia). A mesma semente dá sempre a mesma palavra.
    /// - evitar: referências mostradas há pouco, para não repetir.
    /// - vistos: histórico com datas (nada se repete em 90 dias; se tudo já foi visto, vai o mais antigo).
    /// - gosto: o que a pessoa mostrou que toca o coração dela (aprendido no aparelho).
    public func escolher(titulo: String, semente: String, evitar: Set<String> = [],
                         vistos: Vistos? = nil, gosto: Gosto? = nil) -> Palavra? {
        guard let banco, let cat = categoria(para: titulo) else { return nil }
        let refs = passagens(de: cat, banco: banco)
        let h = Self.fnv(semente + "|" + cat.id)

        // Candidatos com bônus: tema achado pelo buscador > âncora escolhida à mão > trecho dos temas.
        var bonus: [String: Double] = [:]
        for r in refs.temas { bonus[r] = 0 }
        // Âncoras (passagens fortes escolhidas à mão): peso maior para quem está começando na Bíblia (teste "Sua jornada").
        let bonusAncora = UserDefaults.standard.object(forKey: "perfil.bonusAncora") as? Double ?? 0.35
        for r in refs.ancoras { bonus[r] = bonusAncora }
        if cat.id == "geral", let extra = temaAuxiliar(titulo, banco: banco) { for r in extra { bonus[r] = 0.5 } }
        guard !bonus.isEmpty else { return nil }

        let agora = Date.now
        func visto(_ r: String) -> Bool {
            evitar.contains(r) || (vistos?.quando[r].map { agora.timeIntervalSince($0) < Vistos.janela } ?? false)
        }
        var livres = bonus.keys.filter { !visto($0) }
        if livres.isEmpty, let velho = bonus.keys.min(by: { (vistos?.quando[$0] ?? .distantPast) < (vistos?.quando[$1] ?? .distantPast) }) {
            livres = [velho]
        }
        func nota(_ r: String) -> Double {
            let ruido = Double(Self.fnv(semente + "|" + r) % 10_000) / 10_000
            let afinidade = gosto?.afinidade(ref: r, tom: cat.tom) ?? 0
            let mesmoLivro = !(vistos?.ultimoLivro ?? "").isEmpty && r.hasPrefix(vistos?.ultimoLivro ?? "") ? 0.4 : 0
            return ruido + (bonus[r] ?? 0) + 0.9 * afinidade - mesmoLivro
        }
        guard let ref = livres.max(by: { nota($0) < nota($1) }) else { return nil }
        guard let v = banco.versiculos[ref] else { return nil }

        let frase = cat.frases[Int(h / 13 % UInt64(cat.frases.count))]
        let modelo = cat.porque[Int(h / 17 % UInt64(cat.porque.count))]
        let porque = modelo.replacingOccurrences(of: "{c}", with: Self.compromissoNaFrase(titulo))
        return Palavra(categoriaID: cat.id, categoriaNome: cat.nome, tom: cat.tom, frase: frase,
                       referencia: ref, rotulo: v.rotulo, texto: v.texto, porque: porque)
    }

    /// Oração curta que aparece ao acender a vela do compromisso.
    public func oracao(categoriaID: String, semente: String) -> String {
        guard let cat = banco?.categorias.first(where: { $0.id == categoriaID }), let lista = cat.oracoes, !lista.isEmpty
        else { return "Senhor, entrego este compromisso em Tuas mãos. Amém." }
        return lista[Int(Self.fnv(semente + "|oracao") % UInt64(lista.count))]
    }

    /// Palavra do dia (sem compromisso).
    public func palavraDoDia(_ data: Date = .now, evitar: Set<String> = []) -> Palavra? {
        let dia = Calendar.current.ordinality(of: .day, in: .era, for: data) ?? 0
        return escolher(titulo: "", semente: "dia-\(dia)", evitar: evitar)
    }

    private func passagens(de cat: Categoria, banco: Banco) -> (ancoras: [String], temas: [String]) {
        trava.lock(); defer { trava.unlock() }
        if let c = cacheRefs[cat.id] { return c }
        let anc = cat.ancoras.filter { banco.versiculos[$0] != nil }
        // Extras: trechos dos temas (My Bíblia) já filtrados no banco: diretos, sem nomes, mais Salmos.
        let dosTemas = cat.pool.filter { !anc.contains($0) && banco.versiculos[$0] != nil }
        cacheRefs[cat.id] = (anc, dosTemas)
        return (anc, dosTemas)
    }

    static func compromissoNaFrase(_ titulo: String) -> String {
        let t = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "este momento" }
        // "Exame de sangue" -> "o compromisso “Exame de sangue”"
        return "“\(t)”"
    }

    /// Hash estável (o hashValue do Swift muda a cada abertura do app).
    static func fnv(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return h
    }
}
