import SwiftUI
import StoreKit

/// Modelo "teste e compra": 3 dias grátis com tudo liberado, depois R$ 4,90 uma vez (sem assinatura).
/// O teste é um "não consumível" de R$ 0 (regra 3.1.1 da Apple para teste de compra única):
/// a data da "compra" do teste vale em todos os aparelhos e não volta ao reinstalar.
@MainActor
final class Assinatura: ObservableObject {
    static let shared = Assinatura()
    static let produtoID = "com.cristianstassun.biblianaagenda.vitalicio"
    /// IDs antigos de assinatura (nunca vendidos) continuam valendo, por segurança.
    static let testeID = "com.cristianstassun.biblianaagenda.teste7dias"
    static let diasDeTeste = 3
    static let ids = [produtoID, "com.cristianstassun.biblianaagenda.anual", "com.cristianstassun.biblianaagenda.mensal"]

    @Published private(set) var comprado = UserDefaults.standard.bool(forKey: "premiumAtivo")
    @Published private(set) var testeFim = UserDefaults.standard.object(forKey: "testeFim") as? Date
    @Published private(set) var produto: Product?
    @Published private(set) var produtoTeste: Product?
    /// Tudo liberado: comprou, está nos 3 dias ou ainda no 1º dia (cortesia antes de ativar o teste).
    var ativo: Bool { comprado || emTeste || emCortesia }
    /// Primeiro dia de uso livre, sem nenhuma tela de cobrança. A faixa pede para ativar os 3 dias (compra de R$ 0).
    var emCortesia: Bool { !comprado && testeFim == nil && Self.fimCortesia > .now }
    nonisolated static var fimCortesia: Date {
        let u = UserDefaults.standard
        if let d = u.object(forKey: "primeiraAbertura") as? Date { return d.addingTimeInterval(86_400) }
        u.set(Date.now, forKey: "primeiraAbertura")
        return Date.now.addingTimeInterval(86_400)
    }
    var emTeste: Bool { (testeFim ?? .distantPast) > .now }
    var testeAcabou: Bool { !comprado && testeFim != nil && !emTeste }
    var diasRestantes: Int {
        guard let f = testeFim, f > .now else { return 0 }
        return max(1, Int(ceil(f.timeIntervalSinceNow / 86_400)))
    }
    @Published var comprando = false
    @Published var erro: String?
    private var escuta: Task<Void, Never>?

    private init() {
        escuta = Task { [weak self] in
            for await r in Transaction.updates {
                if case .verified(let t) = r { await t.finish() }
                await self?.conferir()
            }
        }
    }

    /// Lê as compras válidas no aparelho (sem servidor, sem dados pessoais).
    func conferir() async {
        var ok = false, inicio: Date?
        for await r in Transaction.currentEntitlements {
            guard case .verified(let t) = r, t.revocationDate == nil else { continue }
            if Self.ids.contains(t.productID) { ok = true }
            if t.productID == Self.testeID { inicio = min(inicio ?? t.originalPurchaseDate, t.originalPurchaseDate) }
        }
        comprado = ok
        UserDefaults.standard.set(ok, forKey: "premiumAtivo")
        if let i = inicio {
            let fim = i.addingTimeInterval(TimeInterval(Self.diasDeTeste * 86_400))
            testeFim = fim
            UserDefaults.standard.set(fim, forKey: "testeFim")
        }
    }

    func carregar() async {
        guard produto == nil || produtoTeste == nil else { return }
        let lista = (try? await Product.products(for: [Self.produtoID, Self.testeID])) ?? []
        produto = lista.first { $0.id == Self.produtoID }
        produtoTeste = lista.first { $0.id == Self.testeID }
    }

    /// Compra única. Devolve true quando liberou.
    func comprar() async -> Bool { await adquirir(teste: false) }
    /// Começa os 3 dias grátis (R$ 0). Devolve true quando liberou.
    func comecarTeste() async -> Bool { await adquirir(teste: true) }

    private func adquirir(teste: Bool) async -> Bool {
        erro = nil
        await carregar()
        guard let p = teste ? produtoTeste : produto else { erro = "Não foi possível falar com a App Store. Tente de novo."; return false }
        comprando = true
        defer { comprando = false }
        do {
            switch try await p.purchase() {
            case .success(let v):
                if case .verified(let t) = v { await t.finish() }
                await conferir()
                if ativo { await AgendaStore.shared.atualizar() }
                return ativo
            case .pending: erro = "Compra aguardando aprovação."
            default: break
            }
        } catch { erro = "A compra não foi concluída. Tente de novo." }
        return false
    }

    func restaurar() async {
        try? await AppStore.sync()
        await conferir()
    }

    /// "Simular Premium" do ADM só vale nos builds de teste; na App Store (Release) não existe.
    nonisolated static let simulacaoPermitida: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    /// Para quem não é tela (avisos agendados): comprado, nos 3 dias ou "Simular Premium" do ADM (só em teste).
    nonisolated static var liberado: Bool {
        guard let fim = liberadoAte else { return true }
        return fim > .now
    }

    /// nil = liberado para sempre; senão, a data em que o teste acaba (no passado = fechado).
    nonisolated static var liberadoAte: Date? {
        let u = UserDefaults.standard
        if u.bool(forKey: "premiumAtivo") || (simulacaoPermitida && u.bool(forKey: "premiumTeste")) { return nil }
        return u.object(forKey: "testeFim") as? Date ?? fimCortesia
    }
}

/// Tela "Pague uma vez, tudo é seu". Como portão (`portao: true`) não tem botão de fechar:
/// é a entrada do app até começar o teste ou comprar.
struct AssinaturaView: View {
    var portao = false
    @Environment(\.dismiss) private var fechar
    @ObservedObject private var loja = Assinatura.shared

