import SwiftUI
import SwiftData

// MARK: - Livro das Respostas: estante de cadernos com capas no tom do app.

/// Um registro de qualquer caderno (pedido, palavra, gratidão…). Fica só no aparelho.
struct Registro: Codable, Identifiable, Hashable {
    var id = UUID()
    var caderno: String
    var texto: String
    var pessoa: String = ""
    var data = Date.now
    var respondidoEm: Date?
}

/// Os cadernos do livro. `pedido` = tem botão "Deus respondeu".
struct Caderno: Identifiable, Hashable {
    let id: String
    let nome: String
    let simbolo: String
    let frase: String          // aparece na capa
    let dica: String           // texto clarinho do campo
    var pedido = false
    var comPessoa = false
    var abertura = ""          // palavra que abre o caderno
    var referencia = ""
    var sugestoes: [String] = []

    /// Cadernos que aparecem (os outros viraram experiências: velas, pedras, caixinha, céu de testemunhos).
    static let naLista = ["gratidao"]   // "Orações respondidas" saiu da tela (os textos seguem guardados)

    static let todos: [Caderno] = [
        Caderno(id: "oracoes", nome: "Orações respondidas", simbolo: "hands.and.sparkles.fill",
                frase: "Pedi, e Ele respondeu", dica: "Meu pedido a Deus…", pedido: true, comPessoa: true,
                abertura: "Clama a mim, e responder-te-ei, e anunciar-te-ei coisas grandes e firmes que não sabes.",
                referencia: "Jeremias 33:3",
                sugestoes: ["Saúde para minha família", "Um emprego", "Paz na minha casa", "Sabedoria numa decisão", "Libertação de um vício", "Provisão para as contas"]),
        Caderno(id: "falou", nome: "O que Deus falou comigo", simbolo: "ear.fill",
                frase: "Quem tem ouvidos, ouça", dica: "A palavra que me tocou…",
                abertura: "Lâmpada para os meus pés é a tua palavra, e luz para o meu caminho.", referencia: "Salmos 119:105",
                sugestoes: ["No culto de domingo, Deus falou sobre…", "Na leitura de hoje entendi que…", "Na oração senti que…", "O pastor pregou sobre…"]),
        Caderno(id: "linha", nome: "Como foi?", simbolo: "text.bubble.fill",
                frase: "Suas respostas depois de cada compromisso", dica: ""),
        Caderno(id: "testemunhos", nome: "Testemunhos", simbolo: "megaphone.fill",
                frase: "Contai as Suas maravilhas", dica: ""),
        Caderno(id: "familia", nome: "Pedidos da família", simbolo: "figure.2.and.child.holdinghands",
                frase: "Eu e a minha casa serviremos ao Senhor", dica: "Pedido…", pedido: true, comPessoa: true,
                abertura: "Crê no Senhor Jesus, e serás salvo, tu e a tua casa.", referencia: "Atos 16:31",
                sugestoes: ["Salvação", "Saúde", "Proteção na estrada", "Estudos e provas", "Casamento abençoado", "Trabalho"]),
        Caderno(id: "gratidao", nome: "Gratidão do dia", simbolo: "heart.fill",
                frase: "Em tudo dai graças", dica: "Hoje sou grato por…",
                abertura: "Em tudo dai graças, porque esta é a vontade de Deus em Cristo Jesus para convosco.", referencia: "1 Tessalonicenses 5:18",
                sugestoes: ["A vida", "Minha família", "O pão de cada dia", "Um livramento", "Minha igreja", "Um amigo fiel", "Saúde"]),
        Caderno(id: "promessas", nome: "Promessas que Deus me deu", simbolo: "seal.fill",
                frase: "Fiel é o que prometeu", dica: "A promessa que recebi…",
                abertura: "Porque todas quantas promessas há de Deus, são nele sim; e por ele o Amém.", referencia: "2 Coríntios 1:20",
                sugestoes: ["Eu sei os planos que tenho para você (Jeremias 29:11)", "Não temas, eu estou contigo (Isaías 41:10)",
                            "Tudo coopera para o bem (Romanos 8:28)", "O Senhor é o meu pastor, nada me faltará (Salmos 23:1)",
                            "Minha graça te basta (2 Coríntios 12:9)"]),
        Caderno(id: "vitorias", nome: "Vitórias", simbolo: "crown.fill",
                frase: "Mais que vencedores", dica: "A vitória que Deus me deu…",
                abertura: "Até aqui nos ajudou o Senhor. Cada vitória é uma pedra de memória, como Ebenézer.", referencia: "1 Samuel 7:12",
                sugestoes: ["Passei na prova", "Consegui o emprego", "Saí das dívidas", "Fui curado", "Venci um medo", "Minha família voltou à igreja"]),
        Caderno(id: "intercessao", nome: "Estou orando por", simbolo: "flame.fill",
                frase: "Orai uns pelos outros", dica: "Motivo…", pedido: true, comPessoa: true,
                abertura: "Orai uns pelos outros. A oração feita por um justo pode muito em seus efeitos.", referencia: "Tiago 5:16",
                sugestoes: ["Cura", "Emprego", "Conversão", "Consolo no luto", "Restauração do casamento", "Viagem segura"]),
    ]
}

