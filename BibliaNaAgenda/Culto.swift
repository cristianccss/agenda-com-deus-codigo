import SwiftUI

/// Dia de culto: reconhece compromissos de igreja e fala a língua de quem é da casa do Senhor.
enum Culto {
    private static let chaves = [
        "culto", "igreja", "missa", "celula", "ebd", "escola dominical", "santa ceia", "ceia do senhor",
        "louvor", "ensaio do coral", "coral", "vigilia", "consagracao", "jejum", "retiro", "congresso",
        "conferencia", "batismo", "circulo de oracao", "reuniao de oracao", "templo", "ministerio",
        "pequeno grupo", "gc", "pg", "adoracao", "encontro com deus", "intercessao", "estudo biblico",
        "discipulado", "evangelismo", "missoes", "terco", "grupo de oracao",
    ]

    static func eh(_ titulo: String) -> Bool {
        let t = " " + titulo.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .replacingOccurrences(of: #"[^a-z0-9 ]"#, with: " ", options: .regularExpression) + " "
        return chaves.contains { t.contains(" \($0) ") }
    }

    /// Frase curta que aparece na linha do culto (mexe com o orgulho de quem não falta).
    static let selos = [
        "Presença confirmada na casa do Senhor",
        "Lugar de servo fiel é na casa de Deus",
        "Enquanto muitos dormem, você vai adorar",
        "Quem honra a Deus, Deus honra",
        "Sua cadeira na igreja não fica vazia",
        "Alegrei-me quando me disseram: vamos à casa do Senhor",
        "Varão e varoa de Deus não perdem o culto",
        "Você é dos que não abrem mão de Deus",
        "Separado para adorar",
        "O céu anota quem vai à casa do Pai",
    ]

    /// Faixa grande do topo no dia de culto.
    static let chamadas = [
        "Hoje é dia de culto. A casa do Pai te espera.",
        "Hoje tem culto. Você faz parte do povo que não para de adorar.",
        "Dia de estar na casa do Senhor. Vai na frente, servo fiel.",
        "Hoje é dia de buscar a presença. Deus marcou encontro com você.",
        "Hoje tem igreja. Leva sua família, leva sua fé, leva seu louvor.",
        "Dia do Senhor. Os fiéis se reúnem, e você é um deles.",
    ]

    /// Ajustes "Dias de culto" e "Sua igreja".
    static func diaDeCulto(_ d: Date) -> Bool {
        let dias = (UserDefaults.standard.string(forKey: "diasCulto") ?? "").split(separator: ",").compactMap { Int($0) }
        return dias.contains(Calendar.current.component(.weekday, from: d))
    }
    static var igreja: String { UserDefaults.standard.string(forKey: "minhaIgreja") ?? "" }

    /// Ajuste "Horário do culto" de cada dia (guardado como "1=19:00,4=20:00"). Padrão: domingo 19h, outros 20h.
    static func horario(_ dia: Int) -> (h: Int, m: Int) {
        let mapa = horarios()
        return mapa[dia] ?? (dia == 1 ? (19, 0) : (20, 0))
    }
    static func definirHorario(_ dia: Int, _ h: Int, _ m: Int) {
        var mapa = horarios(); mapa[dia] = (h, m)
        let texto = mapa.keys.sorted().map { String(format: "%d=%02d:%02d", $0, mapa[$0]!.h, mapa[$0]!.m) }.joined(separator: ",")
        UserDefaults.standard.set(texto, forKey: "horariosCulto")
    }
    private static func horarios() -> [Int: (h: Int, m: Int)] {
        var r: [Int: (h: Int, m: Int)] = [:]
        for parte in (UserDefaults.standard.string(forKey: "horariosCulto") ?? "").split(separator: ",") {
            let lados = parte.split(separator: "="); guard lados.count == 2, let d = Int(lados[0]) else { continue }
            let hm = lados[1].split(separator: ":").compactMap { Int($0) }; guard hm.count == 2 else { continue }
            r[d] = (hm[0], hm[1])
        }
        return r
    }
    /// "19h" ou "19h30" do culto deste dia, se for dia de culto.
    static func horarioTexto(_ d: Date) -> String? {
        guard diaDeCulto(d) else { return nil }
        let (h, m) = horario(Calendar.current.component(.weekday, from: d))
        return m == 0 ? "\(h)h" : String(format: "%dh%02d", h, m)
    }

    static func selo(_ semente: String) -> String { selos[Int(Cerebro.fnv(semente) % UInt64(selos.count))] }
    static func chamada(_ dia: Date) -> String {
        chamadas[(Calendar.current.ordinality(of: .day, in: .era, for: dia) ?? 0) % chamadas.count]
    }
}

/// Faixa azul e dourada no topo, no dia que tem culto.
struct FaixaCulto: View {
    let dia: Date
    let linha: String
    var body: some View {
        HStack(spacing: 14) {
            CruzLatina().fill(Tema.ouro).frame(width: 16, height: 24)
                .frame(width: 46, height: 46)
                .background(Circle().fill(Tema.ouro.opacity(0.18)))
            VStack(alignment: .leading, spacing: 4) {
                Text(Culto.chamada(dia))
                    .font(.system(size: 17, weight: .bold, design: .serif)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(linha)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Tema.ouro)
                if let h = Culto.horarioTexto(dia) {
                    Label("Culto às \(h)" + (Culto.igreja.isEmpty ? "" : " · \(Culto.igreja)"), systemImage: "clock.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Tema.ouro.opacity(0.6), lineWidth: 1.2))
        .shadow(color: Tema.ouro.opacity(0.25), radius: 10, y: 3)
        .accessibilityElement(children: .combine)
    }
}
