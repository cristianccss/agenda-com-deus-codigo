import SwiftUI
import UserNotifications

// MARK: - Métricas do app (só neste iPhone): uso, erros e categorias que o cérebro escolheu

enum Metricas {
    private static let d = UserDefaults.standard

    static func usar(_ chave: String) {
        var n = d.dictionary(forKey: "adm.usos") as? [String: Int] ?? [:]
        n[chave, default: 0] += 1
        d.set(n, forKey: "adm.usos")
    }
    static var usos: [String: Int] { d.dictionary(forKey: "adm.usos") as? [String: Int] ?? [:] }

    struct Erro: Codable, Identifiable {
        var id = UUID()
        let data: Date
        let fonte: String
        let tecnico: String
    }
    static func erro(_ fonte: String, _ e: Error) {
        var lista = erros
        lista.insert(Erro(data: .now, fonte: fonte, tecnico: e.localizedDescription), at: 0)
        if let dados = try? JSONEncoder().encode(Array(lista.prefix(80))) { d.set(dados, forKey: "adm.erros") }
    }
    static var erros: [Erro] {
        guard let dados = d.data(forKey: "adm.erros") else { return [] }
        return (try? JSONDecoder().decode([Erro].self, from: dados)) ?? []
    }
    static func limparErros() { d.removeObject(forKey: "adm.erros") }

    static var primeiraAbertura: Date {
        if let t = d.object(forKey: "adm.primeira") as? Double { return Date(timeIntervalSince1970: t) }
        d.set(Date.now.timeIntervalSince1970, forKey: "adm.primeira"); return .now
    }
}

// MARK: - Porta do ADM (PIN criado no próprio iPhone; não fica no código)

struct AdmPortaView: View {
    @Environment(\.dismiss) private var fechar
    @AppStorage("adm.pin") private var pinSalvo = ""
    @State private var pin = ""
    @State private var aberto = false
    @State private var erro = false

    var body: some View {
        NavigationStack {
            if aberto {
                AdmView().toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { fechar() } } }
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "brain.head.profile").font(.system(size: 50)).foregroundStyle(Tema.ouro)
                    Text(pinSalvo.isEmpty ? "Crie o PIN do ADM" : "PIN do ADM").font(.headline)
                    SecureField("••••••", text: $pin)
                        .keyboardType(.numberPad).multilineTextAlignment(.center)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .frame(width: 220)
                    if erro { Text("PIN errado").font(.caption).foregroundStyle(.red) }
                    Button(pinSalvo.isEmpty ? "Criar e entrar" : "Entrar") {
                        if pinSalvo.isEmpty { pinSalvo = pin; aberto = true }
                        else if pin == pinSalvo { aberto = true } else { erro = true; pin = "" }
                    }
                    .buttonStyle(.borderedProminent).tint(Tema.marinho).disabled(pin.count < 4)
                    Spacer()
                }
                .padding(24)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { fechar() } } }
            }
        }
    }
}

// MARK: - Painel ADM

struct AdmView: View {
    @EnvironmentObject var agenda: AgendaStore
    @EnvironmentObject var tarefas: TarefasStore
    @StateObject private var livro = LivroStore.shared
    @State private var erros = Metricas.erros
    @State private var pendentes: [String: Int] = [:]
    @State private var teste = ""
    @State private var perguntar: Compromisso?
    @State private var aviso: String?
    @AppStorage("premiumTeste") private var premium = false

