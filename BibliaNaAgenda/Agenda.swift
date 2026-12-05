import Foundation
import SwiftUI
import EventKit
import UserNotifications

@MainActor
final class AgendaStore: ObservableObject {
    static let shared = AgendaStore()

    enum Acesso { case naoPedido, liberado, negado }

    @Published private(set) var acesso: Acesso = .naoPedido
    @Published private(set) var compromissos: [Compromisso] = []
    @Published private(set) var carregando = false
    @Published var pedirResposta: PedidoResposta?
    @Published var concluidos: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "concluidos") ?? []) {
        didSet { UserDefaults.standard.set(Array(concluidos.suffix(500)), forKey: "concluidos") }
    }
    @Published var aviso: String?
    @Published var abrirID: String?
    @Published var desfazer: Copia?
    @Published var velasAcesas: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "velas") ?? []) {
        didSet {
            UserDefaults.standard.set(Array(velasAcesas), forKey: "velas")
            for id in velasAcesas.subtracting(oldValue) { Gestos.somar(.oracao, unico: "vela." + id) }
        }
    }

    let loja = EKEventStore()
    private let cerebro = Cerebro.compartilhado
    private var observador: NSObjectProtocol?
    private var pendente = false

    init() {
        acesso = Self.lerAcesso()
        observador = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: loja, queue: .main) { [weak self] _ in
            Task { await self?.atualizar(); await TarefasStore.shared.carregar() }
        }
    }

    private static func lerAcesso() -> Acesso {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .liberado
        case .notDetermined: .naoPedido
        default: .negado
        }
    }

    func pedirAcesso() async {
        let ok = (try? await loja.requestFullAccessToEvents()) ?? false
        acesso = ok ? .liberado : Self.lerAcesso()
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        await atualizar()
    }

    /// Lê a agenda (ontem até 45 dias à frente), escolhe a palavra de cada compromisso e agenda os avisos (7 dias).
    func atualizar() async {
        acesso = Self.lerAcesso()
        guard acesso == .liberado else { return }
        // Se a agenda mudar enquanto lê, lê de novo no fim (não perde a mudança).
        if carregando { pendente = true; return }
        carregando = true
        defer {
            carregando = false
            if pendente { pendente = false; Task { await atualizar() } }
        }

        let cal = Calendar.current
        let inicio = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: .now)) ?? cal.startOfDay(for: .now)
        let fim = cal.date(byAdding: .day, value: 46, to: inicio) ?? inicio.addingTimeInterval(46 * 86400)
        let ocultos = Set(UserDefaults.standard.stringArray(forKey: "calendariosOcultos") ?? [])
        let cals = loja.calendars(for: .event).filter { !ocultos.contains($0.calendarIdentifier) }
        guard !cals.isEmpty else { compromissos = []; return }
        let pred = loja.predicateForEvents(withStart: inicio, end: fim, calendars: cals)
        // Lê o Calendário fora da thread principal (agenda grande não trava a tela).
        let lojaRef = loja
        let eventos = await Task.detached(priority: .userInitiated) {
            lojaRef.events(matching: pred).sorted { $0.startDate < $1.startDate }
        }.value

        // Memória: cada compromisso guarda a palavra escolhida (não muda ao reabrir o app)
        // e o histórico evita repetir os últimos 80 trechos.
        var memoria = Memoria.ler()
        var vistos = Vistos.ler()
        let gosto = Gosto.ler()
        var lista: [Compromisso] = []
        let mostrarDiaTodo = UserDefaults.standard.object(forKey: "mostrarDiaTodo") as? Bool ?? true
        for e in eventos.prefix(400) where mostrarDiaTodo || !e.isAllDay {
            let titulo = (e.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !titulo.isEmpty, let ini = e.startDate else { continue }
            let id = "\(e.calendarItemIdentifier)|\(Int(ini.timeIntervalSince1970))"
            let p: Palavra
            if let salva = memoria.porCompromisso[id], salva.titulo == titulo {
                p = salva.palavra
            } else {
                guard let nova = cerebro.escolher(titulo: titulo, semente: id, evitar: Set(memoria.historico.suffix(80)),
                                                  vistos: vistos, gosto: gosto) else { continue }
                p = nova
                memoria.porCompromisso[id] = .init(titulo: titulo, palavra: nova, data: ini)
                memoria.historico.append(nova.referencia)
                vistos.marcar(nova.referencia, em: ini)
            }
            lista.append(Compromisso(id: id, eventoID: e.eventIdentifier ?? "", titulo: titulo, inicio: ini,
                                     fim: e.endDate ?? ini, diaInteiro: e.isAllDay, palavra: p,
                                     cor: e.calendar.map { Tema.corDoCalendario($0.cgColor) } ?? Tema.ouro,
                                     calendario: e.calendar?.title ?? "", local: e.location ?? "",
                                     aniversario: e.calendar?.type == .birthday))
        }
        memoria.limpar()
        memoria.gravar()
        vistos.gravar()
        compromissos = lista
        PonteWidget.publicar(lista, concluidos: concluidos)
        UserDefaults.standard.set(lista.filter { cal.isDateInToday($0.inicio) && $0.fim > .now && !concluidos.contains($0.id) }.count,
                                  forKey: "badgeCompromissos")
        Icone.atualizar()
        let limite = cal.date(byAdding: .day, value: 7, to: .now) ?? .now.addingTimeInterval(7 * 86400)
        await Notificador.agendar(lista.filter { $0.fim > .now && $0.inicio < limite && !concluidos.contains($0.id) })
        Task { await personalizarComIA() }
    }

    private var personalizando = false
    /// Apple Intelligence: reescreve o "por que ler agora" dos próximos compromissos no tom que mais toca a pessoa.
    func personalizarComIA() async {
        guard IAPalavra.disponivel, !personalizando else { return }
        personalizando = true; defer { personalizando = false }
        let u = UserDefaults.standard
        var feitos = Set(u.stringArray(forKey: "ia.feitos") ?? [])
        let perfil = Perfil.ler()
        let proximos = compromissos.filter { $0.fim > .now && !feitos.contains($0.id) }.prefix(8)
        for c in proximos {
            let voz = Voz.escolher(perfil: perfil, semente: c.id)
            guard let texto = await IAPalavra.porque(titulo: c.titulo, palavra: c.palavra, perfil: perfil, voz: voz) else { continue }
            let p = c.palavra
            let nova = Palavra(categoriaID: p.categoriaID, categoriaNome: p.categoriaNome, tom: p.tom, frase: p.frase,
                               referencia: p.referencia, rotulo: p.rotulo, texto: p.texto, porque: texto)
            var memoria = Memoria.ler()
            memoria.porCompromisso[c.id] = .init(titulo: c.titulo, palavra: nova, data: c.inicio)
            memoria.gravar()
            if let i = compromissos.firstIndex(where: { $0.id == c.id }) { compromissos[i].palavra = nova }
            Voz.marcar(voz, ref: p.referencia)
            feitos.insert(c.id)
        }
        u.set(Array(feitos.suffix(500)), forKey: "ia.feitos")
        Metricas.usar("ia.personalizou")
    }

    var hoje: [Compromisso] { compromissos.filter { Calendar.current.isDateInToday($0.inicio) } }
    var proximo: Compromisso? { compromissos.first { $0.fim > .now && !$0.diaInteiro } ?? hoje.first }

    func palavraDoDia() -> Palavra? { cerebro.palavraDoDia() }

    /// "Outra palavra": troca o versículo do compromisso e ensina o cérebro que aquele não tocou.
    func outraPalavra(_ c: Compromisso) {
        Gosto.registrar(.outra, c.palavra)
        var memoria = Memoria.ler()
        var vistos = Vistos.ler()
        vistos.marcar(c.palavra.referencia)
        guard let nova = cerebro.escolher(titulo: c.titulo, semente: c.id + "|outra\(memoria.historico.count)",
                                          evitar: [c.palavra.referencia], vistos: vistos, gosto: Gosto.ler()) else { return }
        memoria.porCompromisso[c.id] = .init(titulo: c.titulo, palavra: nova, data: c.inicio)
        memoria.historico.append(nova.referencia)
        vistos.marcar(nova.referencia, em: c.inicio)
        memoria.gravar(); vistos.gravar()
        Metricas.usar("palavra.outra")
        Task { await atualizar() }
    }

    /// Sinal de gosto pelo id do compromisso (aviso aberto, "Como foi?" respondido).
    func sinal(_ s: Sinal, id: String?) {
        guard let id, let c = compromissos.first(where: { $0.id == id }) else { return }
        Gosto.registrar(s, c.palavra)
    }

    // MARK: Agenda de verdade: criar, adiar, concluir, apagar (grava no Calendário do iPhone)

    /// Cópia de um compromisso apagado, para o "Desfazer".
    struct Copia {
        let titulo: String, inicio: Date, fim: Date, diaInteiro: Bool, calendarioID: String?, notas: String?, local: String?
    }

    var calendariosGravaveis: [EKCalendar] {
        loja.calendars(for: .event).filter(\.allowsContentModifications).sorted { $0.title < $1.title }
    }
    var calendarioPadrao: EKCalendar? {
        let id = UserDefaults.standard.string(forKey: "calendarioPadrao")
        return calendariosGravaveis.first { $0.calendarIdentifier == id } ?? loja.defaultCalendarForNewEvents
    }

    /// Acha a ocorrência exata (eventos que se repetem têm o mesmo id em todas as datas).
    func evento(de c: Compromisso) -> EKEvent? {
        let pred = loja.predicateForEvents(withStart: c.inicio.addingTimeInterval(-60), end: c.fim.addingTimeInterval(60), calendars: nil)
        return loja.events(matching: pred).first { $0.eventIdentifier == c.eventoID && abs($0.startDate.timeIntervalSince(c.inicio)) < 1 }
            ?? loja.event(withIdentifier: c.eventoID)
    }

    @discardableResult
    func criar(titulo: String, inicio: Date, fim: Date, diaInteiro: Bool, calendario: EKCalendar?,
               lembreteMin: Int = -1, repetir: EKRecurrenceRule? = nil) -> Bool {
        let e = EKEvent(eventStore: loja)
        if lembreteMin >= 0 { e.addAlarm(EKAlarm(relativeOffset: TimeInterval(-lembreteMin * 60))) }
        if let repetir { e.addRecurrenceRule(repetir) }
        e.title = titulo
        e.startDate = inicio
        e.endDate = max(fim, inicio.addingTimeInterval(diaInteiro ? 0 : 60))
        e.isAllDay = diaInteiro
        e.calendar = calendario ?? calendarioPadrao
        do { try loja.save(e, span: .thisEvent); aviso = "Compromisso criado"; Metricas.usar("criar"); return true }
        catch { aviso = "Não deu para salvar: \(error.localizedDescription)"; Metricas.erro("Criar compromisso", error); return false }
    }

    /// Ajustes › "Pôr os cultos na minha agenda": um evento semanal por dia de culto (sem duplicar).
    func criarCultosSemanais() -> Int {
        let cal = Calendar.current
        let dias = (UserDefaults.standard.string(forKey: "diasCulto") ?? "").split(separator: ",").compactMap { Int($0) }
        let semana = loja.events(matching: loja.predicateForEvents(withStart: cal.startOfDay(for: .now),
                                                                   end: cal.date(byAdding: .day, value: 8, to: .now) ?? .now, calendars: nil))
        var criados = 0
        for d in dias {
            if semana.contains(where: { Culto.eh($0.title ?? "") && cal.component(.weekday, from: $0.startDate) == d }) { continue }
            let (h, m) = Culto.horario(d)
            guard let inicio = cal.nextDate(after: cal.startOfDay(for: .now), matching: DateComponents(hour: h, minute: m, weekday: d),
                                            matchingPolicy: .nextTime) else { continue }
            let titulo = Culto.igreja.isEmpty ? "Culto" : "Culto · \(Culto.igreja)"
            if criar(titulo: titulo, inicio: inicio, fim: inicio.addingTimeInterval(2 * 3600), diaInteiro: false, calendario: calendarioIgreja(),
                     lembreteMin: 60, repetir: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)) { criados += 1 }
        }
        aviso = criados == 0 ? "Seus cultos já estão na agenda" : "\(criados) culto(s) semanal(is) na agenda"
        Task { await atualizar() }
        return criados
    }

    func adiar(_ c: Compromisso, segundos: TimeInterval) {
        guard let e = evento(de: c) else { aviso = "Compromisso não encontrado"; return }
        e.startDate = e.startDate.addingTimeInterval(segundos)
        e.endDate = e.endDate.addingTimeInterval(segundos)
        do {
            try loja.save(e, span: .thisEvent)
            aviso = "Adiado para " + e.startDate.formatted(.dateTime.weekday(.abbreviated).hour().minute())
            Metricas.usar("adiar")
        } catch { aviso = "Não deu para adiar: \(error.localizedDescription)"; Metricas.erro("Adiar", error) }
    }

    /// Muda o compromisso para outro dia/hora, mantendo a duração.
    func mover(_ c: Compromisso, para novoInicio: Date) {
        adiar(c, segundos: novoInicio.timeIntervalSince(c.inicio))
    }

    func alternarConcluido(_ c: Compromisso) {
        if concluidos.contains(c.id) { concluidos.remove(c.id) } else {
            concluidos.insert(c.id)
            if Culto.eh(c.titulo) { Gestos.somar(.presenca, unico: c.id) }   // presença no culto conta na jornada
        }
        Task { await atualizar() }
    }

    func apagar(_ c: Compromisso) {
        guard let e = evento(de: c) else { return }
        let copia = Copia(titulo: e.title ?? c.titulo, inicio: e.startDate, fim: e.endDate, diaInteiro: e.isAllDay,
                          calendarioID: e.calendar?.calendarIdentifier, notas: e.notes, local: e.location)
        do { try loja.remove(e, span: .thisEvent); desfazer = copia; Metricas.usar("apagar") }
        catch { aviso = "Não deu para apagar: \(error.localizedDescription)"; Metricas.erro("Apagar", error) }
    }

    func desfazerApagar() {
        guard let c = desfazer else { return }
        let e = EKEvent(eventStore: loja)
        e.title = c.titulo; e.startDate = c.inicio; e.endDate = c.fim; e.isAllDay = c.diaInteiro
        e.notes = c.notas; e.location = c.local
        e.calendar = loja.calendars(for: .event).first { $0.calendarIdentifier == c.calendarioID } ?? calendarioPadrao
        try? loja.save(e, span: .thisEvent)
        desfazer = nil
    }
}

