import Foundation
import SwiftUI
import AVFoundation
import CryptoKit

// Voz natural (Kokoro, Apache 2.0) rodando no próprio iPhone pelo sherpa-onnx.
// O pacote (~90 MB) é baixado depois, por escolha da pessoa, do site do app
// (agendacomdeus.pages.dev/voz) e pode ser apagado nos Ajustes. Sem servidor de IA e sem custo por uso.

@MainActor
final class VozNatural: ObservableObject {
    static let shared = VozNatural()

    enum Estado: Equatable { case ausente, baixando(Double), pronta, erro(String) }
    @Published private(set) var estado: Estado = .ausente
    @Published private(set) var falando: String?
    /// Desde quando a voz está sendo preparada (do toque até o primeiro som).
    @Published private(set) var preparando: Date?
    /// Quanto a voz costuma levar para começar neste iPhone (medido nas últimas leituras).
    var esperaTipica: Double { max(1, UserDefaults.standard.object(forKey: "voz.espera") as? Double ?? 2) }
    @Published var voz: String = UserDefaults.standard.string(forKey: "vozNatural.voz") ?? "alex" {
        didSet { UserDefaults.standard.set(voz, forKey: "vozNatural.voz") }
    }
    /// A pessoa pode baixar e mesmo assim preferir a voz do iPhone.
    @Published var usar: Bool = UserDefaults.standard.object(forKey: "vozNatural.usar") as? Bool ?? true {
        didSet { UserDefaults.standard.set(usar, forKey: "vozNatural.usar"); if usar { aquecer() } }
    }

