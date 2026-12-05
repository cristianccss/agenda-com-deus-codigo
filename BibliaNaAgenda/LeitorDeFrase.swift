import Foundation

/// Entende frases como "Dentista sexta às 15h", "reunião amanhã 9h30", "culto domingo de manhã",
/// "dia 25 às 7 da noite", "daqui a 2 horas", "meio-dia". O resto vira o título.
/// Inspirado no leitor de frases do Hiperfoco, em versão simples.
enum LeitorDeFrase {
    struct Resultado {
        var titulo: String
        var data: Date?        // dia + hora (se houver)
        var temDia = false
        var temHora = false
    }

    private static let semana: [(String, Int)] = [
        ("domingo", 1), ("segunda-feira", 2), ("segunda", 2), ("terca-feira", 3), ("terca", 3),
        ("quarta-feira", 4), ("quarta", 4), ("quinta-feira", 5), ("quinta", 5), ("sexta-feira", 6), ("sexta", 6),
        ("sabado", 7),
    ]

    static func ler(_ bruto: String, agora: Date = .now, cal: Calendar = .current) -> Resultado {
        // Trabalha numa cópia minúscula sem acento; os trechos achados são apagados do título.
        var t = " " + bruto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR")) + " "
        var dia: Date?
        var hora: (Int, Int)?

        func tira(_ padrao: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: padrao),
                  let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            let grupos = (0..<m.numberOfRanges).map { i -> String in
                guard let r = Range(m.range(at: i), in: t) else { return "" }
                return String(t[r])
            }
            if let r = Range(m.range, in: t) { t.replaceSubrange(r, with: " ") }
            return grupos
        }

        let hoje = cal.startOfDay(for: agora)
        // "daqui a 2 horas" / "daqui a 30 minutos"
        if let g = tira(#"\s(daqui a|em)\s(\d+)\s(horas?|h|minutos?|min)\b"#), let n = Int(g[2]) {
            let d = agora.addingTimeInterval(TimeInterval(n * (g[3].hasPrefix("h") ? 3600 : 60)))
            return Resultado(titulo: limpar(t, bruto), data: d, temDia: true, temHora: true)
        }
        // Dia
        if tira(#"\sdepois de amanha\b"#) != nil { dia = cal.date(byAdding: .day, value: 2, to: hoje) }
        else if tira(#"\samanha\b"#) != nil { dia = cal.date(byAdding: .day, value: 1, to: hoje) }
        else if tira(#"\shoje\b"#) != nil { dia = hoje }
        else if let g = tira(#"\s(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b"#), let d = Int(g[1]), let m = Int(g[2]) {
            var c = cal.dateComponents([.year], from: agora); c.day = d; c.month = m
            if let a = Int(g[3]) { c.year = a < 100 ? 2000 + a : a }
            if let x = cal.date(from: c) { dia = (g[3].isEmpty && x < hoje) ? cal.date(byAdding: .year, value: 1, to: x) : x }
        } else if let g = tira(#"\sdia\s(\d{1,2})\b"#), let d = Int(g[1]) {
            var c = cal.dateComponents([.year, .month], from: agora); c.day = d
            if let x = cal.date(from: c) { dia = x < hoje ? cal.date(byAdding: .month, value: 1, to: x) : x }
        } else {
            for (nome, wd) in semana {
                if tira(#"\s(n[ao]\s|na proxima\s|no proximo\s|proxima\s|proximo\s)?"# + nome + #"\b"#) != nil {
                    let atual = cal.component(.weekday, from: hoje)
                    var dif = (wd - atual + 7) % 7
                    if dif == 0 { dif = 7 }
                    dia = cal.date(byAdding: .day, value: dif, to: hoje)
                    break
                }
            }
        }
        // Hora
        if tira(#"\s(ao\s)?meio[- ]dia\b"#) != nil { hora = (12, 0) }
        else if tira(#"\s(a\s)?meia[- ]noite\b"#) != nil { hora = (0, 0) }
        else if let g = tira(#"\s(as\s|a\s|às\s)?(\d{1,2})(?:h|:)(\d{2})?\s*(?:hs|horas?)?(\sda (manha|tarde|noite))?\b"#),
                var h = Int(g[2]) {
            if (g[5] == "tarde" || g[5] == "noite") && h < 12 { h += 12 }
            hora = (h, Int(g[3]) ?? 0)
        } else if let g = tira(#"\s(as\s|a\s)(\d{1,2})(\sda (manha|tarde|noite)|\shoras?)?\b"#), var h = Int(g[2]) {
            if (g[4] == "tarde" || g[4] == "noite") && h < 12 { h += 12 }
            hora = (h, 0)
        }
        if hora == nil {
            if tira(#"\s(de|pela|a)\smanha\b"#) != nil { hora = (9, 0) }
            else if tira(#"\s(a|de|pela)\starde\b"#) != nil { hora = (15, 0) }
            else if tira(#"\s(a|de|pela)\snoite\b"#) != nil { hora = (20, 0) }
        }

        var r = Resultado(titulo: limpar(t, bruto))
        if dia != nil || hora != nil {
            let base = dia ?? hoje
            var c = cal.dateComponents([.year, .month, .day], from: base)
            c.hour = hora?.0 ?? 9; c.minute = hora?.1 ?? 0
            var d = cal.date(from: c)
            if dia == nil, let x = d, x < agora { d = cal.date(byAdding: .day, value: 1, to: x) }  // "15h" que já passou = amanhã
            r.data = d; r.temDia = dia != nil; r.temHora = hora != nil
        }
        return r
    }

    /// Título = palavras do texto original que sobraram (mantém maiúsculas e acentos).
    private static func limpar(_ sobra: String, _ original: String) -> String {
        let sobraPalavras = sobra.split(separator: " ").map(String.init)
        var restantes = sobraPalavras
        var saida: [String] = []
        for p in original.split(separator: " ").map(String.init) {
            let f = p.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            if let i = restantes.firstIndex(of: f) { saida.append(p); restantes.remove(at: i) }
        }
        // tira conectores soltos no fim/início ("Dentista na" -> "Dentista")
        let soltas: Set<String> = ["na", "no", "em", "as", "às", "a", "de", "do", "da", "para", "pra", "e"]
        while let u = saida.last, soltas.contains(u.lowercased()) { saida.removeLast() }
        while let p = saida.first, soltas.contains(p.lowercased()) { saida.removeFirst() }
        let t = saida.joined(separator: " ")
        return t.prefix(1).uppercased() + t.dropFirst()
    }
}
