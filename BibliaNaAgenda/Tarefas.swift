import SwiftUI
import EventKit

/// Tarefas = Lembretes do iPhone (ficam no iCloud e aparecem no app Lembretes, no Mac e no relógio).
struct Tarefa: Identifiable, Hashable {
    let id: String
    let titulo: String
    let prazo: Date?
    let temHora: Bool
    let feita: Bool
    let repete: Bool
    let cor: Color

    var atrasada: Bool {
        guard let prazo, !feita else { return false }
        return temHora ? prazo < .now : prazo < Calendar.current.startOfDay(for: .now)
    }
}

@MainActor
final class TarefasStore: ObservableObject {
    static let shared = TarefasStore()

    @Published private(set) var liberado = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    @Published private(set) var pendentes: [Tarefa] = []
    @Published private(set) var feitasHoje: [Tarefa] = []
    @Published var celebrar: String?

    private var loja: EKEventStore { AgendaStore.shared.loja }
    private var cache: [String: EKReminder] = [:]

    func pedirAcesso() async {
        liberado = (try? await loja.requestFullAccessToReminders()) ?? false
        await carregar()
    }

    /// Pendentes até o fim do dia escolhido (as atrasadas sobem para hoje sozinhas) + sem data; e feitas hoje.
    func carregar(dia: Date = .now) async {
        liberado = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        guard liberado else { return }
        let cal = Calendar.current
        let fimDoDia = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: dia)) ?? cal.startOfDay(for: dia).addingTimeInterval(86400)
        let listas = loja.calendars(for: .reminder)

        let todas = await buscar(loja.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: listas))
        let pend = todas.filter { r in
            guard let d = r.dueDateComponents.flatMap({ cal.date(from: $0) }) else { return true }
            return d < fimDoDia
        }
        let inicioHoje = cal.startOfDay(for: .now)
        let feitas = await buscar(loja.predicateForCompletedReminders(withCompletionDateStarting: inicioHoje,
                                                                       ending: inicioHoje.addingTimeInterval(86_400), calendars: listas))
        cache = Dictionary((pend + feitas).map { ($0.calendarItemIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        pendentes = pend.map(converter).sorted(by: ordem)
        feitasHoje = feitas.map(converter)
        UserDefaults.standard.set(pendentes.count, forKey: "badgeTarefas")
        Icone.atualizar()
    }

    private func buscar(_ p: NSPredicate) async -> [EKReminder] {
        await withCheckedContinuation { cont in
            loja.fetchReminders(matching: p) { r in cont.resume(returning: r ?? []) }
        }
    }

    private func converter(_ r: EKReminder) -> Tarefa {
        let comps = r.dueDateComponents
        return Tarefa(id: r.calendarItemIdentifier, titulo: r.title ?? "", prazo: comps.flatMap { Calendar.current.date(from: $0) },
                      temHora: comps?.hour != nil, feita: r.isCompleted, repete: r.hasRecurrenceRules,
                      cor: r.calendar.map { Tema.corDoCalendario($0.cgColor) } ?? Tema.ouro)
    }

    /// Atrasadas primeiro, depois as de hoje por hora, depois sem data.
    private func ordem(_ a: Tarefa, _ b: Tarefa) -> Bool {
        switch (a.prazo, b.prazo) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: return a.titulo < b.titulo
        }
    }

    // MARK: Ações

    func criar(_ frase: String, dia: Date, repetirTodoDia: Bool = false) {
        let r = LeitorDeFrase.ler(frase)
        guard !r.titulo.isEmpty, let lista = loja.defaultCalendarForNewReminders() else { return }
        let t = EKReminder(eventStore: loja)
        t.title = r.titulo
        t.calendar = lista
        let cal = Calendar.current
        let quando = r.data ?? dia
        var comps = cal.dateComponents([.year, .month, .day], from: quando)
        if r.temHora {
            let hm = cal.dateComponents([.hour, .minute], from: quando)
            comps.hour = hm.hour; comps.minute = hm.minute
            t.addAlarm(EKAlarm(absoluteDate: quando))
        }
        t.dueDateComponents = comps
        if repetirTodoDia { t.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)) }
        try? loja.save(t, commit: true)
        Metricas.usar("tarefa.criar")
        Task { await carregar(dia: dia) }
    }

    func alternar(_ t: Tarefa, dia: Date) {
        guard let r = cache[t.id] else { return }
        r.isCompleted.toggle()
        try? loja.save(r, commit: true)
        if r.isCompleted {
            Metricas.usar("tarefa.feita")
            let restam = pendentes.filter { $0.id != t.id }.count
            celebrar = restam == 0 ? "Tudo feito hoje. Glória a Deus!" : Self.vivas.randomElement()
        }
        Task { await carregar(dia: dia) }
    }

    func adiarParaAmanha(_ t: Tarefa, dia: Date) {
        guard let r = cache[t.id] else { return }
        let cal = Calendar.current
        let base = max(cal.startOfDay(for: .now), cal.startOfDay(for: t.prazo ?? .now))
        let amanha = cal.date(byAdding: .day, value: 1, to: base) ?? base.addingTimeInterval(86400)
        var comps = cal.dateComponents([.year, .month, .day], from: amanha)
        if t.temHora, let p = t.prazo {
            let hm = cal.dateComponents([.hour, .minute], from: p); comps.hour = hm.hour; comps.minute = hm.minute
        }
        r.dueDateComponents = comps
        try? loja.save(r, commit: true)
        Task { await carregar(dia: dia) }
    }

    /// Adiar rápido (15 min, 1 h): conta a partir de agora ou do prazo, o que for mais tarde.
    func adiar(_ t: Tarefa, minutos: Int, dia: Date) {
        let base = (t.temHora ? t.prazo : nil).map { max($0, .now) } ?? .now
        definirPrazo(t, para: base.addingTimeInterval(TimeInterval(minutos * 60)), dia: dia)
        celebrar = minutos >= 60 ? "Adiada 1 hora" : "Adiada \(minutos) min"
    }

    /// Prazo com hora (e lembrete na hora).
    func definirPrazo(_ t: Tarefa, para quando: Date, dia: Date) {
        guard let r = cache[t.id] else { return }
        r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: quando)
        r.alarms?.forEach { r.removeAlarm($0) }
        r.addAlarm(EKAlarm(absoluteDate: quando))
        try? loja.save(r, commit: true)
        Task { await carregar(dia: dia) }
    }

    func mover(_ t: Tarefa, para novo: Date, dia: Date) {
        guard let r = cache[t.id] else { return }
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: novo)
        if t.temHora { let hm = cal.dateComponents([.hour, .minute], from: novo); comps.hour = hm.hour; comps.minute = hm.minute }
        r.dueDateComponents = comps
        try? loja.save(r, commit: true)
        Task { await carregar(dia: dia) }
    }

    func repetirTodoDia(_ t: Tarefa, dia: Date) {
        guard let r = cache[t.id] else { return }
        if r.hasRecurrenceRules { r.recurrenceRules?.forEach { r.removeRecurrenceRule($0) } }
        else { r.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)) }
        try? loja.save(r, commit: true)
        Task { await carregar(dia: dia) }
    }

    /// Cópia da tarefa apagada, para o "Desfazer".
    struct Copia { let titulo: String; let lista: EKCalendar?; let prazo: DateComponents?; let alarmes: [Date]; let regras: [EKRecurrenceRule]; let dia: Date }
    @Published var apagada: Copia?

    func apagar(_ t: Tarefa, dia: Date) {
        guard let r = cache[t.id] else { return }
        apagada = Copia(titulo: r.title ?? "", lista: r.calendar, prazo: r.dueDateComponents,
                        alarmes: (r.alarms ?? []).compactMap(\.absoluteDate), regras: r.recurrenceRules ?? [], dia: dia)
        try? loja.remove(r, commit: true)
        Task { await carregar(dia: dia) }
    }

    func desfazerApagar() {
        guard let c = apagada else { return }
        let t = EKReminder(eventStore: loja)
        t.title = c.titulo
        t.calendar = c.lista ?? loja.defaultCalendarForNewReminders()
        t.dueDateComponents = c.prazo
        c.alarmes.forEach { t.addAlarm(EKAlarm(absoluteDate: $0)) }
        c.regras.forEach { t.addRecurrenceRule($0) }
        try? loja.save(t, commit: true)
        apagada = nil
        Task { await carregar(dia: c.dia) }
    }

    static let vivas = ["Glória a Deus!", "Bem feito, servo fiel!", "Mais uma vencida!", "Deus abençoe o seu trabalho!",
                        "Aleluia, feito!", "Fiel no pouco!", "Um passo de fé!"]
}