enum Notificador {
    static var minutosAntes: Int {
        let v = UserDefaults.standard.integer(forKey: "minutosPalavra"); return v == 0 ? 30 : v
    }

    static func registrarCategorias() {
        let responder = UNTextInputNotificationAction(identifier: "RESPONDER", title: "Responder",
                                                      options: [], textInputButtonTitle: "Guardar",
                                                      textInputPlaceholder: "Como foi?")
        let cat = UNNotificationCategory(identifier: "COMOFOI", actions: [responder], intentIdentifiers: [])
        let amem = UNNotificationAction(identifier: "AMEM", title: "Amém", options: [])
        let adiar = UNNotificationAction(identifier: "LEMBRAR15", title: "Lembrar em 15 min", options: [])
        let palavra = UNNotificationCategory(identifier: "PALAVRA", actions: [amem, adiar], intentIdentifiers: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat, palavra])
    }

    /// Recria os avisos: palavra 30 min antes e "Como foi?" 15 min depois do fim.
    /// O iOS guarda no máximo 64 avisos pendentes; usamos até 60 (30 compromissos).
    static func agendar(_ lista: [Compromisso]) async {
        let centralIOS = UNUserNotificationCenter.current()
        let ajustes = await centralIOS.notificationSettings()
        guard ajustes.authorizationStatus == .authorized || ajustes.authorizationStatus == .provisional else { return }
        let antigos = await centralIOS.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("bna.") && !$0.hasSuffix(".15") }
        // Teste de 3 dias: depois que acaba (sem compra), nenhum aviso; durante, só até o fim do teste.
        let ate = Assinatura.liberadoAte
        if let fim = ate, fim <= .now { centralIOS.removePendingNotificationRequests(withIdentifiers: antigos); return }
        let lista = ate.map { fim in lista.filter { $0.inicio < fim } } ?? lista
        let central = Lote(centralIOS)
        if let fim = ate { await fimDoTeste(fim, central: central) }

        let cal = Calendar.current
        var n = 0
        // iOS guarda até 64. Cada compromisso soma até 3 avisos: parando em 39, no máximo 41 aqui,
        // e sobram 22 para o resumo da manhã (7), a oração (7), o resumo da noite (7) e o dízimo (1).
        for c in lista where n <= 38 {
            let quando: Date = c.diaInteiro
                ? (cal.date(bySettingHour: 8, minute: 0, second: 0, of: c.inicio) ?? c.inicio)
                : c.inicio.addingTimeInterval(TimeInterval(-minutosAntes * 60))
            let info: [String: Any] = ["id": c.id, "titulo": c.titulo, "rotulo": c.palavra.rotulo,
                                       "texto": c.palavra.texto, "frase": c.palavra.frase,
                                       "inicio": c.inicio.timeIntervalSince1970]
            if quando > .now && !emSilencio(quando) {
                let a = UNMutableNotificationContent()
                // Não mostra o versículo no aviso: a pessoa toca para descobrir (curiosidade).
                let nomeVisivel = esconderTitulo ? "Compromisso" : c.titulo
                a.title = c.diaInteiro ? nomeVisivel : "\(nomeVisivel) às \(c.horaTexto)"
                if Culto.eh(c.titulo) {
                    a.title = "✝ " + a.title
                    a.body = "\(Culto.chamada(c.inicio))\nToque para ver a palavra que Deus separou para este culto."
                } else {
                    a.body = "\(c.palavra.frase)\nToque para ver a palavra de \(Tema.necessidade(do: c.palavra.tom)) que Deus separou para este momento."
                }
                a.sound = Notificador.som
                a.userInfo = info.merging(["tipo": "palavra"]) { $1 }
                a.categoryIdentifier = "PALAVRA"
                await central.add(gatilho(id: "bna.p.\(c.id)", em: quando, conteudo: a))
                n += 1
            }
            if !c.diaInteiro && c.inicio > .now && !emSilencio(c.inicio) && UserDefaults.standard.bool(forKey: "avisoNaHora") {
                let h = UNMutableNotificationContent()
                h.title = esconderTitulo ? "Começou seu compromisso" : "Começou: \(c.titulo)"
                h.body = Culto.eh(c.titulo) ? "Deus te encontra na casa dEle." : "Vai com Deus. " + c.palavra.frase
                h.sound = Notificador.som
                h.userInfo = info.merging(["tipo": "palavra"]) { $1 }
                await central.add(gatilho(id: "bna.h.\(c.id)", em: c.inicio, conteudo: h))
                n += 1
            }
            let depois = (c.diaInteiro ? (cal.date(bySettingHour: 20, minute: 0, second: 0, of: c.inicio) ?? c.fim) : c.fim)
                .addingTimeInterval(c.diaInteiro ? 0 : 15 * 60)
            if depois > .now && !emSilencio(depois) && UserDefaults.standard.object(forKey: "perguntarComoFoi") as? Bool ?? true {
                let b = UNMutableNotificationContent()
                b.title = "Como foi?"
                b.body = (esconderTitulo ? "" : "\(c.titulo). ") + "Conte em poucas palavras e guarde no Livro das Respostas."
                b.sound = Notificador.som
                b.categoryIdentifier = "COMOFOI"
                b.userInfo = info.merging(["tipo": "comofoi"]) { $1 }
                await central.add(gatilho(id: "bna.c.\(c.id)", em: depois, conteudo: b))
                n += 1
            }
        }
        await resumoDaManha(lista, central: central)
        await momentoDeOracao(central: central)
        await resumoDaNoite(lista, central: central)
        await dizimo(central: central)
        // Só agora tira os avisos que não existem mais (os mesmos ids foram substituídos, sem buraco).
        centralIOS.removePendingNotificationRequests(withIdentifiers: Array(Set(antigos).subtracting(central.ids)))
    }

    /// Na véspera do fim do teste, às 19h: lembra que dá para liberar tudo por R$ 4,90, uma vez só.
    private static func fimDoTeste(_ fim: Date, central: Lote) async {
        let vespera = fim.addingTimeInterval(-86_400)
        let quando = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: vespera) ?? vespera
        guard quando > .now else { return }
        let c = UNMutableNotificationContent()
        c.title = "Amanhã acaba seu teste grátis"
        c.body = "Continue com a Palavra em cada compromisso: R$ 4,90, uma vez só, para sempre. Sem assinatura."
        c.sound = .default
        await central.add(gatilho(id: "bna.t", em: quando, conteudo: c))
    }

    /// Junta os avisos agendados nesta passada, para depois apagar só os velhos.
    final class Lote: @unchecked Sendable {
        let c: UNUserNotificationCenter
        private(set) var ids = Set<String>()
        init(_ c: UNUserNotificationCenter) { self.c = c }
        func add(_ r: UNNotificationRequest) async { ids.insert(r.identifier); try? await c.add(r) }
    }

    /// Ajuste "Momento de oração diário": convite com os nomes por quem a pessoa ora.
    private static func momentoDeOracao(central: Lote) async {
        let u = UserDefaults.standard
        guard Assinatura.liberado, u.bool(forKey: "oracaoLigada") else { return }
        let hora = u.object(forKey: "oracaoHora") as? Int ?? 21
        let arquivo = URL.documentsDirectory.appending(path: "livro.json")
        let regs = (try? JSONDecoder().decode([Registro].self, from: Data(contentsOf: arquivo))) ?? []
        let nomes = regs.filter { ($0.caderno == "intercessao" || $0.caderno == "familia") && $0.respondidoEm == nil }
            .map { $0.pessoa.isEmpty ? $0.texto : $0.pessoa }
        let cal = Calendar.current
        for n in 0..<7 {
            guard let dia = cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: .now)),
                  let quando = cal.date(bySettingHour: hora, minute: 0, second: 0, of: dia), quando > .now else { continue }
            let a = UNMutableNotificationContent()
            a.title = "Hora de orar 🙏"
            a.body = nomes.isEmpty ? "Entra no teu quarto, fecha a porta e ora ao teu Pai, que está em secreto."
                : "Hoje, ore por: " + Array(Set(nomes)).prefix(4).joined(separator: ", ") + "."
            a.sound = Notificador.som
            await central.add(gatilho(id: "bna.o.\(n)", em: quando, conteudo: a))
        }
    }

    /// Ajuste "Esconder o nome do compromisso nos avisos" (privacidade na tela bloqueada).
    static var esconderTitulo: Bool { UserDefaults.standard.bool(forKey: "esconderTitulo") }

    static var som: UNNotificationSound? { UserDefaults.standard.object(forKey: "somLigado") as? Bool ?? true ? .default : nil }

    /// Ajuste "Horário de silêncio": nada toca nesse intervalo (ex.: 22h às 7h).
    static func emSilencio(_ d: Date) -> Bool {
        let u = UserDefaults.standard
        guard u.bool(forKey: "silencioLigado") else { return false }
        let ini = u.object(forKey: "silencioInicio") as? Int ?? 22, fim = u.object(forKey: "silencioFim") as? Int ?? 7
        let h = Calendar.current.component(.hour, from: d)
        return ini > fim ? (h >= ini || h < fim) : (h >= ini && h < fim)
    }

    /// Ajuste "Resumo da manhã": um aviso por dia com quantos compromissos tem e a frase forte do dia.
    private static func resumoDaManha(_ lista: [Compromisso], central: Lote) async {
        let u = UserDefaults.standard
        guard Assinatura.liberado, u.object(forKey: "resumoManha") as? Bool ?? true else { return }
        let hora = u.object(forKey: "resumoHora") as? Int ?? 7
        let cal = Calendar.current
        for n in 0..<7 {
            guard let dia = cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: .now)),
                  let quando = cal.date(bySettingHour: hora, minute: 0, second: 0, of: dia), quando > .now else { continue }
            let doDia = lista.filter { cal.isDate($0.inicio, inSameDayAs: dia) }
            let a = UNMutableNotificationContent()
            let nome = (u.string(forKey: "meuNome") ?? "").split(separator: " ").first.map { ", \($0)" } ?? ""
            a.title = Culto.diaDeCulto(dia) ? "Bom dia\(nome)! Hoje é dia de culto" + (Culto.igreja.isEmpty ? "" : " na \(Culto.igreja)") :
                doDia.isEmpty ? "Bom dia\(nome)! Dia livre na agenda" :
                "Bom dia\(nome)! Hoje você tem \(doDia.count) \(doDia.count == 1 ? "compromisso" : "compromissos")"
            let nomes = doDia.prefix(3).map { $0.diaInteiro ? $0.titulo : "\($0.horaTexto) \($0.titulo)" }.joined(separator: " · ")
            a.body = FraseDoDia.doDia(dia) + (nomes.isEmpty ? "" : "\n" + nomes)
            a.sound = Notificador.som
            await central.add(gatilho(id: "bna.r.\(n)", em: quando, conteudo: a))
        }
    }

    private static func gatilho(id: String, em data: Date, conteudo: UNNotificationContent) -> UNNotificationRequest {
        let comp = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: data)
        return UNNotificationRequest(identifier: id, content: conteudo,
                                     trigger: UNCalendarNotificationTrigger(dateMatching: comp, repeats: false))
    }
}

