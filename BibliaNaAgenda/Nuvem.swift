import Foundation
import SwiftUI
import CryptoKit
import UIKit

/// Ajustes › iCloud: leva os ajustes e o Livro das Respostas para os outros aparelhos com o mesmo Apple ID.
/// Usa o armazenamento de chave-valor do iCloud (até 1 MB), sem servidor próprio.
/// Agenda e tarefas já sincronizam sozinhas pelo Calendário e Lembretes do iPhone.
@MainActor
enum Nuvem {
    static let chaves = [
        "meuNome", "minhaIgreja", "diasCulto", "horariosCulto", "oracaoLigada", "oracaoHora",
        "calendarioPadrao", "lembretePadrao", "duracaoPadrao", "inicioSemana", "mostrarDiaTodo", "calendariosOcultos",
        "minutosPalavra", "perguntarComoFoi", "avisoNaHora", "somLigado", "badgeModo",
        "silencioLigado", "silencioInicio", "silencioFim", "resumoManha", "resumoHora",
        "tema", "corDestaque", "textoDoIphone", "tamanhoTexto", "compacto", "mostrarFrase",
        "mostrarFim", "mostrarVela", "mostrarConcluidos", "vibrar",
        "velas", "carteiraPromessas", "grifos", "umAnoDia", "umAnoUltimo", "quizUltimo", "quizSeguidos", "quizAcertos",
        "cultosNoCalendarioIgreja", "datasCristas", "aniversarios", "campanhas", "dizimoLigado", "dizimoDia",
        "resumoNoite", "noiteHora", "telaInicial", "botoesCompactos", "cerebro.gosto.v1", "cerebro.vistos.v1", "perfil.v1", "jogo.quiz.pontos", "jogo.quiz.dia", "igreja.local.v1", "gestos.v1", "diario.caridade.v1", "altar.dias.v1", "altar.recorde", "jogo.quiz.vistas",
    ]
    private static let kvs = NSUbiquitousKeyValueStore.default
    private static var aplicando = false
    private static var ultimoEnviado = ""
    /// Retrato dos ajustes + livro, para só enviar quando algo mudou de verdade.
    private static func retrato() -> String {
        let u = UserDefaults.standard
        // Dados binários entram pelo resumo (SHA256) do conteúdo inteiro: a descrição de Data só mostra o tamanho.
        func resumo(_ v: Any) -> String {
            if let d = v as? Data { return SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
            return "\(v)"
        }
        let a = chaves.map { "\($0)=\(u.object(forKey: $0).map(resumo) ?? "")" }.joined(separator: "|")
        return a + "#" + (LivroStore.shared.dados().map(resumo) ?? "")
    }
    private static var envio: Task<Void, Never>?

    /// Fica true quando o iCloud (chave-valor) estiver ligado no perfil do app (entitlement ubiquity-kvstore).
    static let disponivelNoBuild = true
    static var ligada: Bool { disponivelNoBuild && ligadaNoAjuste }
    static var ligadaNoAjuste: Bool { UserDefaults.standard.object(forKey: "icloudLigado") as? Bool ?? false }
    /// iCloud entrou no iPhone? (sem conta, nada é sincronizado)
    static var contaDisponivel: Bool { FileManager.default.ubiquityIdentityToken != nil }

    static func iniciar() {
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: kvs, queue: .main) { _ in
            Task { @MainActor in baixar() }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in agendarEnvio() }
        }
        // Ao sair do app, envia na hora o que ainda estava esperando os 2 s.
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in if envio != nil { envio?.cancel(); envio = nil; enviar() } }
        }
        kvs.synchronize()
        if ligada { baixar() }
    }

    /// Junta várias mudanças seguidas num envio só.
    static func agendarEnvio() {
        guard ligada, !aplicando else { return }
        envio?.cancel()
        envio = Task { try? await Task.sleep(for: .seconds(2)); if !Task.isCancelled { enviar() } }
    }

    static func enviar() {
        guard ligada else { return }
        let r = retrato()
        guard r != ultimoEnviado else { return }
        ultimoEnviado = r
        let u = UserDefaults.standard
        var usado = 0
        for k in chaves {
            if let v = u.object(forKey: k) {
                kvs.set(v, forKey: k)
                usado += k.utf8.count + tamanho(v)
            } else { kvs.removeObject(forKey: k) }
        }
        // O iCloud chave-valor aceita 1 MB no total: o Livro só vai se couber junto com o resto (com folga).
        if let d = LivroStore.shared.dados(), d.count + usado < 950_000 { kvs.set(d, forKey: "livro.json") }
        kvs.set(Date.now, forKey: "nuvem.quando")
        kvs.synchronize()
        u.set(Date.now.timeIntervalSinceReferenceDate, forKey: "nuvem.ultimo")
    }

    static func forcarEnvio() { ultimoEnviado = ""; enviar() }

    static func baixar() {
        guard ligada else { return }
        aplicando = true
        defer { aplicando = false }
        let u = UserDefaults.standard
        var juntou = false
        for k in chaves {
            guard let v = kvs.object(forKey: k) else { continue }
            if let m = juntar(k, local: u.object(forKey: k), nuvem: v) {
                u.set(m, forKey: k)
                if !iguais(m, v) { juntou = true }
            } else { u.set(v, forKey: k) }
        }
        if let d = kvs.data(forKey: "livro.json") { LivroStore.shared.substituir(d) }
        // o que veio da nuvem não precisa voltar; se juntamos algo deste aparelho, sobe a versão juntada
        ultimoEnviado = juntou ? "" : retrato()
        if juntou { Task { @MainActor in enviar() } }
        u.set(Date.now.timeIntervalSinceReferenceDate, forKey: "nuvem.ultimo")
        Task { await AgendaStore.shared.atualizar() }
    }
}

