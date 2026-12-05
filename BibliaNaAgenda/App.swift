import SwiftUI
import SwiftData
import UserNotifications

@main
struct BibliaNaAgendaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var agenda = AgendaStore.shared
    @StateObject private var loja = Assinatura.shared   // escuta compras/renovações desde a abertura
    @Environment(\.scenePhase) private var fase
    @AppStorage("premiumTeste") private var premiumTeste = false
    @AppStorage("abertura.v2.vista") private var apresentacaoVista = false
    /// Quem nunca respondeu as perguntas nem começou o teste vê as perguntas antes da cobrança.
    @State private var perguntasPrimeiro = Perfil.ler() == nil && UserDefaults.standard.object(forKey: "testeFim") == nil
        && !UserDefaults.standard.bool(forKey: "jornada.mostrada")

    var body: some Scene {
        WindowGroup {
            Group {
                // Primeira abertura: telas que mostram o que o app faz, antes de tudo.
                if !apresentacaoVista && !Capturar.premium && !Capturar.tela {
                    AberturaView(aoTerminar: { withAnimation(.easeInOut(duration: 0.8)) { perguntasPrimeiro = false; apresentacaoVista = true } })
                }
                // Portão: 3 dias grátis com tudo liberado; depois, só com a compra única.
                else if !Capturar.premium && (loja.ativo || (Assinatura.simulacaoPermitida && premiumTeste)) { RaizView() }
                else if perguntasPrimeiro {
                    // Primeira abertura: as 8 perguntas vêm antes da tela de cobrança.
                    JornadaView(aoTerminar: { withAnimation { perguntasPrimeiro = false } })
                        .onAppear { UserDefaults.standard.set(true, forKey: "jornada.mostrada") }
                }
                else { AssinaturaView(portao: true) }
            }
                .overlay(alignment: .top) { FaixaPreparandoVoz().padding(.top, 2) }
                .task {
                    Falador.prepararVozes()
                    // Voz natural: carrega o modelo depois que o app abriu, para falar sem demora.
                    Task { try? await Task.sleep(for: .seconds(3)); VozNatural.shared.aquecer() }
                    #if DEBUG
                    // "-autoteste YES" fica guardado até terminar: se o app sair da tela, abrir de novo continua o teste.
                    let d = UserDefaults.standard
                    if d.volatileDomain(forName: UserDefaults.argumentDomain)["autoteste"] != nil {
                        d.set(true, forKey: "autoteste.fica2")
                    }
                    d.removeObject(forKey: "autoteste.fica"); d.removeObject(forKey: "vozLeve")   // sobras do teste do modelo leve
                    if d.bool(forKey: "autoteste.fica2") { Task { await VozNatural.shared.autoteste() } }
                    #endif
                    // Só em teste (Debug): abre com "-printPremium", mostra a tela do Premium e salva o print em Documents.
                    if Capturar.premium { await Capturar.quandoVisivel("premium.png") }
                    else if Capturar.tela { await Capturar.quandoVisivel("tela.png") }
                }
                .environmentObject(agenda)
                .environmentObject(TarefasStore.shared)
                .modifier(AparenciaRaiz())   // tema, cor de destaque e tamanho do texto
                // Toque no widget: abre o app no compromisso.
                .onOpenURL { url in
                    if let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value {
                        agenda.abrirID = id
                        Metricas.usar("widget.abrir")
                    }
                }
        }
        .modelContainer(Armazem.container)
        .onChange(of: fase) { _, nova in
            if nova == .active {
                Task {
                    await loja.conferir(); await agenda.atualizar()
                    // Pacote do mês: versículos, frases e orações novas (só baixa; nada sai do aparelho).
                    if await Pacote.atualizarSePreciso() { await agenda.atualizar() }
                }
            }
        }
    }
}