/// Guarda no aparelho a palavra de cada compromisso e o histórico de trechos já mostrados.
struct Memoria: Codable {
    struct Item: Codable { let titulo: String; let palavra: Palavra; let data: Date }
    var porCompromisso: [String: Item] = [:]
    var historico: [String] = []

    private static let chave = "memoriaPalavras.v1"

    static func ler() -> Memoria {
        guard let d = UserDefaults.standard.data(forKey: chave),
              let m = try? JSONDecoder().decode(Memoria.self, from: d) else { return Memoria() }
        return m
    }
    func gravar() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.chave) }
    }
    mutating func limpar() {
        let limite = Date.now.addingTimeInterval(-3 * 86_400)
        porCompromisso = porCompromisso.filter { $0.value.data > limite }
        if historico.count > 200 { historico = Array(historico.suffix(200)) }
    }
}


/// Número no ícone do app (Ajustes › Alertas).
enum Icone {
    static func atualizar() {
        let u = UserDefaults.standard
        let modo = u.object(forKey: "badgeModo") as? Int ?? 1
        let c = u.integer(forKey: "badgeCompromissos"), t = u.integer(forKey: "badgeTarefas")
        let n = modo == 1 ? c : modo == 2 ? t : modo == 3 ? c + t : 0
        UNUserNotificationCenter.current().setBadgeCount(n)
    }
}