extension Nuvem {
    fileprivate static func tamanho(_ v: Any) -> Int {
        if let d = v as? Data { return d.count }
        if let l = v as? [String] { return l.reduce(0) { $0 + $1.utf8.count + 4 } }
        return String(describing: v).utf8.count
    }
    private static func iguais(_ a: Any, _ b: Any) -> Bool {
        if let x = a as? Data, let y = b as? Data { return x == y }
        if let x = a as? [String], let y = b as? [String] { return x == y }
        if let x = a as? Int, let y = b as? Int { return x == y }
        return false
    }

    /// Junta o que este aparelho tem com o que veio do iCloud, para nenhum dos dois perder gestos, dias do altar,
    /// diário ou pontos. Devolve nil quando a chave não precisa de junção (vale o que veio da nuvem).
    fileprivate static func juntar(_ k: String, local: Any?, nuvem: Any) -> Any? {
        guard let local else { return nil }
        switch k {
        case Altar.chave:
            guard let a = local as? [String], let b = nuvem as? [String] else { return nil }
            return Array(Set(a).union(b).sorted().suffix(800))
        case Altar.chaveRecorde, "jogo.quiz.pontos":
            return max((local as? Int) ?? 0, (nuvem as? Int) ?? 0)
        case Gestos.chave:
            guard let a = (local as? Data).flatMap({ try? JSONDecoder().decode(Gestos.Dados.self, from: $0) }),
                  let b = (nuvem as? Data).flatMap({ try? JSONDecoder().decode(Gestos.Dados.self, from: $0) }) else { return nil }
            var m = Gestos.Dados()
            m.n = a.n.merging(b.n) { max($0, $1) }
            let sa = Set(a.unicos)
            m.unicos = Array((a.unicos + b.unicos.filter { !sa.contains($0) }).suffix(1_500))
            return try? JSONEncoder().encode(m)
        case DiarioCaridade.chave:
            guard let a = (local as? Data).flatMap({ try? JSONDecoder().decode([GestoDeAmor].self, from: $0) }),
                  let b = (nuvem as? Data).flatMap({ try? JSONDecoder().decode([GestoDeAmor].self, from: $0) }) else { return nil }
            var vistos = Set<String>()
            let l = (a + b).filter { vistos.insert($0.id).inserted }.sorted { $0.data > $1.data }
            return try? JSONEncoder().encode(Array(l.prefix(2_000)))
        default:
            return nil
        }
    }
}

struct SecaoNuvem: View {
    @AppStorage("icloudLigado") private var ligado = false
    @AppStorage("nuvem.ultimo") private var ultimo: Double = 0

    var body: some View {
        Section {
            Toggle(isOn: $ligado) { Label("Sincronizar com iCloud", systemImage: "icloud.fill") }
                .disabled(!Nuvem.contaDisponivel && !ligado)
                .onChange(of: ligado) { _, novo in if novo { Nuvem.baixar(); Nuvem.forcarEnvio() } }
            if ligado {
                Button("Sincronizar agora") { Nuvem.forcarEnvio() }
                if ultimo > 0 {
                    Text("Última vez: \(Date(timeIntervalSinceReferenceDate: ultimo).formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: { Text("iCloud") } footer: {
            Text(Nuvem.contaDisponivel
                 ? "Leva seus ajustes, igreja, cultos e o Livro das Respostas para seus outros aparelhos com o mesmo Apple ID. Agenda e tarefas já sincronizam pelo Calendário e Lembretes."
                 : "Entre no iCloud em Ajustes do iPhone para sincronizar.")
        }
    }
}
