import Foundation

/// O que o app passa para os widgets (fica no grupo compartilhado, só no aparelho).
struct DadosWidget: Codable {
    struct Item: Codable, Identifiable, Hashable {
        var id: String
        var titulo: String
        var inicio: Date
        var fim: Date
        var diaInteiro: Bool
        var frase: String
        var rotulo: String
        var texto: String
        var cor: [Double]      // r, g, b
        var culto: Bool
    }
    struct PalavraDia: Codable, Hashable {
        var dia: Date
        var fraseForte: String
        var frase: String
        var rotulo: String
        var texto: String
    }
    var atualizado = Date.now
    var proximos: [Item] = []
    var palavras: [PalavraDia] = []

    static let grupo = "group.com.cristianstassun.biblianaagenda"
    static var arquivo: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: grupo)?.appending(path: "widget.json")
    }

    static func ler() -> DadosWidget {
        guard let u = arquivo, let d = try? Data(contentsOf: u),
              let x = try? JSONDecoder().decode(DadosWidget.self, from: d) else { return .exemplo }
        return x
    }

    func gravar() {
        guard let u = Self.arquivo, let d = try? JSONEncoder().encode(self) else { return }
        try? d.write(to: u, options: .atomic)
    }

    func palavra(do dia: Date) -> PalavraDia? {
        palavras.first { Calendar.current.isDate($0.dia, inSameDayAs: dia) } ?? palavras.last
    }

    /// Para a galeria de widgets e antes do app abrir pela primeira vez.
    static let exemplo: DadosWidget = {
        let agora = Date.now
        var d = DadosWidget()
        d.proximos = [
            Item(id: "1", titulo: "Reunião de trabalho", inicio: agora.addingTimeInterval(1800), fim: agora.addingTimeInterval(5400),
                 diaInteiro: false, frase: "Faça o seu melhor e entregue o resto.", rotulo: "Salmos 37:5",
                 texto: "Entrega o teu caminho ao Senhor; confia nele, e ele tudo fará.", cor: [0.45, 0.58, 0.74], culto: false),
            Item(id: "2", titulo: "Almoço em família", inicio: agora.addingTimeInterval(10800), fim: agora.addingTimeInterval(14400),
                 diaInteiro: false, frase: "Onde há amor, Deus está.", rotulo: "Salmos 133:1",
                 texto: "Oh! quão bom e quão suave é que os irmãos vivam em união.", cor: [0.72, 0.55, 0.38], culto: false),
            Item(id: "3", titulo: "Culto", inicio: agora.addingTimeInterval(25200), fim: agora.addingTimeInterval(32400),
                 diaInteiro: false, frase: "Presença confirmada na casa do Senhor", rotulo: "Salmos 122:1",
                 texto: "Alegrei-me quando me disseram: Vamos à casa do Senhor.", cor: [0.81, 0.60, 0.24], culto: true),
        ]
        d.palavras = [PalavraDia(dia: agora, fraseForte: "Deus não te trouxe até aqui para te deixar.",
                                 frase: "Ele cuida de cada passo.", rotulo: "Salmos 121:8",
                                 texto: "O Senhor guardará a tua entrada e a tua saída, desde agora e para sempre.")]
        return d
    }()
}
