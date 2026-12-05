import SwiftUI
import EventKit
import EventKitUI

/// Criar compromisso no jeito do Hiperfoco, mais simples: uma barra embaixo.
/// Escreva ou fale "Dentista sexta às 15h" e toque no ✓. Lembrete, repetir e duração ficam em botões redondos.
struct BarraRapida: View {
    @EnvironmentObject var agenda: AgendaStore
    @Binding var aberta: Bool
    let diaBase: Date

    @State private var frase = ""
    @State private var quando = Date.now
    @State private var mexeuNaData = false
    @State private var diaInteiro = false
    @State private var duracao = UserDefaults.standard.object(forKey: "duracaoPadrao") as? Int ?? 60
    @State private var lembrete = UserDefaults.standard.object(forKey: "lembretePadrao") as? Int ?? 15
    @State private var repetir = Repeticao.nao
    @State private var escolherHora = false
    @FocusState private var foco: Bool
    @State private var bencao = Bencaos.lista.randomElement()!
    @State private var calendarioID: String?

    enum Repeticao: String, CaseIterable, Identifiable {
        case nao = "Não repete", diaria = "Todo dia", semanal = "Toda semana", mensal = "Todo mês", anual = "Todo ano"
        var id: String { rawValue }
        var regra: EKRecurrenceRule? {
            switch self {
            case .nao: nil
            case .diaria: EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
            case .semanal: EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
            case .mensal: EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)
            case .anual: EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)
            }
        }
    }

    private var titulo: String { LeitorDeFrase.ler(frase).titulo }

    var body: some View {
        VStack(spacing: 10) {
            // Ferramentas redondas
            HStack(spacing: 4) {
                Menu {
                    Picker("Lembrete", selection: $lembrete) {
                        Text("Sem lembrete").tag(-1); Text("Na hora").tag(0)
                        Text("5 min antes").tag(5); Text("15 min antes").tag(15); Text("30 min antes").tag(30)
                        Text("1 h antes").tag(60); Text("1 dia antes").tag(1440)
                    }
                } label: { ferramenta("bell.fill", "Lembrete", lembrete < 0 ? nil : rotuloLembrete) }
                Menu {
                    Picker("Repetir", selection: $repetir) { ForEach(Repeticao.allCases) { Text($0.rawValue).tag($0) } }
                } label: { ferramenta("repeat", "Repetir", repetir == .nao ? nil : repetir.rawValue) }
                Menu {
                    Picker("Duração", selection: $duracao) {
                        Text("15 min").tag(15); Text("30 min").tag(30); Text("1 hora").tag(60)
                        Text("1h30").tag(90); Text("2 horas").tag(120); Text("3 horas").tag(180)
                    }
                    Toggle("Dia todo", isOn: $diaInteiro)
                } label: { ferramenta("hourglass", "Duração", diaInteiro ? "dia todo" : rotuloDuracao) }
                Button { escolherHora.toggle() } label: { ferramenta("calendar", "Quando", rotuloQuando) }
                    .buttonStyle(.plain)
            }

            // Linha fina para escolher o calendário (cores do Calendário do iPhone).
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(agenda.calendariosGravaveis, id: \.calendarIdentifier) { cal in
                        let sel = cal.calendarIdentifier == (calendarioID ?? agenda.calendarioPadrao?.calendarIdentifier)
                        let cor = Tema.corDoCalendario(cal.cgColor)
                        Button { calendarioID = cal.calendarIdentifier } label: {
                            HStack(spacing: 5) {
                                Circle().fill(cor).frame(width: 8, height: 8)
                                Text(cal.title).font(.caption.weight(sel ? .bold : .medium)).lineLimit(1)
                            }
                            .padding(.horizontal, 10).frame(height: 26)
                            .foregroundStyle(sel ? Color.white : .primary)
                            .background(sel ? cor : Color.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }.padding(.horizontal, 2)
            }

            if escolherHora {
                DatePicker("", selection: Binding(get: { quando }, set: { quando = $0; mexeuNaData = true }),
                           displayedComponents: diaInteiro ? .date : [.date, .hourAndMinute])
                    .datePickerStyle(.wheel).labelsHidden().frame(height: 150).clipped()
            }

            if !titulo.isEmpty {
                Label("Uma palavra de \(Tema.necessidade(do: tomPrevisto)) já está separada para “\(titulo)”.", systemImage: "sparkles")
                    .font(.caption.weight(.medium)).foregroundStyle(Tema.ouro)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
            }

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "pencil.line").foregroundStyle(.secondary)
                    TextField("", text: $frase, prompt: Text(bencao).foregroundStyle(Color.secondary.opacity(0.55)))
                        .focused($foco).submitLabel(.done).onSubmit(salvar)
                        .font(.system(size: 17, weight: .medium))
                        .onChange(of: frase) { _, f in entender(f) }
                }
                .padding(.horizontal, 14).frame(height: 50)
                .background(Color.primary.opacity(0.06), in: Capsule())
                Button(action: salvar) {
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundStyle(Tema.marinho)
                        .frame(width: 50, height: 50).background(Circle().fill(Tema.ouro))
                }
                .buttonStyle(.plain).disabled(titulo.isEmpty).opacity(titulo.isEmpty ? 0.5 : 1)
                .accessibilityLabel("Salvar")
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 14, y: 4)
        .padding(.horizontal, 10).padding(.bottom, 6)
        .onAppear {
            let cal = Calendar.current
            // Sem data escrita: daqui a 1 hora (em minutos redondos de 5).
            let daqui = Date.now.addingTimeInterval(3600)
            let m = cal.component(.minute, from: daqui)
            let hm = (cal.component(.hour, from: daqui), (m + 4) / 5 * 5)
            let base = cal.isDateInToday(diaBase) ? daqui : diaBase
            quando = cal.date(bySettingHour: hm.0, minute: min(hm.1, 55), second: 0, of: base) ?? daqui
            foco = true
        }
        .task {
            // Troca a bênção clarinha do campo vazio a cada 4 segundos.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                withAnimation(.easeInOut(duration: 0.5)) { bencao = Bencaos.lista.randomElement()! }
            }
        }
    }

    private func ferramenta(_ icone: String, _ nome: String, _ detalhe: String?) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().fill(detalhe != nil ? Tema.marinho : Tema.marinho.opacity(0.10))
                Image(systemName: icone).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(detalhe != nil ? Tema.ouro : Tema.marinhoClaro)
            }.frame(width: 40, height: 40)
            Text(nome).font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary)
            Text(detalhe ?? " ").font(.system(size: 10, weight: .bold)).foregroundStyle(Tema.ouro).lineLimit(1)
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle())
    }

    private var rotuloLembrete: String { lembrete == 0 ? "na hora" : lembrete >= 1440 ? "1 dia" : lembrete >= 60 ? "\(lembrete / 60) h" : "\(lembrete) min" }
    private var rotuloDuracao: String { duracao >= 60 ? (duracao % 60 == 0 ? "\(duracao / 60) h" : "\(duracao / 60)h\(duracao % 60)") : "\(duracao) min" }
    private var rotuloQuando: String {
        let cal = Calendar.current
        let dia = cal.isDateInToday(quando) ? "hoje" : cal.isDateInTomorrow(quando) ? "amanhã" : quando.formatted(.dateTime.weekday(.abbreviated).day())
        return diaInteiro ? dia : dia + " " + quando.formatted(date: .omitted, time: .shortened)
    }
    private var tomPrevisto: String { Cerebro.compartilhado.escolher(titulo: titulo, semente: "previa")?.tom ?? "inspiracao" }

    private func entender(_ f: String) {
        let r = LeitorDeFrase.ler(f)
        guard !mexeuNaData, let d = r.data else { return }
        if r.temDia && !r.temHora {
            let hm = Calendar.current.dateComponents([.hour, .minute], from: quando)
            quando = Calendar.current.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 0, second: 0, of: d) ?? d
        } else { quando = d }
    }

    private func salvar() {
        guard !titulo.isEmpty else { return }
        let inicio = diaInteiro ? Calendar.current.startOfDay(for: quando) : quando
        let fim = diaInteiro ? inicio : inicio.addingTimeInterval(TimeInterval(duracao * 60))
        let calendario = agenda.calendariosGravaveis.first { $0.calendarIdentifier == calendarioID }
        if agenda.criar(titulo: titulo, inicio: inicio, fim: fim, diaInteiro: diaInteiro, calendario: calendario,
                        lembreteMin: lembrete, repetir: repetir.regra) {
            frase = ""
            withAnimation(.snappy) { aberta = false }
        }
    }
}