    static let telas: [(String, String)] = [
        ("palavra.abrir", "Abrir a palavra"), ("vela.acender", "Acender vela"), ("livro.abrir", "Livro das Respostas"),
        ("criar", "Criar compromisso"), ("adiar", "Adiar"), ("apagar", "Apagar"), ("mover", "Mudar de dia"),
        ("tarefa.criar", "Criar tarefa"), ("tarefa.feita", "Concluir tarefa"), ("ajustes.abrir", "Ajustes"),
        ("widget.abrir", "Abrir pelo widget"), ("notificacao.abrir", "Abrir pela notificação"),
        ("exp.caixa", "Caixinha de promessas"), ("exp.pergunte", "Pergunte à Palavra"), ("exp.vela", "Velas de intercessão"), ("exp.pedras", "Pedras de memória"), ("exp.umAno", "Bíblia em 1 ano"), ("exp.quiz", "Quiz"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DashboardADM()
                secao("📊 Painel", aberto: true) { painel }
                secao("🧭 Onde a pessoa mais vai") { ondeVai }
                secao("🧠 Cérebro: palavra certa na hora certa") { cerebro }
                secao("🙏 Jornada da pessoa e aprendizado") { AdmJornada() }
                secao("🎮 Jornadas da Fé (liberar e testar)") { AdmJogos() }
                secao("🔔 Avisos agendados") { avisos }
                secao("📖 Banco bíblico") { banco }
                secao("💰 Monetização") { monetizacao }
                secao("✅ Conferência para a App Store") { conferencia }
                secao("🛠️ Ferramentas") { ferramentas }
                secao("🐞 Erros") { listaErros }
                Text("Os dados do ADM ficam só neste iPhone. Nada é enviado para a internet.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .navigationTitle("ADM · Agenda com Deus").navigationBarTitleDisplayMode(.inline)
        .task { await contarAvisos() }
        .sheet(item: $perguntar) { ComoFoiView(pedido: PedidoResposta(c: $0)) }
        .overlay(alignment: .bottom) {
            if let a = aviso {
                Text(a).font(.callout.bold()).foregroundStyle(.white).padding(12).background(Tema.marinho, in: Capsule()).padding()
                    .task { try? await Task.sleep(for: .seconds(2)); aviso = nil }
            }
        }
    }

    /// Cada seção é uma caixa que abre e fecha (só o painel começa aberto).
    func secao<C: View>(_ t: String, aberto: Bool = false, @ViewBuilder _ c: () -> C) -> some View {
        CaixaADM(titulo: t, aberto: aberto, conteudo: c())
    }

    func linha(_ a: String, _ b: String) -> some View {
        HStack { Text(a); Spacer(); Text(b).bold().monospacedDigit() }.font(.subheadline)
    }

    // MARK: Painel

    var painel: some View {
        let dias = max(1, Calendar.current.dateComponents([.day], from: Metricas.primeiraAbertura, to: .now).day ?? 1)
        let semana = agenda.compromissos.filter { $0.inicio > .now && $0.inicio < .now.addingTimeInterval(7 * 86_400) }
        return VStack(spacing: 6) {
            linha("Dias de uso", "\(dias)")
            linha("Compromissos lidos (45 dias)", "\(agenda.compromissos.count)")
            linha("Próximos 7 dias", "\(semana.count)")
            linha("Cultos na agenda", "\(agenda.compromissos.filter { Culto.eh($0.titulo) }.count)")
            linha("Velas acesas", "\(agenda.velasAcesas.count)")
            linha("Tarefas pendentes / feitas hoje", "\(tarefas.pendentes.count) / \(tarefas.feitasHoje.count)")
            linha("Páginas no Livro das Respostas", "\(livro.registros.count)")
            linha("Orações respondidas", "\(livro.respondidos.count)")
            linha("Promessas na carteira", "\(Guardado.lista("carteiraPromessas").count)")
            linha("Bíblia em 1 ano: dia", "\(UserDefaults.standard.integer(forKey: "umAnoDia") + 1) de 365")
            linha("Quiz: dias seguidos / acertos", "\(UserDefaults.standard.integer(forKey: "quizSeguidos")) / \(UserDefaults.standard.integer(forKey: "quizAcertos"))")
        }
    }

    var ondeVai: some View {
        let u = Metricas.usos
        let lista = Self.telas.map { ($0.1, u[$0.0] ?? 0) }.sorted { $0.1 > $1.1 }
        let maior = max(1, lista.first?.1 ?? 1)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(lista, id: \.0) { nome, n in
                HStack(spacing: 8) {
                    Text(nome).font(.caption).frame(width: 140, alignment: .leading)
                    GeometryReader { g in
                        Capsule().fill(Tema.ouro.opacity(0.85)).frame(width: max(4, g.size.width * CGFloat(n) / CGFloat(maior)))
                    }.frame(height: 10)
                    Text("\(n)").font(.caption.monospacedDigit()).frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    // MARK: Cérebro

    var cerebro: some View {
        let porCategoria = Dictionary(grouping: agenda.compromissos, by: \.palavra.categoriaNome).mapValues(\.count)
            .sorted { $0.value > $1.value }
        let semAcerto = agenda.compromissos.filter { $0.palavra.categoriaID == "geral" }.map(\.titulo)
        let previa = teste.isEmpty ? nil : Cerebro.compartilhado.escolher(titulo: teste, semente: "adm")
        return VStack(alignment: .leading, spacing: 10) {
            Text("Teste: escreva um compromisso").font(.caption).foregroundStyle(.secondary)
            TextField("ex.: entrevista de emprego", text: $teste).textFieldStyle(.roundedBorder)
            if let p = previa {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(p.categoriaNome) · tom \(p.tom)").font(.caption.bold()).foregroundStyle(Tema.ouro)
                    Text(p.frase).font(.subheadline.weight(.semibold))
                    Text("“\(p.texto)” — \(p.rotulo)").font(.caption).italic()
                }
            }
            Divider()
            Text("Categorias escolhidas na sua agenda").font(.caption.bold())
            ForEach(porCategoria, id: \.key) { linha($0.key, "\($0.value)") }
            if !semAcerto.isEmpty {
                Divider()
                Text("Caíram na categoria geral (melhorar palavras-chave):").font(.caption.bold()).foregroundStyle(.orange)
                Text(Array(Set(semAcerto)).prefix(15).joined(separator: " · ")).font(.caption)
            }
            Divider()
            Text("Categorias do banco").font(.caption.bold())
            ForEach(Cerebro.compartilhado.categoriasResumo, id: \.id) { c in
                linha(c.nome, "\(c.palavras) pal · \(c.ancoras) vers · \(c.frases) fr")
            }
        }
    }

    // MARK: Avisos

    var avisos: some View {
        VStack(spacing: 6) {
            linha("Palavra antes do compromisso", "\(pendentes["p", default: 0])")
            linha("“Como foi?” depois", "\(pendentes["c", default: 0])")
            linha("Resumo da manhã", "\(pendentes["r", default: 0])")
            linha("Momento de oração", "\(pendentes["o", default: 0])")
            linha("Total (limite do iOS: 64)", "\(pendentes.values.reduce(0, +))")
        }
    }

    func contarAvisos() async {
        let ids = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        var c: [String: Int] = [:]
        for id in ids where id.hasPrefix("bna.") { c[String(id.dropFirst(4).prefix(1)), default: 0] += 1 }
        pendentes = c
    }

    // MARK: Banco

    var banco: some View {
        VStack(spacing: 6) {
            linha("Temas (Lírio Católico + My Bíblia)", "\(Cerebro.compartilhado.totalTemas)")
            linha("Versículos curtos no cérebro", "\(Cerebro.compartilhado.totalVersiculos)")
            linha("Categorias de compromisso", "\(Cerebro.compartilhado.categoriasResumo.count)")
            linha("Frases fortes do dia", "\(FraseDoDia.frases.count)")
            linha("Promessas da caixinha", "\(CaixaPromessasView.promessas.count)")
            linha("Perguntas do quiz", "\(QuizView.banco.count)")
            linha("Capítulos da Bíblia (1 ano)", "\(UmAnoView.capitulos.count)")
            Text(Cerebro.compartilhado.credito).font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: Monetização

    var monetizacao: some View {
        VStack(alignment: .leading, spacing: 8) {
            if Assinatura.simulacaoPermitida { Toggle("Simular Premium (só neste build de teste)", isOn: $premium) }
            linha("Compra única (para sempre)", "R$ 4,90")
            linha("Assinatura", "Não tem")
            linha("Nome na loja", "Agenda com Deus")
            linha("Subtítulo", "Versículo antes do compromisso")
            Text("Grátis: agenda, palavra do dia e widgets. Premium: Livro das Respostas, 6 experiências, oração da vela, resumo da manhã.")
                .font(.caption).foregroundStyle(.secondary)
            linha("Produto na loja", Assinatura.produtoID)
        }
    }

    // MARK: Conferência

    static let itens: [(String, Bool, String)] = [
        ("Ícone 1024 sem transparência", true, "F2 em AppIcon"),
        ("Textos de permissão (Calendário, Lembretes)", true, "Explicam o motivo em português"),
        ("Manifesto de privacidade (PrivacyInfo)", true, "App e widget declaram UserDefaults; sem rastreio"),
        ("Declaração de criptografia", true, "ITSAppUsesNonExemptEncryption = NO"),
        ("Crédito da Bíblia Livre (CC BY 3.0 BR)", true, "Rodapé da agenda"),
        ("Sem textos de teste na tela", true, "Aviso de versão de teste removido"),
        ("Compra única com StoreKit + Restaurar compras", true, "Diretriz 3.1.1"),
        ("Links de Termos de Uso e Privacidade no app e na loja", true, "Na tela de compra e nos Ajustes"),
        ("Política de privacidade publicada (URL)", false, "Diretriz 5.1.1"),
        ("Etiqueta de privacidade no App Store Connect", false, "Marcar “Dados não coletados”"),
        ("Capturas de tela 6,9\" tiradas no iPhone", false, "O dono tira no aparelho"),
        ("Classificação etária e categoria (Estilo de vida)", false, "Preencher no App Store Connect"),
        ("Auditoria final iOS (segurança, desempenho)", false, "Regra do dono antes de entregar"),
        ("Formulário fiscal (CPF/CNPJ) na Apple", false, "Pendência da conta"),
        ("Link real no convite de compartilhar", false, "Trocar após aprovar na loja"),
    ]

    var conferencia: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Self.itens, id: \.0) { t, ok, nota in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: ok ? "checkmark.circle.fill" : "circle").foregroundStyle(ok ? .green : .orange)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t).font(.subheadline)
                        Text(nota).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            let feitos = Self.itens.filter(\.1).count
            Text("\(feitos) de \(Self.itens.count) prontos").font(.caption.bold()).foregroundStyle(Tema.ouro)
        }
    }

    // MARK: Ferramentas

    var ferramentas: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Ler a agenda e refazer os avisos") { Task { await agenda.atualizar(); await contarAvisos(); aviso = "Agenda lida e avisos refeitos" } }
            Button("Perguntar “Como foi?” do próximo compromisso") { perguntar = agenda.proximo }.disabled(agenda.proximo == nil)
            Button("Mandar uma palavra de teste agora (5 s)") { testeNotificacao() }
            Button("Trocar as palavras (esquecer memória)") {
                UserDefaults.standard.removeObject(forKey: "memoriaPalavras.v1")
                Task { await agenda.atualizar(); aviso = "Palavras sorteadas de novo" }
            }
            Button("Reiniciar o quiz") {
                ["quizUltimo", "quizSeguidos", "quizAcertos"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
                aviso = "Quiz zerado"
            }
            Button("Ver a abertura do app") { UserDefaults.standard.set(false, forKey: "abertura.v2.vista") }
            Button("Zerar contadores de uso") { UserDefaults.standard.removeObject(forKey: "adm.usos"); aviso = "Contadores zerados" }
            Button("Trocar o PIN do ADM", role: .destructive) { UserDefaults.standard.removeObject(forKey: "adm.pin"); aviso = "Na próxima entrada crie outro PIN" }
        }
        .font(.subheadline.weight(.semibold))
    }

    func testeNotificacao() {
        guard let c = agenda.proximo ?? agenda.compromissos.first else { aviso = "Sem compromisso para testar"; return }
        let a = UNMutableNotificationContent()
        a.title = "\(c.titulo) às \(c.horaTexto)"
        a.body = "\(c.palavra.frase)\nToque para ver a palavra que Deus separou para este momento."
        a.sound = .default
        a.categoryIdentifier = "PALAVRA"
        a.userInfo = ["id": c.id, "tipo": "palavra", "titulo": c.titulo, "rotulo": c.palavra.rotulo, "texto": c.palavra.texto,
                      "frase": c.palavra.frase, "inicio": c.inicio.timeIntervalSince1970]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "bna.teste", content: a,
                                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
        aviso = "Bloqueie a tela: chega em 5 segundos"
    }

    // MARK: Erros

    var listaErros: some View {
        VStack(alignment: .leading, spacing: 6) {
            if erros.isEmpty { Text("Nenhum erro registrado.").font(.caption).foregroundStyle(.secondary) }
            ForEach(erros.prefix(20)) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(e.fonte) · \(e.data.formatted(date: .abbreviated, time: .shortened))").font(.caption.bold())
                    Text(e.tecnico).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if !erros.isEmpty { Button("Limpar erros", role: .destructive) { Metricas.limparErros(); erros = [] }.font(.caption) }
        }
    }
}


/// Caixa do ADM que abre e oculta o conteúdo.
struct CaixaADM<C: View>: View {
    let titulo: String
    @State var aberto: Bool
    let conteudo: C
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { aberto.toggle() } } label: {
                HStack {
                    Text(titulo).font(.headline).foregroundStyle(Tema.ouro)
                    Spacer()
                    Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(aberto ? 0 : -90))
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            if aberto { conteudo.transition(.opacity) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Dashboard do ADM: os números que importam, sempre à vista.
struct DashboardADM: View {
    @ObservedObject private var loja = Assinatura.shared
    @EnvironmentObject var agenda: AgendaStore
    var body: some View {
        let dias = max(1, Calendar.current.dateComponents([.day], from: Metricas.primeiraAbertura, to: .now).day ?? 1)
        let semana = agenda.compromissos.filter { $0.inicio > .now && $0.inicio < .now.addingTimeInterval(7 * 86_400) }.count
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            bloco("\(dias)", "dias de uso", "calendar")
            bloco("\(semana)", "compromissos 7 dias", "list.bullet")
            bloco("\(Gosto.ler().sinais)", "sinais aprendidos", "brain.head.profile")
            bloco("\(Cerebro.compartilhado.totalVersiculos)", "versículos", "book.fill")
            bloco(loja.comprado ? "Pago" : loja.emTeste ? "\(loja.diasRestantes)d" : "—", loja.comprado ? "para sempre" : loja.emTeste ? "de teste" : "sem teste", "creditcard.fill")
            bloco(IAPalavra.disponivel ? "IA" : "ML", IAPalavra.disponivel ? "Apple Intelligence" : "aprendizado local", "sparkles")
        }
    }
    private func bloco(_ v: String, _ t: String, _ i: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: i).font(.caption).foregroundStyle(Tema.ouro)
            Text(v).font(.title2.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(t).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 86)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