/// Quadro fixo abaixo da agenda: checklist simples, bonito e esperto.
struct QuadroTarefas: View {
    @EnvironmentObject var tarefas: TarefasStore
    let dia: Date
    @State private var nova = ""
    @State private var verFeitas = false
    @State private var alturaLista: CGFloat = 44
    @FocusState private var foco: Bool

    private var lista: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(tarefas.pendentes) { t in
                LinhaTarefa(t: t, dia: dia)
                Divider().padding(.leading, 50)
            }
            if tarefas.pendentes.isEmpty {
                Text(tarefas.feitasHoje.isEmpty ? "Nada pendente. Que dia abençoado!" : "Tudo feito hoje. Glória a Deus!")
                    .font(.callout).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.vertical, 8)
            }
            if !tarefas.feitasHoje.isEmpty {
                Button { withAnimation(.snappy) { verFeitas.toggle() } } label: {
                    HStack {
                        Text("Feitas hoje (\(tarefas.feitasHoje.count))").font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.down").font(.caption.bold()).rotationEffect(.degrees(verFeitas ? 180 : 0))
                        Spacer()
                    }.foregroundStyle(.secondary).padding(.horizontal, 14).padding(.vertical, 8)
                }.buttonStyle(.plain)
                if verFeitas { ForEach(tarefas.feitasHoje) { LinhaTarefa(t: $0, dia: dia) } }
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Label("Tarefas", systemImage: "checklist").font(.headline).fixedSize()
                if tarefas.liberado {
                    TextField("", text: $nova, prompt: Text("Nova… ex.: pagar luz 15h").foregroundStyle(Color.secondary.opacity(0.55)))
                        .focused($foco).submitLabel(.done).font(.subheadline)
                        .padding(.horizontal, 10).frame(height: 32)
                        .background(Color.primary.opacity(0.05), in: Capsule())
                        .onSubmit { guard !nova.isEmpty else { return }; tarefas.criar(nova, dia: dia); nova = ""; foco = true }
                } else { Spacer() }
                if !tarefas.pendentes.isEmpty || !tarefas.feitasHoje.isEmpty {
                    Text("\(tarefas.feitasHoje.count)/\(tarefas.feitasHoje.count + tarefas.pendentes.count)")
                        .font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(Tema.ouro)
                }
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 6)

            if !tarefas.liberado {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Suas tarefas ficam no iCloud, junto com o app Lembretes.").font(.callout).foregroundStyle(.secondary)
                    Button("Usar minhas tarefas") { Task { await tarefas.pedirAcesso() } }
                        .buttonStyle(.borderedProminent).tint(Tema.marinho)
                }.padding(.horizontal, 16).padding(.bottom, 14)
            } else {
                Divider().padding(.leading, 14)

                // Lista com altura limitada: o quadro fica fixo embaixo e rola por dentro.
                // A altura acompanha as tarefas (sem espaço vazio) até o limite; passou disso, rola por dentro.
                ScrollView {
                    lista.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alturaLista = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(max(alturaLista, 1), 114))
            }
        }
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .top) {
            if let c = tarefas.celebrar {
                Text(c).font(.callout.bold()).foregroundStyle(Tema.marinho)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Tema.ouro, in: Capsule())
                    .offset(y: -18)
                    .transition(.scale.combined(with: .opacity))
                    .task(id: c) { try? await Task.sleep(for: .seconds(2)); withAnimation { tarefas.celebrar = nil } }
            }
        }
        .animation(.spring(duration: 0.4), value: tarefas.celebrar)
        .sensoryFeedback(.success, trigger: tarefas.feitasHoje.count) { _, _ in Aparencia.vibrar }
        .task(id: dia) { await tarefas.carregar(dia: dia) }
    }
}