/// Editor completo do próprio iPhone (local, alertas, repetição, convidados…).
struct EditorDoCalendario: UIViewControllerRepresentable {
    let evento: EKEvent
    let loja: EKEventStore
    @Environment(\.dismiss) private var fechar

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let vc = EKEventEditViewController()
        vc.eventStore = loja
        vc.event = evento
        vc.editViewDelegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: EKEventEditViewController, context: Context) {}
    func makeCoordinator() -> Coordenador { Coordenador(fechar: { fechar() }) }

    final class Coordenador: NSObject, EKEventEditViewDelegate {
        let fechar: () -> Void
        init(fechar: @escaping () -> Void) { self.fechar = fechar }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            fechar()
        }
    }
}

/// Escolher quais calendários aparecem no app.
struct CalendariosView: View {
    @EnvironmentObject var agenda: AgendaStore
    @AppStorage("calendariosOcultosTexto") private var ocultosTexto = ""

    private var ocultos: Set<String> { Set(ocultosTexto.split(separator: "\n").map(String.init)) }

    var body: some View {
        List {
            ForEach(agenda.loja.calendars(for: .event).sorted { $0.title < $1.title }, id: \.calendarIdentifier) { c in
                Toggle(isOn: Binding(get: { !ocultos.contains(c.calendarIdentifier) }, set: { mostrar in
                    var s = ocultos
                    if mostrar { s.remove(c.calendarIdentifier) } else { s.insert(c.calendarIdentifier) }
                    ocultosTexto = s.joined(separator: "\n")
                    UserDefaults.standard.set(Array(s), forKey: "calendariosOcultos")
                    Task { await agenda.atualizar() }
                })) {
                    Label { Text(c.title) } icon: { Tema.bolinha(Tema.corDoCalendario(c.cgColor)) }
                }
            }
        }
        .navigationTitle("Calendários")
    }
}

