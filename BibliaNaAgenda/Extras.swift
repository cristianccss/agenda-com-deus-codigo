import SwiftUI
import EventKit
import UserNotifications

// Ajustes do calendário: calendário "Igreja", escala de ministério, datas cristãs e feriados,
// aniversários com bênção, jejuns e campanhas, dízimo e resumo da noite.

/// Versículo da Bíblia Livre por referência ("PSA 4:8" ou "NUM 6:24-26").
enum Versiculo {
    static func texto(_ ref: String) -> String { BibliaCompleta.compartilhada.texto(ref) }
    static func nome(_ ref: String) -> String {
        let p = ref.split(separator: " ", maxSplits: 1)
        guard p.count == 2 else { return ref }
        return BibliaCompleta.compartilhada.nome(String(p[0])) + " " + p[1]
    }
    /// "“texto” (Salmos 4:8)"
    static func citado(_ ref: String) -> String {
        let t = texto(ref)
        return t.isEmpty ? "" : "“\(t)” (\(nome(ref)))"
    }
}

// MARK: Calendário "Igreja" e escala de ministério

extension AgendaStore {
    /// Calendário "Igreja" (criado uma vez, dourado) para cultos e escalas. Nil se o ajuste estiver desligado ou não der para criar.
    func calendarioIgreja() -> EKCalendar? {
        let u = UserDefaults.standard
        guard u.object(forKey: "cultosNoCalendarioIgreja") as? Bool ?? true else { return nil }
        if let id = u.string(forKey: "calendarioIgrejaID"), let c = loja.calendar(withIdentifier: id), c.allowsContentModifications { return c }
        if let c = loja.calendars(for: .event).first(where: { $0.title == "Igreja" && $0.allowsContentModifications }) {
            u.set(c.calendarIdentifier, forKey: "calendarioIgrejaID"); return c
        }
        let fontes = [loja.defaultCalendarForNewEvents?.source].compactMap { $0 }
            + loja.sources.filter { $0.sourceType == .calDAV || $0.sourceType == .local }
        for fonte in fontes {
            let c = EKCalendar(for: .event, eventStore: loja)
            c.title = "Igreja"
            c.cgColor = UIColor(red: 0.81, green: 0.60, blue: 0.24, alpha: 1).cgColor
            c.source = fonte
            do {
                try loja.saveCalendar(c, commit: true)
                u.set(c.calendarIdentifier, forKey: "calendarioIgrejaID")
                return c
            } catch { continue }
        }
        return nil
    }

    /// Escala de ministério: compromisso no calendário "Igreja" com aviso na véspera (19h) e 1 hora antes.
    @discardableResult
    func criarEscala(ministerio: String, em data: Date) -> Bool {
        let cal = Calendar.current
        let e = EKEvent(eventStore: loja)
        e.title = "Escala · \(ministerio)"
        e.notes = "Você está escalado no ministério de \(ministerio). Servir na casa do Senhor é honra."
        e.startDate = data
        e.endDate = data.addingTimeInterval(2 * 3600)
        e.calendar = calendarioIgreja() ?? calendarioPadrao
        if let vespera = cal.date(byAdding: .day, value: -1, to: data),
           let as19 = cal.date(bySettingHour: 19, minute: 0, second: 0, of: vespera), as19 > .now {
            e.addAlarm(EKAlarm(absoluteDate: as19))
        }
        e.addAlarm(EKAlarm(relativeOffset: -3600))
        do {
            try loja.save(e, span: .thisEvent)
            aviso = "Escala na agenda, com aviso na véspera"
            Metricas.usar("escala.criar")
            Task { await atualizar() }
            return true
        } catch {
            aviso = "Não deu para salvar: \(error.localizedDescription)"
            Metricas.erro("Criar escala", error)
            return false
        }
    }

    var escalas: [Compromisso] { compromissos.filter { $0.titulo.hasPrefix("Escala ·") && $0.fim > .now } }
}

struct EscalaView: View {
    @EnvironmentObject var agenda: AgendaStore
    static let ministerios = ["Louvor", "Recepção", "Infantil", "Mídia", "Intercessão", "Diaconia", "Pregação", "Limpeza", "Som", "Outro"]
    @State private var ministerio = "Louvor"
    @State private var outro = ""
    @State private var data: Date = {
        let cal = Calendar.current
        return cal.nextDate(after: .now, matching: DateComponents(hour: 19, minute: 0, weekday: 1), matchingPolicy: .nextTime) ?? .now
    }()