    /// Alex e Dora usam até ~700 MB de memória enquanto falam (medido no iPhone 17 Pro em 05/12).
    /// iPhone com 3 GB (XR e SE 2ª geração) não aguenta com folga: lá só as vozes do iPhone.
    /// (O modelo leve int8 foi testado e descartado: é bem mais lento no iPhone.)
    nonisolated static let suportada: Bool = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "vozSemMemoria") { return false }   // teste: "-vozSemMemoria YES"
        #endif
        return ProcessInfo.processInfo.physicalMemory >= 3_300_000_000
    }()
    nonisolated static let base = URL(string: "https://agendacomdeus.pages.dev/voz2/")!
    nonisolated static var pasta: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("VozNatural", isDirectory: true)
    }
    /// Partes do modelo durante o download (ficam se o download parar, para continuar depois).
    nonisolated static var pastaPartes: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("VozPartes")
    }
    private nonisolated static var marcaPronta: URL { pasta.appendingPathComponent("pronto2.txt") }

    var ativa: Bool { estado == .pronta && usar }
    var tamanhoTexto: String { "cerca de 330 MB" }
    var liberaTexto: String { "cerca de 350 MB" }

    private init() {
        // Versão 2: modelo completo (sem compressão). O pacote antigo (int8, com som robótico) é apagado.
        if FileManager.default.fileExists(atPath: Self.pasta.appendingPathComponent("pronto.txt").path) {
            try? FileManager.default.removeItem(at: Self.pasta)
        }
        // Pasta do modelo leve (int8) dos testes de 05/12: não é mais usada.
        let leve = Self.pasta.deletingLastPathComponent().appendingPathComponent("VozNaturalLeve")
        if FileManager.default.fileExists(atPath: leve.path) { try? FileManager.default.removeItem(at: leve) }
        if Self.suportada, FileManager.default.fileExists(atPath: Self.marcaPronta.path) { estado = .pronta }
        aquecer()
        // O modelo ocupa ~350 MB de memória: solta ao sair do app e carrega de novo ao voltar.
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in VozNatural.shared.soltar() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in VozNatural.shared.aquecer() }
        }
        // Ligação ou alarme no meio da leitura: para (o motor de áudio é desligado pelo iOS).
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { n in
            let tipo = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            if tipo == .began { Task { @MainActor in VozNatural.shared.parar() } }
        }
        // Pouca memória (iPhone antigo com muitos apps abertos): solta o modelo se não estiver lendo.
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                guard VozNatural.shared.falando == nil else { return }
                VozNatural.shared.fila.async { VozNatural.motor = nil }
            }
        }
    }

    func soltar() {
        parar()
        fila.async { VozNatural.motor = nil }
    }

    /// Carrega o modelo em segundo plano antes do primeiro toque, para a voz começar logo.
    func aquecer() {
        guard ativa else { return }
        let pasta = Self.pasta
        fila.async {
            if VozNatural.motor == nil { VozNatural.motor = Motor(pasta: pasta) }
            _ = VozNatural.motor?.tts.generate(text: "Amém.", sid: 43, speed: 1)
        }
    }

    // MARK: Baixar e apagar

    private struct Manifesto: Decodable {
        struct Modelo: Decodable { let partes: [String]; let tamanho: Int; let sha256: String }
        struct Voz: Decodable { let sid: Int; let arquivo: String }
        let falantes: Int
        let floatsPorVoz: Int
        let vozes: [String: Voz]
        let modelo: Modelo
        let tokens: String
        let espeak: [String]
    }

    private var tarefa: Task<Void, Never>?

    func baixar() {
        guard tarefa == nil, estado != .pronta else { return }
        estado = .baixando(0)
        Metricas.usar("voz.baixar")
        // Tela acesa e um tempo extra se o app for para o fundo: são ~330 MB.
        UIApplication.shared.isIdleTimerDisabled = true
        var fundo = UIBackgroundTaskIdentifier.invalid
        fundo = UIApplication.shared.beginBackgroundTask(withName: "voz") { UIApplication.shared.endBackgroundTask(fundo) }
        let terminar = { @MainActor in
            UIApplication.shared.isIdleTimerDisabled = false
            if fundo != .invalid { UIApplication.shared.endBackgroundTask(fundo); fundo = .invalid }
        }
        tarefa = Task.detached(priority: .userInitiated) {
            do {
                try await Self.baixarTudo { p in Task { @MainActor in VozNatural.shared.estado = .baixando(p) } }
                await MainActor.run { VozNatural.shared.estado = .pronta; VozNatural.shared.tarefa = nil; VozNatural.shared.aquecer(); terminar() }
            } catch {
                // As partes já baixadas ficam guardadas: tocar em Baixar de novo continua de onde parou.
                try? FileManager.default.removeItem(at: Self.pasta)
                let detalhe = (error as? URLError).map { " (código \($0.errorCode))" } ?? ""
                let semEspaco = (error as? URLError)?.code == .cannotCreateFile
                await MainActor.run {
                    if case .ausente = VozNatural.shared.estado {} else {
                        VozNatural.shared.estado = .erro(semEspaco
                            ? "Falta espaço no iPhone. Libere 750 MB e toque em Baixar de novo."
                            : "O download parou. Toque em Baixar para continuar de onde parou. Use o Wi-Fi e deixe o app aberto." + detalhe)
                    }
                    VozNatural.shared.tarefa = nil
                    terminar()
                }
            }
        }
    }

    func cancelar() {
        tarefa?.cancel(); tarefa = nil
        try? FileManager.default.removeItem(at: Self.pasta)
        try? FileManager.default.removeItem(at: Self.pastaPartes)
        estado = .ausente
    }

    func apagar() {
        parar()
        fila.async { VozNatural.motor = nil }
        try? FileManager.default.removeItem(at: Self.pasta)
        estado = .ausente
        Metricas.usar("voz.apagar")
    }

    private nonisolated static func baixarTudo(progresso: @escaping (Double) -> Void) async throws {
        let fm = FileManager.default
        // Espaço: as partes + o arquivo juntado ficam no aparelho ao mesmo tempo por um instante.
        guard temEspaco(750_000_000) else { throw URLError(.cannotCreateFile) }
        try? fm.removeItem(at: pasta)
        try fm.createDirectory(at: pasta.appendingPathComponent("espeak-ng-data"), withIntermediateDirectories: true)
        var semBackup = URLResourceValues(); semBackup.isExcludedFromBackup = true
        var p = pasta; try? p.setResourceValues(semBackup)

        let cfg = URLSessionConfiguration.default
        cfg.waitsForConnectivity = true
        cfg.timeoutIntervalForRequest = 60
        let sessao = URLSession(configuration: cfg)
        let (dm, _) = try await sessao.data(from: base.appendingPathComponent("manifesto.json"))
        let m = try JSONDecoder().decode(Manifesto.self, from: dm)

        // 1) Baixa as partes do modelo (20 MB cada) numa pasta à parte. A parte que já está
        //    completa não baixa de novo; cada parte tenta até 3 vezes.
        try fm.createDirectory(at: pastaPartes, withIntermediateDirectories: true)
        let n = m.modelo.partes.count
        let tamanhoUltima = m.modelo.tamanho - 20_000_000 * (n - 1)
        var feito = 0
        for (i, parte) in m.modelo.partes.enumerated() {
            try Task.checkCancellation()
            let alvo = pastaPartes.appendingPathComponent(parte)
            let esperado = i == n - 1 ? tamanhoUltima : 20_000_000
            let atual = (try? fm.attributesOfItem(atPath: alvo.path)[.size] as? Int) ?? -1
            if atual != esperado {
                try? fm.removeItem(at: alvo)
                var tentativa = 0
                while true {
                    do {
                        let (arq, resp) = try await sessao.download(from: base.appendingPathComponent(parte))
                        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                        try fm.moveItem(at: arq, to: alvo)
                        break
                    } catch {
                        tentativa += 1
                        if tentativa >= 3 || error is CancellationError { throw error }
                        try await Task.sleep(for: .seconds(2))
                    }
                }
            }
            feito += esperado
            progresso(min(0.93, Double(feito) / Double(m.modelo.tamanho) * 0.93))
        }

        // 2) Junta num arquivo só e confere o SHA-256.
        let destino = pasta.appendingPathComponent("model.onnx")
        fm.createFile(atPath: destino.path, contents: nil)
        let saida = try FileHandle(forWritingTo: destino)
        var hash = SHA256()
        for parte in m.modelo.partes {
            let dados = try Data(contentsOf: pastaPartes.appendingPathComponent(parte), options: .mappedIfSafe)
            hash.update(data: dados)
            try saida.write(contentsOf: dados)
        }
        try saida.close()
        let hex = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard hex == m.modelo.sha256 else {
            try? fm.removeItem(at: pastaPartes)   // parte estragada: na próxima baixa tudo de novo
            throw URLError(.cannotDecodeContentData)
        }
        try? fm.removeItem(at: pastaPartes)
        progresso(0.95)

        // tokens + dados do espeak-ng (só português)
        let (tk, _) = try await sessao.data(from: base.appendingPathComponent(m.tokens))
        try tk.write(to: pasta.appendingPathComponent("tokens.txt"))
        for rel in m.espeak {
            try Task.checkCancellation()
            let (d, resp) = try await sessao.data(from: base.appendingPathComponent("espeak/" + rel.replacingOccurrences(of: "/", with: "__")))
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let alvo = pasta.appendingPathComponent("espeak-ng-data").appendingPathComponent(rel)
            try fm.createDirectory(at: alvo.deletingLastPathComponent(), withIntermediateDirectories: true)
            try d.write(to: alvo)
        }
        progresso(0.98)

        // voices.bin: o modelo espera as 54 vozes; só Alex e Dora vêm preenchidas, o resto fica em zero.
        let bytesPorVoz = m.floatsPorVoz * 4
        var vozes = Data(count: bytesPorVoz * m.falantes)
        for (_, v) in m.vozes {
            let (d, _) = try await sessao.data(from: base.appendingPathComponent(v.arquivo))
            guard d.count == bytesPorVoz else { throw URLError(.cannotDecodeContentData) }
            vozes.replaceSubrange(v.sid * bytesPorVoz ..< (v.sid + 1) * bytesPorVoz, with: d)
        }
        try vozes.write(to: pasta.appendingPathComponent("voices.bin"))
        try "ok".write(to: marcaPronta, atomically: true, encoding: .utf8)
        progresso(1)
    }

    nonisolated static func temEspaco(_ bytes: Int64) -> Bool {
        guard let livre = try? URL.homeDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        else { return true }
        return livre >= bytes
    }

    // MARK: Falar

    /// Criado e usado só dentro da fila (carregar o modelo leva alguns segundos).
    private nonisolated(unsafe) static var motor: Motor?
    private let fila = DispatchQueue(label: "voz.natural", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private let tocador = AVAudioPlayerNode()
    private var geracao = 0
    private var pendentes = 0
    private var terminouDeGerar = false

    /// Motor do sherpa-onnx (carrega o modelo uma vez; leva alguns segundos).
    private final class Motor: @unchecked Sendable {
        let tts: SherpaOnnxOfflineTtsWrapper
        init(pasta: URL) {
            let kokoro = sherpaOnnxOfflineTtsKokoroModelConfig(
                model: pasta.appendingPathComponent("model.onnx").path,
                voices: pasta.appendingPathComponent("voices.bin").path,
                tokens: pasta.appendingPathComponent("tokens.txt").path,
                dataDir: pasta.appendingPathComponent("espeak-ng-data").path,
                lang: "pt-br")
            let modelo = sherpaOnnxOfflineTtsModelConfig(kokoro: kokoro, numThreads: min(4, ProcessInfo.processInfo.activeProcessorCount))
            var cfg = sherpaOnnxOfflineTtsConfig(model: modelo, maxNumSentences: 1)
            tts = SherpaOnnxOfflineTtsWrapper(config: &cfg)
        }
    }

    private var sid: Int { voz == "dora" ? 42 : 43 }

    /// Dois filtros "notch" (corte estreito) em 4.800 Hz e 9.600 Hz, Q 8. Medido no Mac:
    /// o pico tonal cai de 55–69 para 7–11, o mesmo nível da gravação limpa da abertura.
    nonisolated static func semApito(_ x: [Float], taxa: Double) -> [Float] {
        var y = x
        for f0 in [4800.0, 9600.0] where f0 < taxa / 2 {
            let w = 2 * Double.pi * f0 / taxa, al = sin(w) / (2 * 8), c = cos(w), a0 = 1 + al
            let b0 = 1 / a0, b1 = -2 * c / a0, b2 = 1 / a0, a1 = -2 * c / a0, a2 = (1 - al) / a0
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
            for i in y.indices {
                let v = Double(y[i])
                let o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
                x2 = x1; x1 = v; y2 = y1; y1 = o
                y[i] = Float(o)
            }
        }
        return y
    }

    func alternar(_ texto: String) {
        if falando == texto { parar(); return }
        falar(texto)
    }

    func falar(_ texto: String) {
        parar()
        guard estado == .pronta else { return }
        geracao += 1
        let minha = geracao
        falando = texto
        preparando = .now
        pendentes = 0
        terminouDeGerar = false
        prepararAudio()
        let frases = Self.frases(texto)
        let sid = self.sid
        let pasta = Self.pasta
        fila.async { [weak self] in
            if VozNatural.motor == nil { VozNatural.motor = Motor(pasta: pasta) }
            guard let motor = VozNatural.motor else { return }
            for f in frases {
                let atual = DispatchQueue.main.sync { self?.geracao == minha }
                if !atual { return }
                let audio = motor.tts.generate(text: f, sid: sid, speed: 0.95)
                // Modelo completo não tem o apito do int8 (medido no Mac): sem filtro.
                let amostras = audio.samples
                let taxa = Double(audio.sampleRate)
                DispatchQueue.main.async { self?.tocar(amostras, taxa: taxa, geracao: minha) }
            }
            DispatchQueue.main.async {
                guard let self, self.geracao == minha else { return }
                self.terminouDeGerar = true
                if self.pendentes == 0 { self.falando = nil }
            }
        }
        Metricas.usar("voz.natural.falar")
    }

    func parar() {
        geracao += 1
        tocador.stop()
        pendentes = 0
        falando = nil
        preparando = nil
    }

    private func prepararAudio() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        if engine.attachedNodes.contains(tocador) == false {
            engine.attach(tocador)
            let formato = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
            engine.connect(tocador, to: engine.mainMixerNode, format: formato)
        }
        if !engine.isRunning { try? engine.start() }
    }

    private func tocar(_ amostras: [Float], taxa: Double, geracao g: Int) {
        guard g == geracao, !amostras.isEmpty,
              let formato = AVAudioFormat(standardFormatWithSampleRate: taxa, channels: 1),
              let buf = AVAudioPCMBuffer(pcmFormat: formato, frameCapacity: AVAudioFrameCount(amostras.count)) else { return }
        buf.frameLength = AVAudioFrameCount(amostras.count)
        amostras.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: amostras.count) }
        if let p = preparando {   // primeiro som: guarda quanto demorou (média com as anteriores)
            let s = Date().timeIntervalSince(p)
            if s < 60 { UserDefaults.standard.set((esperaTipica * 2 + s) / 3, forKey: "voz.espera") }
            preparando = nil
        }
        pendentes += 1
        tocador.scheduleBuffer(buf) { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.geracao == g else { return }
                self.pendentes -= 1
                if self.pendentes == 0 && self.terminouDeGerar { self.falando = nil }
            }
        }
        if !tocador.isPlaying { tocador.play() }
    }

    /// Quebra o texto em frases curtas: a primeira fica pronta rápido e a leitura começa logo.
    nonisolated static func frases(_ texto: String) -> [String] {
        var partes: [String] = []
        var atual = ""
        for ch in texto {
            atual.append(ch)
            if ".!?;:".contains(ch), atual.count > 25 {
                partes.append(atual.trimmingCharacters(in: .whitespaces)); atual = ""
            } else if ch == ",", atual.count > 140 {
                partes.append(atual.trimmingCharacters(in: .whitespaces)); atual = ""
            }
        }
        let resto = atual.trimmingCharacters(in: .whitespacesAndNewlines)
        if !resto.isEmpty { partes.append(resto) }
        return partes
    }
}