enum Armazem {
    static let container: ModelContainer = {
        do { return try ModelContainer(for: Resposta.self) }
        catch {
            // Se o banco local estiver corrompido, abre em memória para não travar o app.
            Metricas.erro("Abrir banco local", error)
            if let memoria = try? ModelContainer(for: Resposta.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)) { return memoria }
            // Último recurso: banco num arquivo novo, separado do que corrompeu.
            let novo = URL.applicationSupportDirectory.appending(path: "respostas-\(UUID().uuidString).store")
            return (try? ModelContainer(for: Resposta.self, configurations: ModelConfiguration(url: novo)))
                ?? { fatalError("Sem banco local: \(error)") }()
        }
    }()
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in Nuvem.iniciar() }   // Ajustes › iCloud
        Notificador.registrarCategorias()
        Gosto.aoRegistrar = { s, p in
            Voz.registrar(s, p)
            Task { @MainActor in
                if s == .mandou { Gestos.somar(.envio) }
                if s == .leuMais { Gestos.somar(.leitura, unico: "mais." + p.referencia + "." + Date.now.formatted(.iso8601.year().month().day())) }
            }
        }   // o jeito de falar se calibra pelo impacto
        // Lê a Bíblia e os temas em segundo plano, para a primeira tela não travar.
        Task.detached(priority: .utility) {
            _ = BibliaCompleta.compartilhada.nome("GEN")
            _ = Cerebro.compartilhado.totalTemas
        }
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .sound, .list] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if response.actionIdentifier == "LEMBRAR15" {
            // Repete o mesmo aviso daqui a 15 minutos.
            let c = response.notification.request.content
            let req = UNNotificationRequest(identifier: response.notification.request.identifier + ".15", content: c,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 15 * 60, repeats: false))
            try? await center.add(req)
            return
        }
        if info["tipo"] as? String == "palavra", response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let id = info["id"] as? String
            await MainActor.run { AgendaStore.shared.abrirID = id; AgendaStore.shared.sinal(.abriuAviso, id: id); Metricas.usar("notificacao.abrir") }
            return
        }
        guard let tipo = info["tipo"] as? String, tipo == "comofoi" else { return }
        let texto = (response as? UNTextInputNotificationResponse)?.userText
        await MainActor.run {
            if let texto, !texto.trimmingCharacters(in: .whitespaces).isEmpty {
                LivroRespostas.guardar(info: info, resposta: texto)
            } else {
                AgendaStore.shared.pedirResposta = PedidoResposta(info: info)
            }
        }
    }
}

/// Print da tela pelo próprio app, para a ficha da loja. Só existe em Debug.
@MainActor
enum Capturar {
    #if DEBUG
    static let premium = ProcessInfo.processInfo.arguments.contains("-printPremium")
    static let livro = ProcessInfo.processInfo.arguments.contains("-printLivro")
    static let tela = livro || ProcessInfo.processInfo.arguments.contains("-printTela")
    #else
    static let premium = false, livro = false, tela = false
    #endif
    /// Espera a tela ficar ativa (iPhone desbloqueado e o app na frente) e mais 5 s para os preços chegarem.
    static func quandoVisivel(_ nome: String) async {
        var log = ""
        for i in 0..<120 {
            let cenas = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            log = "tentativa \(i): " + cenas.map { "\($0.activationState.rawValue)" }.joined(separator: ",")
            if cenas.contains(where: { $0.activationState == .foregroundActive }) { break }
            try? await Task.sleep(for: .seconds(1))
        }
        try? await Task.sleep(for: .seconds(5))
        salvar(nome)
        let pasta = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? log.write(to: pasta.appendingPathComponent("captura.txt"), atomically: true, encoding: .utf8)
    }
    static func salvar(_ nome: String) {
        let ws = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let w = ws.compactMap({ $0.keyWindow }).first ?? ws.flatMap({ $0.windows }).first else { return }
        let img = UIGraphicsImageRenderer(bounds: w.bounds).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: false) }
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(nome)
        try? img.pngData()?.write(to: url)
    }
}