    var body: some View {
        Form {
            Section {
                Picker("Ministério", selection: $ministerio) { ForEach(Self.ministerios, id: \.self) { Text($0).tag($0) } }
                if ministerio == "Outro" { TextField("Qual ministério?", text: $outro) }
                DatePicker("Quando", selection: $data, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                Button {
                    let nome = ministerio == "Outro" ? outro.trimmingCharacters(in: .whitespaces) : ministerio
                    agenda.criarEscala(ministerio: nome.isEmpty ? "Ministério" : nome, em: data)
                } label: { Label("Pôr na minha agenda", systemImage: "calendar.badge.plus") }
            } footer: {
                Text("Entra no calendário “Igreja”, com aviso na véspera às 19h e 1 hora antes.")
            }
            if !agenda.escalas.isEmpty {
                Section("Próximas escalas") {
                    ForEach(agenda.escalas) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.titulo.replacingOccurrences(of: "Escala · ", with: "")).font(.body.weight(.semibold))
                            Text(c.inicio.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Minha escala")
    }
}

// MARK: Feriados e datas cristãs

struct DataEspecial: Hashable {
    let nome: String
    let ref: String
    let crista: Bool
}

enum DatasEspeciais {
    static var ligadas: Bool { UserDefaults.standard.object(forKey: "datasCristas") as? Bool ?? true }

    /// Domingo de Páscoa (algoritmo de Meeus/Jones/Butcher).
    static func pascoa(_ y: Int) -> Date? {
        let a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4
        let f = (b + 8) / 25, g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let mes = (h + l - 7 * m + 114) / 31, dia = ((h + l - 7 * m + 114) % 31) + 1
        return Calendar.current.date(from: DateComponents(year: y, month: mes, day: dia))
    }

    private static let fixas: [(m: Int, d: Int, DataEspecial)] = [
        (1, 1, .init(nome: "Ano Novo", ref: "LAM 3:22-23", crista: false)),
        (4, 21, .init(nome: "Feriado de Tiradentes", ref: "PSA 33:12", crista: false)),
        (5, 1, .init(nome: "Dia do Trabalho", ref: "COL 3:23", crista: false)),
        (9, 7, .init(nome: "Independência do Brasil", ref: "JHN 8:36", crista: false)),
        (10, 12, .init(nome: "Dia das Crianças", ref: "MRK 10:14", crista: false)),
        (10, 31, .init(nome: "Dia da Reforma Protestante", ref: "ROM 1:17", crista: true)),
        (11, 2, .init(nome: "Finados", ref: "JHN 11:25", crista: false)),
        (11, 15, .init(nome: "Proclamação da República", ref: "1TI 2:1-2", crista: false)),
        (11, 20, .init(nome: "Dia da Consciência Negra", ref: "GAL 3:28", crista: false)),
        (11, 30, .init(nome: "Dia do Evangélico", ref: "ROM 1:16", crista: true)),
        (12, 24, .init(nome: "Véspera de Natal", ref: "ISA 9:6", crista: true)),
        (12, 25, .init(nome: "Natal: nasceu o Salvador", ref: "LUK 2:10-11", crista: true)),
        (12, 31, .init(nome: "Último dia do ano", ref: "PSA 90:12", crista: false)),
    ]

    static func doDia(_ dia: Date) -> DataEspecial? {
        guard ligadas else { return nil }
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: dia)
        guard let y = c.year, let m = c.month, let d = c.day else { return nil }
        if let p = pascoa(y), let diff = cal.dateComponents([.day], from: p, to: cal.startOfDay(for: dia)).day {
            switch diff {
            case -47: return .init(nome: "Carnaval: dia de retiro com Deus", ref: "ROM 12:2", crista: false)
            case -2: return .init(nome: "Sexta-feira da Paixão", ref: "ISA 53:5", crista: true)
            case 0: return .init(nome: "Páscoa: Ele ressuscitou!", ref: "MAT 28:6", crista: true)
            case 39: return .init(nome: "Ascensão do Senhor", ref: "ACT 1:11", crista: true)
            case 49: return .init(nome: "Pentecostes", ref: "ACT 2:4", crista: true)
            default: break
            }
        }
        func domingo(_ mes: Int, _ n: Int) -> Bool {
            cal.component(.weekday, from: dia) == 1 && m == mes && (d - 1) / 7 + 1 == n
        }
        if domingo(5, 2) { return .init(nome: "Dia das Mães", ref: "PRO 31:28", crista: false) }
        if domingo(8, 2) { return .init(nome: "Dia dos Pais", ref: "PSA 103:13", crista: false) }
        if domingo(12, 2) { return .init(nome: "Dia da Bíblia", ref: "PSA 119:105", crista: true) }
        return fixas.first { $0.m == m && $0.d == d }?.2
    }
}

struct FaixaDataEspecial: View {
    let data: DataEspecial
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: data.crista ? "sparkles" : "flag.fill")
                .font(.title3).foregroundStyle(Tema.ouro).frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(data.nome).font(.headline)
                Text(Versiculo.citado(data.ref)).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Tema.ouro.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: Aniversários com bênção

enum Aniversario {
    static var ligado: Bool { UserDefaults.standard.object(forKey: "aniversarios") as? Bool ?? true }
    /// "Aniversário de Maria" -> "Maria" (o calendário de aniversários do iPhone usa esse formato).
    static func nome(_ titulo: String) -> String {
        for prefixo in ["Aniversário de ", "Aniversário da ", "Aniversário do ", "Birthday: "] where titulo.hasPrefix(prefixo) {
            return String(titulo.dropFirst(prefixo.count))
        }
        return titulo.replacingOccurrences(of: "’s Birthday", with: "").replacingOccurrences(of: "'s Birthday", with: "")
    }
    static func bencao(_ nome: String) -> String {
        let primeiro = nome.split(separator: " ").first.map(String.init) ?? nome
        return "Feliz aniversário, \(primeiro)! 🎉\n\n\(Versiculo.citado("NUM 6:24-26"))\n\nQue Deus te dê um ano novo cheio da presença dEle.\n\n\(Convite.texto)"
    }
}

struct CartaoAniversario: View {
    let nome: String
    var body: some View {
        HStack(spacing: 12) {
            Text("🎂").font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text("Aniversário de \(nome)").font(.headline)
                Text("Mande uma palavra de bênção").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            ShareLink(item: Aniversario.bencao(nome)) {
                Label("Enviar", systemImage: "paperplane.fill").font(.callout.weight(.semibold))
            }
            .buttonStyle(.borderedProminent).tint(Tema.ouro)
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: Jejuns e campanhas

struct Campanha: Codable, Identifiable, Hashable {
    var id = UUID()
    var nome: String
    var inicio: Date
    var dias: Int
}

enum Campanhas {
    static func todas() -> [Campanha] {
        guard let d = UserDefaults.standard.data(forKey: "campanhas") else { return [] }
        return (try? JSONDecoder().decode([Campanha].self, from: d)) ?? []
    }
    static func gravar(_ lista: [Campanha]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(lista), forKey: "campanhas")
    }
    /// Campanhas ativas no dia, com o número do dia (1...dias).
    static func doDia(_ dia: Date) -> [(campanha: Campanha, dia: Int)] {
        let cal = Calendar.current
        return todas().compactMap { c in
            guard let n = cal.dateComponents([.day], from: cal.startOfDay(for: c.inicio), to: cal.startOfDay(for: dia)).day,
                  n >= 0, n < c.dias else { return nil }
            return (c, n + 1)
        }
    }
    static let versos = ["ISA 58:6", "MAT 6:17-18", "JOL 2:12", "DAN 10:3", "EZR 8:23", "ACT 13:2", "NEH 1:4", "2CH 7:14",
                         "PSA 27:4", "JAS 4:8", "ISA 40:31", "MAT 4:4", "PSA 51:10", "LAM 3:25", "JER 33:3", "PHP 4:13",
                         "HEB 11:6", "ROM 12:1", "PSA 91:1", "ISA 26:3", "MAT 11:28"]
    static func verso(_ dia: Int) -> String { versos[(dia - 1) % versos.count] }
    static let modelos: [(nome: String, dias: Int)] = [
        ("Jejum de Daniel", 21), ("Campanha de oração", 7), ("40 dias com Deus", 40), ("Propósito de 3 dias", 3), ("Jejum de 1 dia", 1),
    ]
}

struct FaixaCampanha: View {
    let campanha: Campanha
    let dia: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(campanha.nome, systemImage: "flame.fill").font(.headline).foregroundStyle(Tema.ouro)
                Spacer()
                Text("Dia \(dia) de \(campanha.dias)").font(.subheadline.weight(.semibold).monospacedDigit())
            }
            ProgressView(value: Double(dia), total: Double(max(campanha.dias, 1))).tint(Tema.ouro)
            Text(Versiculo.citado(Campanhas.verso(dia))).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct CampanhasView: View {
    @State private var lista = Campanhas.todas()
    @State private var nome = "Jejum de Daniel"
    @State private var dias = 21
    @State private var inicio = Calendar.current.startOfDay(for: .now)

    var body: some View {
        Form {
            Section {
                Picker("Modelo", selection: Binding(get: { nome }, set: { novo in
                    nome = novo; if let m = Campanhas.modelos.first(where: { $0.nome == novo }) { dias = m.dias }
                })) {
                    ForEach(Campanhas.modelos, id: \.nome) { Text("\($0.nome) (\($0.dias))").tag($0.nome) }
                    if !Campanhas.modelos.contains(where: { $0.nome == nome }) { Text(nome).tag(nome) }
                }
                TextField("Nome", text: $nome)
                Stepper("Dias: \(dias)", value: $dias, in: 1...90)
                DatePicker("Começa em", selection: $inicio, displayedComponents: .date)
                Button {
                    let n = nome.trimmingCharacters(in: .whitespaces)
                    lista.append(Campanha(nome: n.isEmpty ? "Campanha" : n, inicio: Calendar.current.startOfDay(for: inicio), dias: dias))
                    Campanhas.gravar(lista)
                    Metricas.usar("campanha.criar")
                } label: { Label("Começar", systemImage: "flame.fill") }
            } header: { Text("Nova") } footer: {
                Text("A agenda mostra “Dia 5 de 21” com um versículo diferente por dia, e o resumo da noite lembra do dia seguinte.")
            }
            if !lista.isEmpty {
                Section("Suas campanhas") {
                    ForEach(lista) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.nome).font(.body.weight(.semibold))
                            Text("\(c.dias) dias · começa \(c.inicio.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { lista.remove(atOffsets: $0); Campanhas.gravar(lista) }
                }
            }
        }
        .navigationTitle("Jejuns e campanhas")
    }
}

// MARK: Dízimo e resumo da noite (avisos)

extension Notificador {
    /// Lembrete mensal do dízimo e da oferta, no dia escolhido (dia do salário), às 9h.
    static func dizimo(central: Lote) async {
        let u = UserDefaults.standard
        guard u.bool(forKey: "dizimoLigado") else { return }
        let dia = min(max(u.object(forKey: "dizimoDia") as? Int ?? 5, 1), 28)
        let a = UNMutableNotificationContent()
        a.title = "Dia de honrar a Deus 🙌"
        a.body = "Dízimo e oferta com gratidão. " + Versiculo.citado("PRO 3:9")
        a.sound = som
        await central.add(UNNotificationRequest(identifier: "bna.d", content: a,
            trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(day: dia, hour: 9), repeats: true)))
    }

    /// "Como foi seu dia?" à noite, com os compromissos de amanhã e uma palavra para dormir.
    static func resumoDaNoite(_ lista: [Compromisso], central: Lote) async {
        let u = UserDefaults.standard
        guard u.object(forKey: "resumoNoite") as? Bool ?? true else { return }
        let hora = u.object(forKey: "noiteHora") as? Int ?? 21
        let versos = ["PSA 4:8", "PSA 127:2", "PSA 121:4", "PRO 3:24", "MAT 11:28", "PSA 91:1", "ISA 26:3"]
        let cal = Calendar.current
        for n in 0..<7 {
            guard let dia = cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: .now)),
                  let quando = cal.date(bySettingHour: hora, minute: 0, second: 0, of: dia), quando > .now, !emSilencio(quando),
                  let amanha = cal.date(byAdding: .day, value: 1, to: dia) else { continue }
            let doAmanha = lista.filter { cal.isDate($0.inicio, inSameDayAs: amanha) }
            var linhas: [String] = []
            if doAmanha.isEmpty {
                linhas.append(Culto.diaDeCulto(amanha) ? "Amanhã é dia de culto." : "Amanhã a agenda está livre.")
            } else {
                linhas.append("Amanhã: " + doAmanha.prefix(3).map { $0.diaInteiro ? $0.titulo : "\($0.horaTexto) \($0.titulo)" }.joined(separator: " · "))
            }
            for c in Campanhas.doDia(amanha) { linhas.append("Dia \(c.dia) de \(c.campanha.dias) do \(c.campanha.nome).") }
            let ordem = (cal.ordinality(of: .day, in: .era, for: dia) ?? 0) % versos.count
            linhas.append(Versiculo.citado(versos[ordem]))
            let a = UNMutableNotificationContent()
            a.title = "Como foi seu dia? 🌙"
            a.body = linhas.joined(separator: "\n")
            a.sound = som
            await central.add(UNNotificationRequest(identifier: "bna.n.\(n)", content: a,
                trigger: UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: quando), repeats: false)))
        }
    }
}
