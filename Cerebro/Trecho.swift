// Trecho maior: ao tocar no versículo, abre o salmo inteiro (até 30 versos)
// ou os versos em volta (5 antes e 5 depois) nos outros livros.
import Foundation

public struct Trecho: Identifiable, Sendable {
    public struct Verso: Identifiable, Sendable { public let id: Int; public let texto: String; public let destaque: Bool }
    public let id: String
    public let titulo: String      // ex.: "Salmos 121"
    public let versos: [Verso]
}

public final class BibliaCompleta: @unchecked Sendable {
    public static let compartilhada = BibliaCompleta()

    private struct Arquivo: Decodable { let nomes: [String: String]; let livros: [String: [String: [String: String]]] }
    private var dados: Arquivo?
    private let trava = NSLock()

    private func carregar() -> Arquivo? {
        trava.lock(); defer { trava.unlock() }
        if let dados { return dados }
        guard let url = Bundle.main.url(forResource: "biblia", withExtension: "json"),
              let d = try? Data(contentsOf: url),
              let a = try? JSONDecoder().decode(Arquivo.self, from: d) else { return nil }
        dados = a
        return a
    }

    /// referencia no formato "PSA 121:1-2".
    public func trecho(de referencia: String) -> Trecho? {
        let p = referencia.split(whereSeparator: { $0 == " " || $0 == ":" || $0 == "-" }).map(String.init)
        guard p.count >= 3, let cap = Int(p[1]), let ini = Int(p[2]) else { return nil }
        let fim = p.count > 3 ? (Int(p[3]) ?? ini) : ini
        guard let a = carregar(), let capitulo = a.livros[p[0]]?[String(cap)] else { return nil }
        let total = capitulo.count
        let de: Int, ate: Int
        if p[0] == "PSA" && total <= 30 { de = 1; ate = total }
        else { de = max(1, ini - 5); ate = min(total, fim + 5) }
        let versos = (de...ate).compactMap { v in
            capitulo[String(v)].map { Trecho.Verso(id: v, texto: $0, destaque: v >= ini && v <= fim) }
        }
        let nome = a.nomes[p[0]] ?? p[0]
        let titulo = (de == 1 && ate == total) ? "\(nome) \(cap)" : "\(nome) \(cap):\(de)-\(ate)"
        return Trecho(id: referencia, titulo: titulo, versos: versos)
    }

    /// Capítulo inteiro (para a leitura da Bíblia em 1 ano).
    public func capitulo(_ livro: String, _ cap: Int) -> Trecho? {
        guard let a = carregar(), let c = a.livros[livro]?[String(cap)] else { return nil }
        let versos = c.keys.compactMap(Int.init).sorted().compactMap { v in c[String(v)].map { Trecho.Verso(id: v, texto: $0, destaque: false) } }
        return Trecho(id: "\(livro) \(cap)", titulo: "\(a.nomes[livro] ?? livro) \(cap)", versos: versos)
    }
    public func totalCapitulos(_ livro: String) -> Int { carregar()?.livros[livro]?.count ?? 0 }
    public func nome(_ livro: String) -> String { carregar()?.nomes[livro] ?? livro }
    /// Só o texto dos versículos da referência (ex.: "JER 29:11").
    public func texto(_ referencia: String) -> String {
        trecho(de: referencia)?.versos.filter(\.destaque).map(\.texto).joined(separator: " ") ?? ""
    }
}
