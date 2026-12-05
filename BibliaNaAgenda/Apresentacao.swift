import SwiftUI
import AVFoundation

// MARK: - Leitura em voz alta dos versículos

/// Lê o versículo em voz alta com a voz mais natural do iPhone em português do Brasil
/// (Premium > Aprimorada > padrão). Tudo no aparelho, sem internet.
@MainActor
final class Falador: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = Falador()
    @Published private(set) var falando: String?   // texto que está sendo lido agora
    /// Desde quando a voz do iPhone está carregando (do toque até o primeiro som).
    @Published private(set) var preparando: Date?
    private let sintetizador = AVSpeechSynthesizer()

    override init() {
        super.init()
        sintetizador.delegate = self
        sintetizador.usesApplicationAudioSession = true
    }

    /// Lista das vozes pt-BR, lida uma vez em segundo plano (ler a lista na hora travava o menu).
    nonisolated(unsafe) private static var cacheVozes: [AVSpeechSynthesisVoice]?
    nonisolated static var vozesPT: [AVSpeechSynthesisVoice] {
        if let c = cacheVozes { return c }
        let v = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "pt-BR" }
        cacheVozes = v
        return v
    }
    /// Chamado ao abrir o app: lê a lista antes do primeiro toque e relê quando uma voz nova é baixada.
    nonisolated static func prepararVozes() {
        Task.detached(priority: .utility) { cacheVozes = nil; _ = vozesPT }
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: nil) { _ in
            cacheVozes = nil
            Task.detached(priority: .utility) { _ = vozesPT }
        }
    }

    /// A melhor voz pt-BR instalada no aparelho.
    static var melhorVoz: AVSpeechSynthesisVoice? {
        // Voz escolhida em Ajustes › Voz de leitura.
        if let id = UserDefaults.standard.string(forKey: "voz.apple"), let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        return vozesPT.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "pt-BR")
    }

    /// Verdadeiro quando só há a voz simples (mais robótica) instalada.
    static var soVozSimples: Bool { (melhorVoz?.quality ?? .default) == .default }

    func alternar(_ texto: String) {
        // Com a voz natural baixada, ela lê no lugar da voz do iPhone.
        if VozNatural.shared.ativa {
            if falando != nil { parar() }
            VozNatural.shared.alternar(texto)
            return
        }
        if falando == texto { parar(); return }
        sintetizador.stopSpeaking(at: .immediate)
        VozAbertura.shared.parar()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let fala = AVSpeechUtterance(string: texto)
        fala.voice = Self.melhorVoz
        fala.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92   // um pouco mais calmo
        fala.preUtteranceDelay = 0.1
        falando = texto
        preparando = .now
        sintetizador.speak(fala)
        Metricas.usar("versiculo.ouvir")
    }

    func parar() {
        sintetizador.stopSpeaking(at: .immediate)
        falando = nil
        preparando = nil
    }

    /// Toca um exemplo com uma voz do iPhone (lista de vozes nos Ajustes).
    func amostra(_ voz: AVSpeechSynthesisVoice, texto: String) {
        sintetizador.stopSpeaking(at: .immediate)
        VozNatural.shared.parar()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let fala = AVSpeechUtterance(string: texto)
        fala.voice = voz
        fala.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        falando = texto + voz.identifier
        sintetizador.speak(fala)
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        Task { @MainActor in self.preparando = nil }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        let t = u.speechString
        Task { @MainActor in if self.falando == t { self.falando = nil; self.preparando = nil } }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        let t = u.speechString
        Task { @MainActor in
            guard self.falando == t else { return }
            self.falando = nil
            self.preparando = nil
            // Com a música da abertura tocando, a sessão de áudio continua ativa.
            if !MusicaAbertura.shared.tocando {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
    }
}

/// Ícone de som ao lado do versículo: toca para ouvir, toca de novo para parar.
struct BotaoOuvir: View {
    let texto: String
    @ObservedObject private var falador = Falador.shared
    @ObservedObject private var natural = VozNatural.shared
    @State private var dica = false
    @AppStorage("voz.dicaVista") private var dicaVista = false

    var body: some View {
        let tocando = falador.falando == texto || natural.falando == texto
        Button {
            falador.alternar(texto)
            if !tocando && !natural.ativa && Falador.soVozSimples && !dicaVista { dica = true; dicaVista = true }
        } label: {
            Image(systemName: tocando ? "stop.circle.fill" : "speaker.wave.2.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Tema.ouro)
                .symbolEffect(.variableColor.iterative, isActive: tocando)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tocando ? "Parar leitura" : "Ouvir versículo")
        .alert("Voz mais natural", isPresented: $dica) {
            Button("Entendi", role: .cancel) {}
        } message: {
            Text("Para uma voz bem mais humana, baixe a Voz natural (Alex ou Dora) em Ajustes > Voz natural do app. É grátis.")
        }
    }
}

/// O versículo com o botão de ouvir ao lado.
struct VersiculoComSom: View {
    let texto: String
    var referencia: String? = nil
    var mensagem: String? = nil   // a explicação abaixo do versículo: também é lida
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("“\(texto)”").font(.body).fontDesign(.serif).italic()
                .frame(maxWidth: .infinity, alignment: .leading)
            BotaoOuvir(texto: [texto, referencia.map(Versiculo.falado), mensagem]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
        }
    }
}

extension Versiculo {
    /// "Sl 23:1" vira algo que a voz lê bem: "Sl 23, versículo 1".
    static func falado(_ ref: String) -> String {
        ref.replacingOccurrences(of: ":", with: ", versículo ")
    }
}


// MARK: - Música de fundo da abertura

/// "God Gives Me Hope" (Harmony of Heaven, Pixabay, licença livre para uso comercial).
/// Usa a sessão .ambient: respeita o modo silencioso e não para a música de outros apps.
@MainActor
final class MusicaAbertura: ObservableObject {
    static let shared = MusicaAbertura()
    @Published var ligada = UserDefaults.standard.object(forKey: "abertura.musica") as? Bool ?? true {
        didSet { UserDefaults.standard.set(ligada, forKey: "abertura.musica"); ligada ? tocar() : player?.setVolume(0, fadeDuration: 0.6) }
    }
    private var player: AVAudioPlayer?
    var tocando: Bool { player?.isPlaying == true }
    private let volumeNormal: Float = 0.35

    func tocar() {
        guard ligada else { return }
        if player == nil, let url = Bundle.main.url(forResource: "abertura_musica", withExtension: "m4a") {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.volume = 0
            player?.prepareToPlay()
        }
        if player?.isPlaying == false { player?.play() }
        player?.setVolume(volumeNormal, fadeDuration: 3)
    }

    /// Baixa a música enquanto a voz lê o versículo.
    func abaixar(_ sim: Bool) {
        guard ligada, let player else { return }
        if !player.isPlaying { player.play() }
        player.setVolume(sim ? 0.06 : volumeNormal, fadeDuration: 0.8)
    }

    func encerrar() {
        guard let p = player else { return }
        p.setVolume(0, fadeDuration: 1.5)
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            p.stop()
            if player === p { player = nil }
        }
    }
}

// MARK: - Voz do Alex na abertura

/// Falas fixas da abertura gravadas com a voz "Alex" do Kokoro (Apache 2.0), geradas no Mac
/// e guardadas no app (alex_*.m4a). Sem internet e sem custo. Respeita o modo silencioso.
@MainActor
final class VozAbertura: ObservableObject {
    static let shared = VozAbertura()
    @Published private(set) var falando: String?
    private var player: AVAudioPlayer?

    func falar(_ nome: String, depois atraso: Double = 0, forcar: Bool = false) {
        guard forcar || MusicaAbertura.shared.ligada,
              let url = Bundle.main.url(forResource: nome, withExtension: "m4a") else { return }
        Task {
            if atraso > 0 { try? await Task.sleep(for: .seconds(atraso)) }
            parar()
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .spokenAudio, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
            p.volume = 1
            p.play()
            player = p
            falando = nome
            MusicaAbertura.shared.abaixar(true)
            try? await Task.sleep(for: .seconds(p.duration + 0.2))
            if player === p { falando = nil; MusicaAbertura.shared.abaixar(false) }
        }
    }

    func parar() {
        player?.stop()
        player = nil
        if falando != nil { falando = nil; MusicaAbertura.shared.abaixar(false) }
    }
}