// MARK: - Ajustes › Voz natural

struct SecaoVozNatural: View {
    @ObservedObject private var voz = VozNatural.shared
    @ObservedObject private var falador = Falador.shared
    @State private var confirmarApagar = false
    private let exemplo = "O Senhor é o meu pastor; nada me faltará. Deitar-me faz em verdes pastos, guia-me mansamente a águas tranquilas."

    var body: some View {
        Section {
            // Todas as vozes num só menu: Alex, Dora e as vozes do iPhone.
            HStack {
                Text("Voz")
                Spacer()
                MenuVozes(mostrarNome: true)
            }
            Button {
                falador.alternar(exemplo)
            } label: {
                let tocando = voz.falando == exemplo || falador.falando == exemplo
                Label(tocando ? "Parar" : "Ouvir exemplo", systemImage: tocando ? "stop.circle.fill" : "play.circle.fill")
            }
            // Voz natural (Alex e Dora) no mesmo quadro: baixar, progresso ou apagar.
            switch voz.estado {
            case .ausente where !VozNatural.suportada, .erro where !VozNatural.suportada:
                Text("Alex e Dora precisam de um iPhone com mais memória (iPhone XS ou mais novo). Use uma voz Aprimorada do iPhone no menu Voz, acima: ela também soa humana.")
                    .font(.callout).foregroundStyle(.secondary)
            case .ausente, .erro:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Ouça os versículos com uma voz bem humana, que roda no seu iPhone, sem internet depois de baixar.")
                        .font(.callout)
                    if case .erro(let m) = voz.estado { Text(m).font(.caption).foregroundStyle(.red) }
                }
                Button { voz.baixar() } label: {
                    Label("Baixar voz natural (\(voz.tamanhoTexto))", systemImage: "arrow.down.circle.fill")
                }
                Text("Use o Wi-Fi. Você pode apagar quando quiser.").font(.caption).foregroundStyle(.secondary)
            case .baixando(let p):
                VStack(alignment: .leading, spacing: 8) {
                    Text("Baixando a voz… \(Int(p * 100))%").font(.callout)
                    ProgressView(value: p).tint(Tema.ouro)
                }
                Button("Cancelar", role: .destructive) { voz.cancelar() }
            case .pronta:
                Label("Alex e Dora baixadas. Escolha no menu Voz, acima.", systemImage: "checkmark.circle.fill")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Apagar voz natural", role: .destructive) { confirmarApagar = true }
                    .confirmationDialog("Apagar a voz natural?", isPresented: $confirmarApagar, titleVisibility: .visible) {
                        Button("Apagar (libera \(voz.liberaTexto))", role: .destructive) { voz.apagar() }
                    } message: { Text("Os versículos voltam a ser lidos pela voz do iPhone. Você pode baixar de novo quando quiser.") }
            }
            NavigationLink("Licenças de código aberto") { LicencasView() }
        } header: { Text("Voz de leitura") } footer: {
            Text("Alex e Dora (Kokoro, licença Apache 2.0) rodam no próprio iPhone, sem internet depois de baixar. As vozes Aprimorada e Premium do iPhone também soam humanas: o atalho para baixar está no fim da lista de vozes.")
        }
    }
}