@MainActor
final class LivroStore: ObservableObject {
    static let shared = LivroStore()
    @Published private(set) var registros: [Registro] = []
    private let arquivo = URL.documentsDirectory.appending(path: "livro.json")

    init() {
        if let d = try? Data(contentsOf: arquivo), let r = try? JSONDecoder().decode([Registro].self, from: d) { registros = r }
    }

    func de(_ c: String) -> [Registro] { registros.filter { $0.caderno == c }.sorted { $0.data > $1.data } }
    var respondidos: [Registro] { registros.filter { $0.respondidoEm != nil }.sorted { $0.respondidoEm! > $1.respondidoEm! } }

    func adicionar(_ texto: String, caderno: String, pessoa: String = "") {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        registros.append(Registro(caderno: caderno, texto: t, pessoa: pessoa))
        if ["oracoes", "intercessao", "familia"].contains(caderno) { Gestos.somar(.oracao) }
        salvar()
    }
    func responder(_ r: Registro) {
        guard let i = registros.firstIndex(where: { $0.id == r.id }) else { return }
        registros[i].respondidoEm = registros[i].respondidoEm == nil ? .now : nil
        salvar()
    }
    func apagar(_ r: Registro) { registros.removeAll { $0.id == r.id }; salvar() }

    /// Para o iCloud (Ajustes › iCloud).
    func dados() -> Data? { try? JSONEncoder().encode(registros) }
    func substituir(_ d: Data) {
        guard let r = try? JSONDecoder().decode([Registro].self, from: d), r != registros else { return }
        registros = r
        try? d.write(to: arquivo, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func salvar() {
        defer { Nuvem.agendarEnvio() }
        do {
            try JSONEncoder().encode(registros).write(to: arquivo, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])   // a oração diária lê com o iPhone bloqueado
        } catch {
            Metricas.erro("Gravar Livro das Respostas", error)
            AgendaStore.shared.aviso = "Não deu para guardar no Livro. Tente de novo."
        }
    }
}

// MARK: - Estante

struct LivroRespostasView: View {
    @StateObject private var livro = LivroStore.shared
    @Query private var respostas: [Resposta]
    @Environment(\.dismiss) private var fechar
    @Environment(\.colorScheme) private var esquema
    @State private var aberto: Caderno?
    @State private var experiencia: Experiencia?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SecaoMinhaJornadaLivro()
                Text("Viver a Palavra")
                    .font(.system(size: 22, weight: .bold, design: .serif))
                    .foregroundStyle(esquema == .dark ? Tema.ouro : Tema.marinho)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    // o Quiz fica dentro de "A boa obra em mim"; a Gratidão do dia entra aqui na grade
                    ForEach(Experiencia.allCases.filter { $0 != .quiz }) { e in
                        Button { experiencia = e; Metricas.usar("exp.\(e.rawValue)") } label: { CapaExperiencia(e: e) }.buttonStyle(.plain)
                    }
                    ForEach(Caderno.todos.filter { Caderno.naLista.contains($0.id) }) { c in
                        Button { aberto = c } label: { CapaCadernoGrade(c: c, quantos: quantos(c)) }.buttonStyle(.plain)
                    }
                }
                SecaoJornadasLivro()
            }
            .padding(.horizontal).padding(.bottom).padding(.top, -14)
        }
        .background(Tema.fundo(esquema).ignoresSafeArea())
        .navigationTitle("Livro das Respostas")   // só para o botão de voltar
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) } }
        .navigationDestination(item: $aberto) { c in
            Group {
                switch c.id {
                case "linha": LinhaDoTempoView()
                case "testemunhos": TestemunhosView()
                default: CadernoView(caderno: c)
                }
            }
            .environmentObject(livro)
        }
        .navigationDestination(item: $experiencia) { e in telaDa(e).environmentObject(livro) }
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fechar") { fechar() } } }
        .environmentObject(livro)
    }

    private func quantos(_ c: Caderno) -> Int {
        switch c.id {
        case "linha": respostas.count
        case "testemunhos": livro.respondidos.count
        default: livro.de(c.id).count
        }
    }
}

