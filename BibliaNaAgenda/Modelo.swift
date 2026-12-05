import SwiftUI
import NaturalLanguage
import SwiftData

enum Tema {
    // Azul-marinho e dourado (o tom do ícone escolhido pelo dono)
    /// Cor de destaque escolhida em Ajustes › Aparência (padrão: ouro; mais forte no modo claro).
    static var ouro: Color { Aparencia.destaque(UserDefaults.standard.integer(forKey: "corDestaque")) }
    static let marinho = Color(red: 0.08, green: 0.13, blue: 0.21)
    /// Texto de destaque que se lê nos dois modos: azul-marinho no claro, creme dourado no escuro.
    static let tinta = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.96, green: 0.88, blue: 0.70, alpha: 1)
        : UIColor(red: 0.08, green: 0.13, blue: 0.21, alpha: 1) })
    static let marinhoClaro = Color(red: 0.15, green: 0.24, blue: 0.36)
    static let vinho = marinhoClaro
    static let papel = Color(red: 0.97, green: 0.96, blue: 0.93)
    static let papelEscuro = Color(red: 0.05, green: 0.08, blue: 0.13)

    static func fundo(_ esquema: ColorScheme) -> Color { esquema == .dark ? papelEscuro : papel }

    static func cor(do tom: String) -> Color {
        switch tom {
        case "conforto": Color(red: 0.30, green: 0.52, blue: 0.68)
        case "incentivo": Color(red: 0.86, green: 0.50, blue: 0.18)
        case "amor": Color(red: 0.80, green: 0.32, blue: 0.40)
        default: ouro
        }
    }
    /// O que a pessoa vai receber, sem contar o versículo (gera curiosidade).
    static func necessidade(do tom: String) -> String {
        switch tom {
        case "conforto": "conforto"
        case "incentivo": "coragem"
        case "amor": "amor"
        default: "fé"
        }
    }
    static func icone(do tom: String) -> String {
        switch tom {
        case "conforto": "hands.and.sparkles.fill"
        case "incentivo": "flame.fill"
        case "amor": "heart.fill"
        default: "sun.max.fill"
        }
    }
}

/// Um compromisso da agenda já com a palavra escolhida pelo cérebro.
struct Compromisso: Identifiable, Hashable {
    let id: String          // id do evento + início (eventos repetidos têm o mesmo id)
    let eventoID: String
    let titulo: String
    let inicio: Date
    let fim: Date
    let diaInteiro: Bool
    var palavra: Palavra
    var cor: Color = Tema.ouro
    var calendario: String = ""
    var local: String = ""
    var aniversario = false

    var horaTexto: String {
        diaInteiro ? "Dia todo" : inicio.formatted(date: .omitted, time: .shortened)
    }
}

/// Resposta guardada no Livro das Respostas.
@Model
final class Resposta {
    var compromissoID: String = ""
    var titulo: String = ""
    var dataCompromisso: Date = Date.now
    var rotulo: String = ""
    var texto: String = ""
    var frase: String = ""
    var resposta: String = ""
    var oracaoAtendida: Bool = false
    var criadaEm: Date = Date.now

    init(compromissoID: String, titulo: String, dataCompromisso: Date, rotulo: String, texto: String,
         frase: String, resposta: String) {
        self.compromissoID = compromissoID
        self.titulo = titulo
        self.dataCompromisso = dataCompromisso
        self.rotulo = rotulo
        self.texto = texto
        self.frase = frase
        self.resposta = resposta
    }
}

struct PedidoResposta: Identifiable {
    let id = UUID()
    let compromissoID, titulo, rotulo, texto, frase: String
    let data: Date

    init(info: [AnyHashable: Any]) {
        compromissoID = info["id"] as? String ?? ""
        titulo = info["titulo"] as? String ?? ""
        rotulo = info["rotulo"] as? String ?? ""
        texto = info["texto"] as? String ?? ""
        frase = info["frase"] as? String ?? ""
        data = Date(timeIntervalSince1970: info["inicio"] as? Double ?? Date.now.timeIntervalSince1970)
    }
    init(c: Compromisso) {
        compromissoID = c.id; titulo = c.titulo; rotulo = c.palavra.rotulo
        texto = c.palavra.texto; frase = c.palavra.frase; data = c.inicio
    }
}

@MainActor
enum LivroRespostas {
    static func guardar(info: [AnyHashable: Any], resposta: String) {
        guardar(PedidoResposta(info: info), resposta: resposta)
    }
    static func guardar(_ p: PedidoResposta, resposta: String) {
        let ctx = Armazem.container.mainContext
        ctx.insert(Resposta(compromissoID: p.compromissoID, titulo: p.titulo, dataCompromisso: p.data,
                            rotulo: p.rotulo, texto: p.texto, frase: p.frase, resposta: resposta))
        try? ctx.save()
        // O cérebro aprende: resposta escrita = a palavra acompanhou o momento (o tom da resposta ajusta o peso).
        let t = NLTagger(tagSchemes: [.sentimentScore]); t.string = resposta
        let nota = Double(t.tag(at: resposta.startIndex, unit: .paragraph, scheme: .sentimentScore).0?.rawValue ?? "0") ?? 0
        AgendaStore.shared.sinal(nota < -0.3 ? .comoFoiDificil : .comoFoiBom, id: p.compromissoID)
    }
}

enum Convite {
    static let texto = "Você já conhece o app Agenda com Deus? Em breve na App Store."
}

extension Tema {
    /// Cor do calendário puxada para o tom do app: menos saturada e um pouco misturada ao azul-marinho e ao dourado.
    static func corDoCalendario(_ cg: CGColor) -> Color {
        let ui = UIColor(cgColor: cg)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        // Mesma força para todas as cores (só muda o tom), como o Calendário, porém mais uniforme.
        let suave = UIColor(hue: h, saturation: s < 0.12 ? s : 0.42, brightness: 0.74, alpha: 1)
        // mistura 15% de dourado para "aquecer" e ficar com a cara do app
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0
        suave.getRed(&r1, green: &g1, blue: &b1, alpha: nil)
        let (r2, g2, b2): (CGFloat, CGFloat, CGFloat) = (0.81, 0.60, 0.24)
        let k: CGFloat = 0.15
        return Color(red: r1 * (1 - k) + r2 * k, green: g1 * (1 - k) + g2 * k, blue: b1 * (1 - k) + b2 * k)
    }

    /// Bolinha colorida que os menus do iOS não pintam de outra cor.
    static func bolinha(_ cor: Color, tamanho: CGFloat = 14) -> Image {
        let img = UIGraphicsImageRenderer(size: CGSize(width: tamanho, height: tamanho)).image { _ in
            UIColor(cor).setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: tamanho, height: tamanho)).fill()
        }
        return Image(uiImage: img.withRenderingMode(.alwaysOriginal))
    }
}