/// Lista das vozes em português do iPhone, com amostra e escolha.
struct ListaVozesApple: View {
    @AppStorage("voz.apple") private var escolhida = ""
    @ObservedObject private var falador = Falador.shared
    private let exemplo = "O Senhor é o meu pastor; nada me faltará."

    static func nome(_ v: AVSpeechSynthesisVoice) -> String {
        let q: String
        switch v.quality {
        case .premium: q = "Premium"
        case .enhanced: q = "Aprimorada"
        default: q = "Padrão"
        }
        // O iPhone já põe "(Aprimorada)" no nome de algumas vozes: não repetir.
        return v.name.localizedCaseInsensitiveContains(q) ? v.name : "\(v.name) · \(q)"
    }

    private var vozes: [AVSpeechSynthesisVoice] {
        Falador.vozesPT
            .filter { $0.quality != .default }   // só Aprimorada e Premium: as simples soam robóticas
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }

    var body: some View {
        List {
            Section {
                ForEach(vozes, id: \.identifier) { v in
                    let atual = (escolhida.isEmpty ? Falador.melhorVoz?.identifier : escolhida) == v.identifier
                    HStack {
                        Button {
                            escolhida = v.identifier
                            VozNatural.shared.usar = false
                            falador.amostra(v, texto: exemplo)
                        } label: {
                            HStack {
                                Image(systemName: atual ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(atual ? Tema.ouro : .secondary)
                                Text(Self.nome(v)).foregroundStyle(.primary)
                            }
                        }
                        Spacer()
                        Button { falador.amostra(v, texto: exemplo) } label: {
                            Image(systemName: "play.circle").font(.title3).foregroundStyle(Tema.ouro)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            } footer: {
                Text("Para ter vozes mais humanas (Luciana ou Felipe Aprimorada e Premium), baixe grátis no iPhone: Ajustes > Acessibilidade > Conteúdo Falado > Vozes > Português (Brasil). Depois volte aqui e escolha.")
            }
        }
        .navigationTitle("Voz do iPhone")
        .onDisappear { falador.parar() }
    }
}


/// Menu de vozes ao lado do ícone de som: Alex, Dora, vozes do iPhone e atalho para baixar a voz Aprimorada.
struct MenuVozes: View {
    var mostrarNome = false
    @ObservedObject private var natural = VozNatural.shared
    @AppStorage("voz.apple") private var vozApple = ""
    @State private var comoBaixar = false

    private var vozesApple: [AVSpeechSynthesisVoice] {
        Falador.vozesPT
            .filter { $0.quality != .default }   // só Aprimorada e Premium: as simples soam robóticas
            .sorted { ($0.quality.rawValue, $0.name) > ($1.quality.rawValue, $1.name) }
    }

    var body: some View {
        Menu {
            if VozNatural.suportada { Section("Voz natural") {
                if natural.estado == .pronta {
                    escolha("Alex", marcada: natural.ativa && natural.voz == "alex") { natural.voz = "alex"; natural.usar = true }
                    escolha("Dora", marcada: natural.ativa && natural.voz == "dora") { natural.voz = "dora"; natural.usar = true }
                } else if case .baixando(let p) = natural.estado {
                    Text("Baixando Alex e Dora… \(Int(p * 100))%")
                } else {
                    Button { natural.baixar() } label: { Label("Baixar Alex e Dora (\(natural.tamanhoTexto))", systemImage: "arrow.down.circle") }
                }
            } }
            Section("Voz do iPhone") {
                let atual = Falador.melhorVoz?.identifier
                ForEach(vozesApple, id: \.identifier) { v in
                    escolha(ListaVozesApple.nome(v), marcada: !natural.ativa && atual == v.identifier) {
                        vozApple = v.identifier; natural.usar = false
                    }
                }
                Button { comoBaixar = true } label: { Label("Baixar voz Aprimorada da Apple", systemImage: "arrow.down.app") }
            }
        } label: {
            if mostrarNome {
                HStack(spacing: 4) {
                    Text(nomeAtual)
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .foregroundStyle(Tema.ouro)
            } else {
                Image(systemName: "person.wave.2").foregroundStyle(Tema.ouro)
            }
        }
        .accessibilityLabel("Escolher voz")
        .alert("Voz Aprimorada da Apple (grátis)", isPresented: $comoBaixar) {
            Button("Abrir Ajustes") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            Button("Agora não", role: .cancel) {}
        } message: {
            Text("No app Ajustes do iPhone:\nAcessibilidade > Conteúdo Falado > Vozes > Português (Brasil)\nBaixe Luciana ou Felipe (Aprimorada ou Premium). Depois volte e escolha aqui.")
        }
    }

    private var nomeAtual: String {
        if natural.ativa { return natural.voz == "dora" ? "Dora" : "Alex" }
        return Falador.melhorVoz.map { ListaVozesApple.nome($0) } ?? "Padrão"
    }

    private func escolha(_ nome: String, marcada: Bool, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            if marcada { Label(nome, systemImage: "checkmark") } else { Text(nome) }
        }
    }
}


#if DEBUG
// MARK: Autoteste no iPhone (só build de teste). Abrir com "-autoteste YES".
// Resultado em Documents/autoteste.txt e a fala gerada em Documents/autoteste.wav.
extension VozNatural {
    nonisolated static func memoriaMB() -> Int {
        var info = task_vm_info_data_t()
        var n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return kr == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    private func medir(_ texto: String) async -> (String, [Float], Int) {
        let pasta = Self.pasta, sid = self.sid, frases = Self.frases(texto)
        return await withCheckedContinuation { c in
            fila.async {
                let t0 = Date()
                if VozNatural.motor == nil { VozNatural.motor = Motor(pasta: pasta) }
                let carga = Date().timeIntervalSince(t0)
                var primeira = 0.0, todas: [Float] = [], taxa = 24_000
                let t1 = Date()
                for (i, f) in frases.enumerated() {
                    guard let m = VozNatural.motor else { break }
                    let a = m.tts.generate(text: f, sid: sid, speed: 0.95)
                    taxa = Int(a.sampleRate)
                    todas += a.samples
                    if i == 0 { primeira = Date().timeIntervalSince(t1) }
                }
                let total = Date().timeIntervalSince(t1), fala = Double(todas.count) / Double(taxa)
                c.resume(returning: (String(format: "carregar modelo %.1f s · 1ª frase pronta %.1f s · gerar tudo %.1f s para %.1f s de fala (%.1fx mais rápido que a fala)",
                                            carga, primeira, total, fala, fala / max(total, 0.01)), todas, taxa))
            }
        }
    }

    private static func gravarWav(_ x: [Float], taxa: Int, em url: URL) {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(UInt32(36 + x.count * 2)); d.append(contentsOf: Array("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(UInt32(taxa)); u32(UInt32(taxa * 2)); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(UInt32(x.count * 2))
        for v in x { u16(UInt16(bitPattern: Int16(max(-1, min(1, v)) * 32767))) }
        try? d.write(to: url)
    }

    func autoteste() async {
        var linhas: [String] = []
        let arquivo = URL.documentsDirectory.appending(path: "autoteste.txt")
        func log(_ s: String) { linhas.append(s); try? linhas.joined(separator: "\n").write(to: arquivo, atomically: true, encoding: .utf8) }
        func espera(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        UIApplication.shared.isIdleTimerDisabled = true   // tela acesa durante o teste
        defer { UIApplication.shared.isIdleTimerDisabled = false }
        log("voz natural \(Self.suportada ? "disponível" : "indisponível (pouca memória)") · memória do aparelho \(ProcessInfo.processInfo.physicalMemory / 1_000_000) MB · núcleos \(ProcessInfo.processInfo.activeProcessorCount)")
        log("espaço: pede 1 TB -> \(Self.temEspaco(1_000_000_000_000)) (esperado false) · pede 1 MB -> \(Self.temEspaco(1_000_000)) (esperado true)")
        await espera(5)
        log("memória do app parado: \(Self.memoriaMB()) MB")
        if estado != .pronta {
            let t0 = Date(); baixar()
            while true { await espera(2); if case .baixando = estado { continue }; break }
            log("download: \(estado) em \(Int(Date().timeIntervalSince(t0))) s")
        }
        guard estado == .pronta else { log("FIM: voz não baixou"); return }

        // 1) Carga fria + velocidade + pico de memória
        soltar(); await espera(2)
        let antes = Self.memoriaMB()
        var pico = antes
        let amostrador = Task { while !Task.isCancelled { pico = max(pico, Self.memoriaMB()); try? await Task.sleep(for: .milliseconds(100)) } }
        let texto = "Espera no SENHOR, encoraja-te, e que teu coração seja fortalecido; espera, pois, no SENHOR. Salmos 27:14. Você está sendo chamada a esperar no Senhor, fortalecida no meio da espera, enquanto Deus fala com você com voz calma neste momento de compromisso."
        let (resumo, audio, taxa) = await medir(texto)
        amostrador.cancel()
        log(resumo)
        log("memória: antes \(antes) MB · pico \(pico) MB · depois \(Self.memoriaMB()) MB")
        Self.gravarWav(audio, taxa: taxa, em: URL.documentsDirectory.appending(path: "autoteste.wav"))

        // 2) Leitura de verdade até o fim
        var t0 = Date(); falar(texto)
        while falando != nil && Date().timeIntervalSince(t0) < 90 { await espera(0.2) }
        log(String(format: "leitura completa: %@ em %.1f s", falando == nil ? "terminou sozinha" : "TRAVOU (ainda falando)", Date().timeIntervalSince(t0)))

        // 3) Ligação no meio da leitura (interrupção simulada)
        falar(texto); await espera(3)
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(),
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        await espera(1)
        log("interrupção (ligação): \(falando == nil ? "parou certo" : "CONTINUOU marcado como falando")")
        t0 = Date(); falar("Teste depois da ligação.")
        while falando != nil && Date().timeIntervalSince(t0) < 30 { await espera(0.2) }
        log("fala depois da interrupção: \(falando == nil ? "ok" : "TRAVOU")")

        // 4) Aviso de pouca memória com a voz parada
        await espera(1); let m1 = Self.memoriaMB()
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        await espera(3)
        log("aviso de pouca memória: \(m1) MB -> \(Self.memoriaMB()) MB")

        // 5) Sair e voltar ao app (bloquear o iPhone)
        aquecer(); await espera(8)
        falar(texto); await espera(2)
        let m2 = Self.memoriaMB()
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        await espera(3)
        log("bloquear durante a leitura: \(falando == nil ? "leitura parou" : "AINDA FALANDO") · memória \(m2) -> \(Self.memoriaMB()) MB")
        NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)
        await espera(10)
        t0 = Date(); falar("Voltei ao app.")
        while falando != nil && Date().timeIntervalSince(t0) < 30 { await espera(0.2) }
        log(String(format: "voltar ao app: memória %d MB · fala %@ em %.1f s", Self.memoriaMB(), falando == nil ? "ok" : "TRAVOU", Date().timeIntervalSince(t0)))

        // 6) Ler 10 vezes seguidas (vazamento de memória)
        let m3 = Self.memoriaMB()
        for _ in 0..<10 { _ = await medir("O Senhor é meu pastor, nada me faltará.") }
        log("10 leituras seguidas: memória \(m3) -> \(Self.memoriaMB()) MB")
        log("FIM")
        UserDefaults.standard.removeObject(forKey: "autoteste.fica2")
        UserDefaults.standard.removeObject(forKey: "vozSemMemoria")
    }
}
#endif


/// Créditos e licenças das peças de código aberto da voz natural.
/// O espeak-ng é GPL-3: quem recebe o app tem direito ao código-fonte (ver `codigoFonte`).
struct LicencasView: View {
    static let codigoFonte = URL(string: "https://agendacomdeus.pages.dev/codigo")!
    var body: some View {
        List {
            Section {
                Text("A voz natural (Alex e Dora) usa programas de código aberto. Agradecemos aos seus autores.")
            }
            Section("Kokoro — Apache 2.0") { Text("Modelo de voz Kokoro-82M, de hexgrad. Licença Apache 2.0.") }
            Section("sherpa-onnx — Apache 2.0") { Text("Motor de voz sherpa-onnx, de k2-fsa / Next-gen Kaldi. Licença Apache 2.0.") }
            Section("ONNX Runtime — MIT") { Text("ONNX Runtime, da Microsoft. Licença MIT.") }
            Section("espeak-ng — GPL 3.0") {
                Text("espeak-ng, dos autores do eSpeak NG. Licença GNU GPL versão 3 ou posterior. Você pode receber, estudar, alterar e redistribuir o código-fonte deste programa e do app que o usa, nos termos da GPL.")
                Link("Código-fonte e textos das licenças", destination: Self.codigoFonte)
            }
        }
        .navigationTitle("Licenças")
        .navigationBarTitleDisplayMode(.inline)
    }
}


/// Faixa no alto da tela enquanto a voz carrega: "Preparando a voz… 3", contando até começar.
struct FaixaPreparandoVoz: View {
    @ObservedObject private var natural = VozNatural.shared
    @ObservedObject private var falador = Falador.shared
    var body: some View {
        let inicio = natural.preparando ?? falador.preparando
        let espera = natural.preparando != nil ? natural.esperaTipica : 1.5
        ZStack {
            if let inicio {
                TimelineView(.periodic(from: .now, by: 0.25)) { tl in
                    let falta = Int(ceil(espera - tl.date.timeIntervalSince(inicio)))
                    HStack(spacing: 10) {
                        ProgressView().tint(Tema.ouro)
                        Text(falta > 0 ? "Preparando a voz… \(falta)" : "Quase lá…")
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Tema.ouro.opacity(0.4)))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityLabel("Preparando a voz")
            }
        }
        .animation(.snappy, value: inicio)
        .allowsHitTesting(false)
    }
}