/// Capa de livro: azul-marinho, lombada, filete dourado, símbolo e título em ouro.
struct CapaCaderno: View {
    let caderno: Caderno
    let quantos: Int
    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .topLeading, endPoint: .bottomTrailing))
            // lombada
            Rectangle().fill(Color.black.opacity(0.28)).frame(width: 12)
                .overlay(alignment: .trailing) { Rectangle().fill(Tema.ouro.opacity(0.5)).frame(width: 1) }
            // filete dourado
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Tema.ouro.opacity(0.7), lineWidth: 1)
                .padding(.leading, 20).padding([.top, .bottom, .trailing], 8)
            VStack(spacing: 10) {
                Spacer(minLength: 0)
                ZStack {
                    Circle().fill(Tema.ouro.opacity(0.14)).frame(width: 58, height: 58)
                    Image(systemName: caderno.simbolo).font(.system(size: 24, weight: .semibold)).foregroundStyle(Tema.ouro)
                }
                Text(caderno.nome)
                    .font(.system(size: 15, weight: .bold, design: .serif)).foregroundStyle(Tema.ouro)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                Text(caderno.frase)
                    .font(.system(size: 11, design: .serif)).italic().foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center).lineLimit(2)
                Spacer(minLength: 0)
                Text(quantos == 0 ? "em branco" : "\(quantos) \(quantos == 1 ? "página" : "páginas")")
                    .font(.caption2.weight(.semibold)).foregroundStyle(Tema.ouro.opacity(0.8))
            }
            .padding(.leading, 24).padding(.trailing, 12).padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(0.72, contentMode: .fit)
        .shadow(color: .black.opacity(0.25), radius: 8, x: 2, y: 5)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Dentro de um caderno

struct CadernoView: View {
    let caderno: Caderno
    @EnvironmentObject var livro: LivroStore
    @Environment(\.colorScheme) private var esquema
    @State private var texto = ""
    @State private var pessoa = ""
    @State private var gloria: String?
    @FocusState private var foco: Bool