struct LinhaTarefa: View {
    @EnvironmentObject var tarefas: TarefasStore
    let t: Tarefa
    let dia: Date
    @State private var mudarDia = false
    @State private var escolherPrazo = false

    var body: some View {
        HStack(spacing: 10) {
            Button { withAnimation(.snappy) { tarefas.alternar(t, dia: dia) } } label: {
                Image(systemName: t.feita ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(t.feita ? Tema.ouro : t.cor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(t.feita ? "Marcar como não feita" : "Concluir")
            HStack(spacing: 8) {
                Text(t.titulo).strikethrough(t.feita).foregroundStyle(t.feita ? .secondary : .primary)
                    .lineLimit(1).layoutPriority(1)
                if !t.feita {
                    // Toque no prazo para escolher dia e hora.
                    Button { escolherPrazo = true } label: {
                        if t.temHora, let p = t.prazo {
                            TimelineView(.periodic(from: .now, by: 30)) { _ in
                                Label(Contagem.texto(ate: p), systemImage: t.repete ? "repeat" : "timer")
                                    .foregroundStyle(Contagem.cor(ate: p))
                            }
                        } else if t.atrasada, let p = t.prazo {
                            Label(p.formatted(.dateTime.day().month(.abbreviated)), systemImage: "exclamationmark.circle")
                                .foregroundStyle(Contagem.vermelho)
                        } else {
                            Image(systemName: t.repete ? "repeat" : "clock")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain).font(.caption.weight(.medium)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if !t.feita {
                HStack(spacing: 6) {
                    BotaoAdiar(texto: "15m") { tarefas.adiar(t, minutos: 15, dia: dia) }
                    BotaoAdiar(texto: "1h") { tarefas.adiar(t, minutos: 60, dia: dia) }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .contentShape(Rectangle())
        .deslizar(
            esquerda: [AcaoDeslizar(titulo: "Mudar dia", icone: "calendar", cor: Tema.marinhoClaro) { mudarDia = true }],
            direita: [AcaoDeslizar(titulo: "Amanhã", icone: "arrow.turn.down.right", cor: Tema.ouro) { tarefas.adiarParaAmanha(t, dia: dia) },
                      AcaoDeslizar(titulo: "Excluir", icone: "trash", cor: Color(red: 0.75, green: 0.28, blue: 0.25)) { tarefas.apagar(t, dia: dia) }])
        .sheet(isPresented: $escolherPrazo) {
            PrazoView(titulo: t.titulo, inicial: t.temHora ? (t.prazo ?? .now) : Contagem.proximaHora()) {
                tarefas.definirPrazo(t, para: $0, dia: dia)
            }
        }
        .sheet(isPresented: $mudarDia) {
            MudarDiaView(titulo: t.titulo, atual: t.prazo ?? .now) { tarefas.mover(t, para: $0, dia: dia) }
        }
        .contextMenu {
            Button("Para amanhã", systemImage: "arrow.turn.down.right") { tarefas.adiarParaAmanha(t, dia: dia) }
            Button(t.repete ? "Parar de repetir" : "Repetir todo dia", systemImage: "repeat") { tarefas.repetirTodoDia(t, dia: dia) }
            Button("Apagar", systemImage: "trash", role: .destructive) { tarefas.apagar(t, dia: dia) }
        }
    }
}

/// Contagem regressiva do prazo: "faltam 1h 20min", "faltam 5 min", "atrasada há 10 min".
enum Contagem {
    static let vermelho = Color(red: 0.75, green: 0.28, blue: 0.25)

    static func texto(ate p: Date, agora: Date = .now) -> String {
        let min = Int((p.timeIntervalSince(agora) / 60).rounded(.up))
        if min > 0 { return duracao(min) }
        let atraso = -Int((p.timeIntervalSince(agora) / 60).rounded(.down))
        return atraso < 1 ? "agora" : "−" + duracao(atraso)
    }

    static func cor(ate p: Date) -> Color {
        let s = p.timeIntervalSinceNow
        return s < 0 ? vermelho : s < 15 * 60 ? .orange : s < 60 * 60 ? Tema.ouro : .secondary
    }

    private static func duracao(_ m: Int) -> String {
        if m < 60 { return "\(m) min" }
        if m < 24 * 60 { return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)min" }
        let d = m / (24 * 60); return d == 1 ? "1 dia" : "\(d) dias"
    }

    static func proximaHora() -> Date {
        let cal = Calendar.current
        return cal.date(bySettingHour: min(cal.component(.hour, from: .now) + 1, 23), minute: 0, second: 0, of: .now) ?? .now
    }
}

/// Botãozinho redondo de adiar rápido.
struct BotaoAdiar: View {
    let texto: String
    let acao: () -> Void
    var body: some View {
        Button(action: acao) {
            Text("+" + texto).font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(Tema.marinho)
                .padding(.horizontal, 8).frame(height: 26)
                .background(Tema.ouro.opacity(0.18), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Adiar " + (texto == "1h" ? "1 hora" : "15 minutos"))
    }
}

/// Escolher prazo (dia e hora) de uma tarefa, com atalhos.
struct PrazoView: View {
    let titulo: String
    let definir: (Date) -> Void
    @State private var quando: Date
    @Environment(\.dismiss) private var fechar

    init(titulo: String, inicial: Date, definir: @escaping (Date) -> Void) {
        self.titulo = titulo; self.definir = definir
        _quando = State(initialValue: inicial)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ForEach([("30 min", 30), ("1 hora", 60), ("2 horas", 120), ("Fim do dia", -1)], id: \.0) { nome, m in
                        Button(nome) {
                            let d = m < 0 ? (Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: .now) ?? .now)
                                          : Date.now.addingTimeInterval(TimeInterval(m * 60))
                            definir(d); fechar()
                        }
                        .buttonStyle(.bordered).tint(Tema.marinho).font(.callout.weight(.semibold))
                    }
                }
                DatePicker("", selection: $quando, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.wheel).labelsHidden()
            }
            .padding()
            .navigationTitle("Prazo de “\(titulo)”").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { fechar() } }
                ToolbarItem(placement: .confirmationAction) { Button("Pronto") { definir(quando); fechar() }.bold() }
            }
        }
        .presentationDetents([.medium])
    }
}
