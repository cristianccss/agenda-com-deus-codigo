import SwiftUI
import WidgetKit

/// Passa os próximos compromissos e as palavras dos próximos dias para os widgets.
enum PonteWidget {
    @MainActor
    static func publicar(_ lista: [Compromisso], concluidos: Set<String>) {
        let cal = Calendar.current
        var d = DadosWidget()
        let limite = cal.date(byAdding: .day, value: 3, to: .now) ?? .now.addingTimeInterval(3 * 86400)
        d.proximos = lista
            .filter { $0.fim > .now && $0.inicio < limite && !concluidos.contains($0.id) }
            .prefix(20)
            .map { c in
                let ui = UIColor(c.cor)
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
                ui.getRed(&r, green: &g, blue: &b, alpha: nil)
                let culto = Culto.eh(c.titulo)
                return .init(id: c.id, titulo: c.titulo, inicio: c.inicio, fim: c.fim, diaInteiro: c.diaInteiro,
                             frase: culto ? Culto.selo(c.id) : c.palavra.frase, rotulo: c.palavra.rotulo,
                             texto: c.palavra.texto, cor: [r, g, b].map(Double.init), culto: culto)
            }
        d.palavras = (0..<4).compactMap { n in
            guard let dia = cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: .now)),
                  let p = Cerebro.compartilhado.palavraDoDia(dia) else { return nil }
            return .init(dia: dia, fraseForte: FraseDoDia.doDia(dia), frase: p.frase, rotulo: p.rotulo, texto: p.texto)
        }
        d.gravar()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