/// Frases de bênção que aparecem clarinhas no campo vazio, ao criar um compromisso.
enum Bencaos {
    static let lista = [
        "Fazei o bem…", "Na paz do Senhor…", "Que teus gestos falem mais que tuas palavras…", "Deus estará convosco…",
        "Tudo posso naquele que me fortalece…", "Entrega o teu caminho ao Senhor…", "O Senhor é o meu pastor…",
        "Seja feita a Tua vontade…", "Graça e paz…", "Vai com Deus…", "Fica com Deus…", "Deus te abençoe…",
        "Em tudo dai graças…", "Sede fortes e corajosos…", "A alegria do Senhor é a vossa força…",
        "Amai-vos uns aos outros…", "Não temas, eu estou contigo…", "Bendito o que vem em nome do Senhor…",
        "Confia no Senhor de todo o coração…", "Busca primeiro o Reino…", "O amor tudo suporta…",
        "Este é o dia que o Senhor fez…", "Deus é fiel…", "Faça tudo com amor…", "Seja luz onde chegar…",
        "Que a paz de Cristo te guarde…", "O Senhor vai à tua frente…", "Ora e confia…",
        "Com Deus, tudo vai dar certo…", "Glória a Deus…", "Sê bondoso com quem encontrar…",
        "Fala com mansidão…", "Perdoa como foste perdoado…", "Deus cuida de ti…", "Paz seja nesta casa…",
        "Trabalha de coração, como para o Senhor…", "Persevera, a colheita vem…", "Abençoa e não amaldiçoes…",
        "Sorri, Deus está contigo…", "Leva a paz de Cristo…",
    ]
}