    private var titulo: String {
        if loja.testeAcabou { return "Seus 3 dias grátis\nacabaram" }
        if portao { return "Agenda com Deus" }
        return "Pague uma vez,\ntudo é seu"
    }
    private var subtitulo: String {
        if loja.testeAcabou { return "Continue com a Palavra em cada compromisso: R$ 4,90, uma vez só, para sempre." }
        if portao { return "A Palavra de Deus antes de cada compromisso. Experimente tudo por 3 dias grátis." }
        return "Sem assinatura · Sem anúncios · Sem cadastro"
    }
    private var podeTestar: Bool { loja.testeFim == nil && !loja.comprado }
    private var preco: String { loja.produto?.displayPrice ?? "R$ 4,90" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    CruzLatina().fill(Tema.ouro).frame(width: 26, height: 40)
                        .frame(width: 76, height: 76)
                        .background(Circle().fill(Tema.ouro.opacity(0.18)))
                        .padding(.top, 30)
                    Text(titulo)
                        .font(.system(size: 30, weight: .bold, design: .serif)).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    Text(subtitulo)
                        .font(.subheadline.bold()).foregroundStyle(Tema.ouro).multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 12) {
                        item("bell.badge.fill", "Um versículo antes de cada compromisso e o “Como foi?” depois")
                        item("building.columns.fill", "Dia de culto em destaque, escalas, jejuns e datas cristãs")
                        item("book.closed.fill", "Livro das Respostas: orações, testemunhos e “Deus respondeu”")
                        item("sparkles", "6 experiências com a Bíblia: caixa de promessas, velas, pedras, quiz e mais")
                        item("sun.max.fill", "Resumo da manhã e da noite com a palavra do dia")
                        item("infinity", "Para sempre, em todos os seus aparelhos Apple")
                    }
                    .padding(18)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    if podeTestar {
                        botao("Começar 3 dias grátis", "Tudo liberado, sem cobrança", principal: true) {
                            if await loja.comecarTeste() { Metricas.usar("teste.comecar"); if !portao { fechar() } }
                        }
                        Text("Depois dos 3 dias o app fecha, e você libera tudo para sempre por \(preco), uma vez só. Nada é cobrado sozinho.")
                            .font(.footnote).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                    }
                    botao("Liberar para sempre", "\(preco) · uma vez só", principal: !podeTestar) {
                        if await loja.comprar() { Metricas.usar("compra.unica"); if !portao { fechar() } }
                    }

                    if let e = loja.erro { Text(e).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center) }

                    Button("Restaurar compras") { Task { await loja.restaurar(); if loja.ativo && !portao { fechar() } } }
                        .font(.subheadline).foregroundStyle(.white.opacity(0.85))

                    HStack(spacing: 18) {
                        NavigationLink("Termos de Uso") { TermosView() }
                        NavigationLink("Privacidade") { PrivacidadeView() }
                    }
                    .font(.footnote).foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 24)
            }
            .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
            .toolbar {
                if !portao {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { fechar() } label: {
                            Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.hierarchical).foregroundStyle(.white)
                        }
                        .accessibilityLabel("Fechar")
                    }
                }
            }
        }
        .tint(Tema.ouro)
        .disabled(loja.comprando)
        .task { Metricas.usar(portao ? "portao.abrir" : "assinatura.abrir"); await loja.carregar() }
    }

    private func botao(_ t: String, _ sub: String, principal: Bool, _ acao: @escaping () async -> Void) -> some View {
        Button { Task { await acao() } } label: {
            VStack(spacing: 2) {
                if loja.comprando { ProgressView().tint(principal ? Tema.marinho : Tema.ouro) } else {
                    Text(t).font(.headline)
                    Text(sub).font(.subheadline)
                }
            }
            .foregroundStyle(principal ? Tema.marinho : Tema.ouro)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(principal ? Tema.ouro : Tema.ouro.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.ouro.opacity(principal ? 0 : 0.7), lineWidth: 1.5))
        }
    }

    private func item(_ icone: String, _ texto: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icone).foregroundStyle(Tema.ouro).frame(width: 22)
            Text(texto).font(.subheadline).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PrivacidadeView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Política de Privacidade").font(.title2.bold())
                Text("O Agenda com Deus não coleta nenhum dado pessoal. Não há cadastro, login, servidor nem propaganda.")
                Text("Seus compromissos e tarefas são lidos direto do Calendário e dos Lembretes do iPhone, só para mostrar a agenda e agendar os avisos. Nada sai do aparelho.")
                Text("Suas anotações (orações, testemunhos, “Como foi?”) ficam guardadas só no seu iPhone.")
                Text("A compra é cobrada pela Apple. O app só recebe a confirmação de que o Premium foi comprado, sem nenhum dado de pagamento.")
                Text("Dúvidas: pela página do app na App Store.").foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle("Privacidade")
    }
}

struct TermosView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Termos de Uso").font(.title2.bold())
                Text("Você pode usar tudo por 3 dias grátis, sem cobrança. Depois, o app fecha e é liberado para sempre com uma compra única de R$ 4,90, cobrada uma só vez pela sua conta Apple. Não é assinatura e não renova.")
                Text("A compra vale para sempre e pode ser restaurada em outros aparelhos com a mesma conta Apple, pelo botão “Restaurar compras”.")
                Text("Os textos bíblicos são da Bíblia Livre, de uso livre.")
                Text("Vale também o Contrato de Licença padrão da Apple (EULA).")
                if let url = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") {
                    Link("Ler o contrato da Apple", destination: url)
                }
            }
            .padding()
        }
        .navigationTitle("Termos")
    }
}