    private var itens: [Registro] { livro.de(caderno.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                abertura
                if let resumo { resumoView(resumo) }
                escrever
                if itens.isEmpty {
                    Text("Primeira página em branco. Escreva o que Deus está fazendo; um dia você vai ler e se lembrar de que Ele foi fiel.")
                        .font(.callout).fontDesign(.serif).italic().foregroundStyle(.secondary)
                }
                ForEach(itens) { r in pagina(r) }
            }
            .padding()
        }
        .background(Tema.fundo(esquema).ignoresSafeArea())
        .navigationTitle(caderno.nome).navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .top) {
            if let g = gloria {
                Text(g).font(.callout.bold()).foregroundStyle(Tema.marinho)
                    .padding(.horizontal, 16).padding(.vertical, 10).background(Tema.ouro, in: Capsule())
                    .padding(.top, 8).transition(.scale.combined(with: .opacity))
                    .task { try? await Task.sleep(for: .seconds(2.2)); withAnimation { gloria = nil } }
            }
        }
        .sensoryFeedback(.success, trigger: gloria)
    }

    // Versículo que abre o caderno, como a primeira página de uma Bíblia.
    private var abertura: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: caderno.simbolo).font(.title2).foregroundStyle(Tema.ouro)
            Text("“\(caderno.abertura)”").font(.system(size: 19, weight: .semibold, design: .serif)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text(caderno.referencia).font(.caption.weight(.bold)).foregroundStyle(Tema.ouro)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tema.ouro.opacity(0.5), lineWidth: 1))
    }

    // Um número que mexe com o coração, diferente para cada caderno.
    private var resumo: (String, String)? {
        guard !itens.isEmpty else { return nil }
        let cal = Calendar.current
        switch caderno.id {
        case "oracoes", "familia", "intercessao":
            let resp = itens.filter { $0.respondidoEm != nil }.count
            let esperando = itens.filter { $0.respondidoEm == nil }
            let maisAntigo = esperando.map(\.data).min().map { cal.dateComponents([.day], from: $0, to: .now).day ?? 0 } ?? 0
            return ("\(resp) de \(itens.count)", resp == 0
                    ? "Deus está trabalhando. Você ora por \(esperando.count) \(esperando.count == 1 ? "motivo" : "motivos")" + (maisAntigo > 0 ? " há \(maisAntigo) dias." : ".")
                    : "pedidos já respondidos. Glória a Deus! " + (esperando.isEmpty ? "" : "\(esperando.count) ainda em oração."))
        case "falou":
            let mes = itens.filter { cal.isDate($0.data, equalTo: .now, toGranularity: .month) }
            let tema = Self.temaMaisFalado(mes.map(\.texto))
            return ("\(mes.count)", "\(mes.count == 1 ? "vez" : "vezes") Deus falou com você este mês" + (tema.map { ". O assunto que mais apareceu: \($0)." } ?? "."))
        case "gratidao":
            let seguidos = Self.diasSeguidos(itens.map(\.data))
            let hoje = itens.filter { cal.isDateInToday($0.data) }.count
            return ("\(seguidos)", "\(seguidos == 1 ? "dia" : "dias seguidos") agradecendo. Hoje: \(hoje) de 3 motivos" + (hoje >= 3 ? ". Coração grato!" : "."))
        case "promessas":
            return ("\(itens.count)", "\(itens.count == 1 ? "promessa guardada" : "promessas guardadas"). Deus não esquece nenhuma.")
        case "vitorias":
            return ("\(itens.count)", "\(itens.count == 1 ? "pedra de memória" : "pedras de memória"). Até aqui nos ajudou o Senhor.")
        default: return nil
        }
    }

    private func resumoView(_ r: (String, String)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(r.0).font(.system(size: 34, weight: .bold, design: .serif)).foregroundStyle(Tema.ouro)
            Text(r.1).font(.callout).foregroundStyle(.secondary)
        }
    }

    private var escrever: some View {
        VStack(alignment: .leading, spacing: 10) {
            if caderno.comPessoa {
                TextField("Por quem? (opcional: mãe, Pedro)", text: $pessoa).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).frame(height: 40)
                    .background(Color.primary.opacity(0.05), in: Capsule())
            }
            HStack(spacing: 10) {
                TextField(caderno.dica, text: $texto, axis: .vertical).focused($foco).lineLimit(1...4)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Button(action: guardar) {
                    Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Tema.marinho)
                        .frame(width: 44, height: 44).background(Circle().fill(Tema.ouro))
                }
                .buttonStyle(.plain).disabled(texto.isEmpty).opacity(texto.isEmpty ? 0.5 : 1)
                .accessibilityLabel("Guardar")
            }
            // Ideias prontas: toque para escrever.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(caderno.sugestoes, id: \.self) { sug in
                        Button { texto = sug; foco = true } label: {
                            Text(sug).font(.caption.weight(.medium)).padding(.horizontal, 10).frame(height: 28)
                                .foregroundStyle(Tema.marinho).background(Tema.ouro.opacity(0.16), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func pagina(_ r: Registro) -> some View {
        let cal = Calendar.current
        return VStack(alignment: .leading, spacing: 6) {
            if !r.pessoa.isEmpty { Text(r.pessoa).font(.caption.bold()).foregroundStyle(Tema.ouro) }
            Text(r.texto).font(.system(size: 17, design: .serif))
            HStack {
                Text(r.data.formatted(.dateTime.day().month(.wide))).font(.caption).foregroundStyle(.secondary)
                if caderno.pedido, r.respondidoEm == nil {
                    let dias = cal.dateComponents([.day], from: r.data, to: .now).day ?? 0
                    if dias > 0 { Text("· em oração há \(dias) \(dias == 1 ? "dia" : "dias")").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if caderno.pedido {
                    Button {
                        withAnimation {
                            if r.respondidoEm == nil { gloria = ["Glória a Deus! Mais um testemunho.", "Deus é fiel!", "Aleluia! Ele respondeu."].randomElement() }
                            livro.responder(r)
                        }
                    } label: {
                        Label(r.respondidoEm == nil ? "Deus respondeu" : "Respondida \(r.respondidoEm!.formatted(.dateTime.day().month(.abbreviated)))",
                              systemImage: r.respondidoEm == nil ? "seal" : "checkmark.seal.fill")
                            .font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(height: 28)
                            .foregroundStyle(r.respondidoEm == nil ? Tema.marinho : .white)
                            .background(r.respondidoEm == nil ? Tema.ouro.opacity(0.18) : Tema.ouro, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu { Button("Apagar", systemImage: "trash", role: .destructive) { livro.apagar(r) } }
    }

    private func guardar() {
        livro.adicionar(texto, caderno: caderno.id, pessoa: pessoa)
        texto = ""
        if caderno.id == "gratidao" { gloria = "Obrigado, Senhor!" }
        else if caderno.id == "vitorias" { gloria = "Até aqui nos ajudou o Senhor!" }
        else if caderno.id == "promessas" { gloria = "Amém! Promessa guardada." }
        else if caderno.pedido { gloria = "Pedido entregue nas mãos de Deus." }
        else { gloria = "Guardado no seu livro." }
    }

    /// Assunto que mais aparece no que Deus falou (palavras-chave cristãs).
    static func temaMaisFalado(_ textos: [String]) -> String? {
        let temas = ["confiança": ["confia", "confiar", "confianca"], "fé": ["fe ", "fé", "crer", "creia"], "paz": ["paz", "descanso"],
                     "amor": ["amor", "amar", "perdo"], "propósito": ["proposito", "chamado", "missao"], "família": ["familia", "casa", "filho"],
                     "provisão": ["provis", "sustento", "dinheiro", "trabalho"], "cura": ["cura", "saude"], "espera": ["esperar", "espera", "tempo de deus"]]
        let junto = textos.joined(separator: " ").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        let contagem = temas.mapValues { ps in ps.reduce(0) { $0 + junto.components(separatedBy: $1.folding(options: .diacriticInsensitive, locale: nil)).count - 1 } }
        guard let m = contagem.max(by: { $0.value < $1.value }), m.value > 0 else { return nil }
        return m.key
    }

    static func diasSeguidos(_ datas: [Date]) -> Int {
        let cal = Calendar.current
        let dias = Set(datas.map { cal.startOfDay(for: $0) })
        var d = cal.startOfDay(for: .now)
        if !dias.contains(d) { d = cal.date(byAdding: .day, value: -1, to: d) ?? d.addingTimeInterval(-86400) }
        var n = 0
        while dias.contains(d) { n += 1; d = cal.date(byAdding: .day, value: -1, to: d) ?? d.addingTimeInterval(-86400) }
        return n
    }
}

/// Orações respondidas viram cartões para compartilhar.
struct TestemunhosView: View {
    @EnvironmentObject var livro: LivroStore
    var body: some View {
        List {
            if livro.respondidos.isEmpty {
                ContentUnavailableView("Nenhum testemunho ainda", systemImage: "megaphone",
                                       description: Text("Quando marcar “Deus respondeu” em um pedido, ele vira testemunho aqui."))
            }
            ForEach(livro.respondidos) { r in
                VStack(alignment: .leading, spacing: 8) {
                    Text(r.texto).font(.headline).fontDesign(.serif)
                    Text("Pedi em \(r.data.formatted(.dateTime.day().month(.abbreviated))) · Deus respondeu em \(r.respondidoEm!.formatted(.dateTime.day().month(.abbreviated)))")
                        .font(.caption.weight(.semibold)).foregroundStyle(Tema.ouro)
                    ShareLink(item: "🙏 Testemunho: \(r.texto)\nPedi em \(r.data.formatted(date: .abbreviated, time: .omitted)) e Deus respondeu em \(r.respondidoEm!.formatted(date: .abbreviated, time: .omitted)). Glória a Deus!\n\n\(Convite.texto)") {
                        Label("Compartilhar testemunho", systemImage: "paperplane.fill").font(.callout.weight(.semibold))
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .navigationTitle("Testemunhos").navigationBarTitleDisplayMode(.inline)
    }
}

/// Capa bonita de caderno (2 por linha): fundo azul-marinho, símbolo dourado, contador.
struct CapaCadernoGrade: View {
    let c: Caderno
    let quantos: Int
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: c.simbolo).font(.system(size: 70)).foregroundStyle(Tema.ouro.opacity(0.16))
                .rotationEffect(.degrees(-12)).offset(x: 84, y: -50)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: c.simbolo).font(.title3.weight(.semibold)).foregroundStyle(Tema.ouro)
                    Spacer()
                    if quantos > 0 {
                        Text("\(quantos)").font(.caption.bold()).foregroundStyle(Tema.marinho)
                            .padding(.horizontal, 8).padding(.vertical, 3).background(Tema.ouro, in: Capsule())
                    }
                }
                Spacer(minLength: 0)
                Text(c.nome).font(.system(size: 16, weight: .bold, design: .serif)).foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.85)
                Text(c.frase).font(.caption).fontDesign(.serif).italic().foregroundStyle(.white.opacity(0.75)).lineLimit(2)
            }
            .padding(14)
        }
        .frame(height: 170)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
        .accessibilityElement(children: .combine)
    }
}
