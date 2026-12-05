import SwiftUI

// MARK: - Jornadas da Fé
// Cada jornada avança com um gesto diferente, conta uma história da Bíblia e comemora cada etapa:
//   Caminho de Emaús   ← presença no culto ("Eu fui" no compromisso do culto)
//   Armadura de Deus   ← abrir e ler os versículos
//   Sementes do Semeador ← versículos enviados a alguém
//   Muralhas de Jericó ← orações (vela acesa, pedido no Livro)
//   Quiz da Bíblia     ← respostas certas (500 perguntas)
// Ficam no Livro das Respostas e só aparecem quando o ADM libera cada uma.

enum Gesto: String, Codable { case presenca, leitura, envio, oracao, caridade }

@MainActor
enum Gestos {
    struct Dados: Codable { var n: [String: Int] = [:]; var unicos: [String] = [] }
    static let chave = "gestos.v1"

    static func ler() -> Dados {
        guard let d = UserDefaults.standard.data(forKey: chave), let x = try? JSONDecoder().decode(Dados.self, from: d) else { return Dados() }
        return x
    }
    static func total(_ g: Gesto) -> Int { ler().n[g.rawValue] ?? 0 }

    /// Soma um gesto. `unico` evita contar duas vezes a mesma coisa (o mesmo culto, a mesma palavra aberta).
    static func somar(_ g: Gesto, unico: String? = nil, quantos: Int = 1) {
        var d = ler()
        if let u = unico {
            if d.unicos.contains(u) { return }
            d.unicos.append(u)
            if d.unicos.count > 1_500 { d.unicos.removeFirst(d.unicos.count - 1_500) }
        }
        let antes = d.n[g.rawValue] ?? 0
        d.n[g.rawValue] = antes + quantos
        if let x = try? JSONEncoder().encode(d) { UserDefaults.standard.set(x, forKey: chave) }
        avisarConquista(g, antes: antes, depois: antes + quantos)
        Altar.acender()
        // os dados da jornada forjam o conteúdo: cada gesto ensina o cérebro
        Gosto.reforcar(livros: PersonaCrista.livros(g).mapValues { $0 * Double(min(quantos, 5)) })
    }

    static func zerar() {
        UserDefaults.standard.removeObject(forKey: chave)
        for j in Jornada.allCases { UserDefaults.standard.removeObject(forKey: j.chaveVista) }
        UserDefaults.standard.removeObject(forKey: "jogo.quiz.pontos")
        UserDefaults.standard.removeObject(forKey: "jogo.quiz.vistas")
    }

    /// Avisinho discreto na agenda quando abre uma etapa nova (só nas jornadas liberadas).
    static func avisarConquista(_ g: Gesto, antes: Int, depois: Int) {
        guard let j = Jornada.allCases.first(where: { $0.gesto == g }), j.liberado else { return }
        let a = j.etapa(antes), b = j.etapa(depois)
        guard b > a else { return }
        AgendaStore.shared.aviso = "✨ \(j.titulo): \(j.etapas[b - 1].nome)! Veja no Livro."
    }
}

struct Etapa {
    let nome: String
    let meta: Int
    let ref: String
    let texto: String
}

enum Jornada: String, CaseIterable, Identifiable {
    case emaus, armadura, sementes, jerico, quiz
    var id: String { rawValue }
    var chave: String { "jogo.liberado." + rawValue }
    var chaveVista: String { "jornada.vista." + rawValue }
    /// Na loja (Release) fica escondida até o ADM liberar. No iPhone do dono (build de teste, Debug)
    /// as 5 aparecem no Livro sozinhas, a não ser que o ADM desligue.
    var liberado: Bool {
        #if DEBUG
        if UserDefaults.standard.object(forKey: chave) == nil { return true }
        #endif
        return UserDefaults.standard.bool(forKey: chave)
    }

    var gesto: Gesto? {
        switch self {
        case .emaus: .presenca
        case .armadura: .leitura
        case .sementes: .envio
        case .jerico: .oracao
        case .quiz: nil
        }
    }

    @MainActor var total: Int {
        if let g = gesto { return Gestos.total(g) }
        return UserDefaults.standard.integer(forKey: "jogo.quiz.pontos")
    }

    func etapa(_ total: Int) -> Int { etapas.filter { $0.meta <= total }.count }

    var titulo: String {
        switch self {
        case .emaus: "Caminho de Emaús"
        case .armadura: "Armadura de Deus"
        case .sementes: "Sementes do Semeador"
        case .jerico: "Muralhas de Jericó"
        case .quiz: "Quiz da Bíblia"
        }
    }
    var icone: String {
        switch self {
        case .emaus: "figure.walk"
        case .armadura: "shield.lefthalf.filled"
        case .sementes: "leaf.fill"
        case .jerico: "building.columns.fill"
        case .quiz: "rosette"
        }
    }
    /// Que gesto faz andar, em palavras simples.
    var comoAvanca: String {
        switch self {
        case .emaus: "Cada culto que você vai é um passo com Jesus. No compromisso do culto, toque em “Eu fui”."
        case .armadura: "Cada versículo que você abre e lê na agenda veste você com uma peça da armadura."
        case .sementes: "Cada versículo que você manda para alguém é uma semente lançada."
        case .jerico: "Cada oração (vela acesa num compromisso ou pedido no Livro) é um passo ao redor da muralha."
        case .quiz: "Cada resposta certa vale 1 ponto. As medalhas vão abrindo com os pontos."
        }
    }
    var unidade: (String, String) {
        switch self {
        case .emaus: ("presença", "presenças")
        case .armadura: ("leitura", "leituras")
        case .sementes: ("envio", "envios")
        case .jerico: ("oração", "orações")
        case .quiz: ("acerto", "acertos")
        }
    }
    /// A história, para quem não conhece.
    var historia: (titulo: String, ref: String, texto: String) {
        switch self {
        case .emaus:
            ("A história", "Lucas 24:13-35",
             "Depois que Jesus ressuscitou, dois discípulos voltavam tristes para a vila de Emaús. Jesus começou a caminhar com eles, mas eles não O reconheceram. No caminho, Ele explicou as Escrituras, e o coração deles ardia. Só quando Ele partiu o pão, na mesa, perceberam: era Jesus. Aqui você refaz a caminhada de Jesus, de Belém até Emaús, um culto de cada vez.")
        case .armadura:
            ("A história", "Efésios 6:10-18",
             "O apóstolo Paulo escreveu esta carta preso, vigiado por soldados romanos. Olhando para eles, comparou cada peça da roupa de guerra com a proteção que Deus dá. A luta do cristão não é contra pessoas, mas contra o mal, e Deus veste quem busca a Palavra.")
        case .sementes:
            ("A história", "Mateus 13:3-23",
             "Jesus contou que um semeador saiu a semear. Parte das sementes caiu no caminho, parte nas pedras, parte entre espinhos. Mas a que caiu em boa terra deu fruto: trinta, sessenta e até cem vezes mais. A semente é a Palavra de Deus. Quando você manda um versículo a alguém, está semeando no coração dela.")
        case .jerico:
            ("A história", "Josué 6",
             "Jericó tinha muralhas enormes. Deus mandou o povo de Israel dar uma volta ao redor da cidade por dia, durante seis dias, em silêncio. No sétimo dia, deram sete voltas, tocaram as trombetas e gritaram, e a muralha caiu. Não foi força: foi fé e obediência. Cada oração sua é um passo ao redor das muralhas da sua vida.")
        case .quiz:
            ("Como funciona", "Salmos 119:11",
             "São 500 perguntas sobre a Bíblia, das fáceis às difíceis. Depois de cada resposta aparece a explicação e onde está na Bíblia, para você aprender respondendo. As medalhas vão abrindo conforme você acerta.")
        }
    }

    var etapas: [Etapa] {
        switch self {
        case .emaus: [
            Etapa(nome: "Belém", meta: 1, ref: "Lucas 2:7", texto: "Jesus nasce numa manjedoura. Deus veio morar perto de nós, do jeito mais simples."),
            Etapa(nome: "Nazaré", meta: 2, ref: "Lucas 2:52", texto: "Jesus cresce na casa de José e Maria, em sabedoria e graça diante de Deus e das pessoas."),
            Etapa(nome: "Rio Jordão", meta: 3, ref: "Mateus 3:17", texto: "No batismo, o céu se abre e o Pai diz: “Este é o meu Filho amado”."),
            Etapa(nome: "Deserto", meta: 4, ref: "Mateus 4:4", texto: "Tentado por 40 dias, Jesus vence usando a Palavra: “Nem só de pão viverá o homem”."),
            Etapa(nome: "Caná", meta: 5, ref: "João 2:11", texto: "Numa festa de casamento, a água vira vinho. É o primeiro milagre de Jesus."),
            Etapa(nome: "Cafarnaum", meta: 6, ref: "Marcos 2:5", texto: "Amigos descem um paralítico pelo telhado. Jesus perdoa e cura: a fé dos amigos fez diferença."),
            Etapa(nome: "Monte das Bem-aventuranças", meta: 7, ref: "Mateus 5:3", texto: "O sermão do monte: felizes os humildes, os que choram, os que têm fome de justiça."),
            Etapa(nome: "Mar da Galileia", meta: 8, ref: "Marcos 4:39", texto: "No meio da tempestade, Jesus fala “Acalma-te” e o mar obedece."),
            Etapa(nome: "Jericó", meta: 9, ref: "Lucas 19:10", texto: "Zaqueu sobe na árvore para ver Jesus. Jesus vai à casa dele, e a vida dele muda."),
            Etapa(nome: "Betânia", meta: 10, ref: "João 11:25", texto: "Jesus chora com os amigos e chama Lázaro para fora do túmulo: “Eu sou a ressurreição e a vida”."),
            Etapa(nome: "Jerusalém", meta: 11, ref: "Lucas 24:6", texto: "A cruz e o túmulo vazio. “Ele não está aqui, mas ressuscitou!”"),
            Etapa(nome: "Emaús", meta: 12, ref: "Lucas 24:32", texto: "“Não ardia o nosso coração quando Ele nos falava pelo caminho?” Jesus caminhou com você até aqui."),
        ]
        case .armadura: [
            Etapa(nome: "Cinto da verdade", meta: 3, ref: "Efésios 6:14", texto: "O soldado prendia a roupa com o cinto para lutar sem tropeçar. A verdade de Deus segura tudo no lugar."),
            Etapa(nome: "Couraça da justiça", meta: 8, ref: "Efésios 6:14", texto: "A couraça protegia o peito e o coração. Viver o que é certo diante de Deus guarda o seu coração."),
            Etapa(nome: "Sandálias da paz", meta: 15, ref: "Efésios 6:15", texto: "Sandálias firmes para andar longe. Você está pronto para levar a paz de Jesus aonde for."),
            Etapa(nome: "Escudo da fé", meta: 25, ref: "Efésios 6:16", texto: "O escudo apagava as flechas de fogo. A fé apaga o medo, a dúvida e a acusação."),
            Etapa(nome: "Capacete da salvação", meta: 40, ref: "Efésios 6:17", texto: "O capacete protegia a cabeça. Saber que você é salvo guarda a sua mente das mentiras."),
            Etapa(nome: "Espada do Espírito", meta: 60, ref: "Efésios 6:17", texto: "A única arma de ataque é a Palavra de Deus. Foi com ela que Jesus venceu no deserto."),
        ]
        case .sementes: [
            Etapa(nome: "Semente lançada", meta: 1, ref: "Mateus 13:3", texto: "“O semeador saiu a semear.” Você mandou a primeira palavra a alguém."),
            Etapa(nome: "Brotou", meta: 3, ref: "Mateus 13:8", texto: "Caiu em boa terra e brotou. A palavra que você mandou começou a agir."),
            Etapa(nome: "Raízes fundas", meta: 6, ref: "Colossenses 2:7", texto: "Enraizados e firmes nEle. Raiz funda aguenta o sol e o vento."),
            Etapa(nome: "Árvore", meta: 10, ref: "Salmos 1:3", texto: "Como árvore plantada junto a ribeiros de águas, que dá fruto no seu tempo."),
            Etapa(nome: "Flores", meta: 15, ref: "Isaías 61:11", texto: "Como o jardim faz brotar o que nele se semeia, Deus faz florescer o que você planta."),
            Etapa(nome: "Frutos: 30, 60, 100", meta: 21, ref: "Mateus 13:23", texto: "Quem ouve e entende dá fruto: trinta, sessenta e cem por um. Seu jardim começou a frutificar."),
        ]
        case .jerico: [
            Etapa(nome: "1ª volta", meta: 3, ref: "Josué 6:3", texto: "Deus pede uma volta ao redor da cidade. Obedecer mesmo sem entender tudo já é fé."),
            Etapa(nome: "2ª volta", meta: 6, ref: "Josué 6:10", texto: "Em silêncio. Às vezes a oração é só estar diante de Deus, confiando."),
            Etapa(nome: "3ª volta", meta: 9, ref: "Josué 6:8", texto: "A arca ia na frente: Deus vai adiante de você em cada passo."),
            Etapa(nome: "4ª volta", meta: 12, ref: "Gálatas 6:9", texto: "Não desanime de fazer o bem: no tempo certo você vai colher."),
            Etapa(nome: "5ª volta", meta: 15, ref: "Josué 6:4", texto: "Os sacerdotes levavam trombetas. Louvor antes da vitória é fé em ação."),
            Etapa(nome: "6ª volta", meta: 18, ref: "Josué 6:14", texto: "O sexto dia, e a muralha ainda de pé. É a hora de continuar, não de desistir."),
            Etapa(nome: "A muralha caiu!", meta: 21, ref: "Josué 6:20", texto: "Sete voltas, as trombetas, o grito, e a muralha caiu. Nenhuma muralha é maior que o seu Deus."),
        ]
        case .quiz: [
            Etapa(nome: "Ovelha", meta: 10, ref: "João 10:27", texto: "“As minhas ovelhas ouvem a minha voz.” Você começou a ouvir."),
            Etapa(nome: "Discípulo", meta: 30, ref: "João 8:31", texto: "Discípulo é quem aprende e permanece na Palavra."),
            Etapa(nome: "Servo fiel", meta: 60, ref: "Mateus 25:21", texto: "“Muito bem, servo bom e fiel. Foste fiel no pouco.”"),
            Etapa(nome: "Levita", meta: 100, ref: "Neemias 8:8", texto: "Os levitas liam a Lei e explicavam ao povo. Você já explica a Palavra."),
            Etapa(nome: "Profeta", meta: 150, ref: "Amós 3:7", texto: "Os profetas conheciam o coração de Deus e falavam ao povo."),
            Etapa(nome: "Apóstolo", meta: 220, ref: "Atos 2:42", texto: "Os apóstolos ensinavam e firmavam a igreja na Palavra."),
            Etapa(nome: "Pastor de almas", meta: 300, ref: "1 Pedro 5:2", texto: "Apascentai o rebanho de Deus. Você conhece a Palavra para cuidar de pessoas."),
            Etapa(nome: "Mestre da Palavra", meta: 400, ref: "2 Timóteo 2:15", texto: "Obreiro aprovado, que maneja bem a palavra da verdade."),
            Etapa(nome: "Coroa da vida", meta: 500, ref: "Tiago 1:12", texto: "A coroa prometida a quem persevera. 500 acertos: sua fé tem raiz."),
        ]
        }
    }
}

// MARK: - Livro: seção "Jornadas da Fé" (só as liberadas)

struct SecaoJornadasLivro: View {
    @State private var liberadas: [Jornada] = []

    var body: some View {
        Group {
            if !liberadas.isEmpty {
                NavigationLink { TelaJornadas(jornadas: liberadas) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "map.fill").foregroundStyle(Tema.ouro).frame(width: 34, height: 34)
                            .background(Tema.marinho, in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Jornadas da Fé").font(.body.weight(.semibold)).foregroundStyle(.primary)
                            Text("\(liberadas.count) jornadas · seus gestos viram conquistas").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }.buttonStyle(.plain)
            }
        }
        .onAppear { liberadas = Jornada.allCases.filter(\.liberado) }
    }
}

/// Dentro do botão: as jornadas, cada uma com a explicação da história e de como avança.
struct TelaJornadas: View {
    let jornadas: [Jornada]
    @Environment(\.colorScheme) private var esquema
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Cada jornada conta uma história da Bíblia. Ela avança com um gesto seu na agenda, e esses gestos ensinam o app a escolher a palavra certa para você.")
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach(jornadas) { j in
                    NavigationLink { TelaJornada(jornada: j) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            CapaJornada(j: j)
                            Text(j.historia.texto).font(.footnote).foregroundStyle(.primary).lineLimit(4)
                                .multilineTextAlignment(.leading)
                            Label(j.comoAvanca, systemImage: "hand.tap.fill").font(.caption.bold()).foregroundStyle(Tema.ouro)
                        }
                        .padding(12)
                        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }.buttonStyle(.plain)
                }
            }.padding()
        }
        .background(Tema.fundo(esquema).ignoresSafeArea())
        .navigationTitle("Jornadas da Fé").navigationBarTitleDisplayMode(.inline)
    }
}

struct CapaJornada: View {
    let j: Jornada
    var body: some View {
        let e = j.etapa(j.total), n = j.etapas.count
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: j.icone).font(.title2).foregroundStyle(Tema.ouro)
                Spacer()
                Text("\(e)/\(n)").font(.caption.bold().monospacedDigit()).foregroundStyle(Tema.ouro)
            }
            Spacer(minLength: 0)
            Text(j.titulo).font(.system(.headline, design: .serif)).foregroundStyle(.white).lineLimit(2)
            ProgressView(value: Double(e), total: Double(n)).tint(Tema.ouro)
        }
        .padding(14)
        .frame(height: 130)
        .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.ouro.opacity(0.45), lineWidth: 1))
    }
}

// MARK: - Tela de cada jornada

struct TelaJornada: View {
    let jornada: Jornada
    @Environment(\.colorScheme) private var esquema
    @State private var mostrado: Double = 0          // etapa que o desenho mostra (anima até a real)
    @State private var conquista: Etapa?
    @State private var total = 0

    var body: some View {
        let etapa = jornada.etapa(total)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                cena
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [Tema.marinho, Tema.marinhoClaro], startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                proxima(etapa)
                if jornada == .quiz { QuizBiblia { total = jornada.total; verificar() } }
                historia
                VStack(alignment: .leading, spacing: 10) {
                    Text("Etapas").font(.system(.title3, design: .serif).bold())
                    ForEach(Array(jornada.etapas.enumerated()), id: \.offset) { i, e in
                        CartaoEtapa(etapa: e, numero: i + 1, aberta: i < etapa, unidade: jornada.unidade)
                    }
                }
            }
            .padding()
        }
        .background(Tema.fundo(esquema).ignoresSafeArea())
        .navigationTitle(jornada.titulo)
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if let c = conquista { ConquistaView(jornada: jornada, etapa: c) { withAnimation { conquista = nil } } } }
        .sensoryFeedback(.success, trigger: conquista?.nome)
        .onAppear {
            total = jornada.total
            mostrado = Double(UserDefaults.standard.integer(forKey: jornada.chaveVista))
            verificar()
        }
    }

    /// Se avançou desde a última visita: anima a cena até a etapa nova e comemora.
    func verificar() {
        let antes = UserDefaults.standard.integer(forKey: jornada.chaveVista)
        let agora = jornada.etapa(total)
        UserDefaults.standard.set(agora, forKey: jornada.chaveVista)
        guard agora != antes else { mostrado = Double(agora); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            withAnimation(.easeInOut(duration: agora > antes ? 2.4 : 0.3)) { mostrado = Double(agora) }
        }
        if agora > antes {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.9) {
                withAnimation(.spring(duration: 0.6)) { conquista = jornada.etapas[agora - 1] }
            }
        }
    }

    @ViewBuilder var cena: some View {
        switch jornada {
        case .emaus: CenaEmaus(progresso: mostrado)
        case .armadura: CenaArmadura(pecas: Int(mostrado.rounded()))
        case .sementes: CenaSementes(estagio: Int(mostrado.rounded()), arvores: total / 21)
        case .jerico: CenaJerico(voltas: Int(mostrado.rounded()))
        case .quiz: CenaMedalhas(abertas: Int(mostrado.rounded()))
        }
    }

    func proxima(_ etapa: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if etapa < jornada.etapas.count {
                let prox = jornada.etapas[etapa]
                let falta = prox.meta - total
                Text("Próxima: \(prox.nome)").font(.headline)
                Text("Falta\(falta == 1 ? "" : "m") \(falta) \(falta == 1 ? jornada.unidade.0 : jornada.unidade.1)")
                    .font(.subheadline).foregroundStyle(Tema.ouro)
                let base = etapa == 0 ? 0 : jornada.etapas[etapa - 1].meta
                ProgressView(value: Double(total - base), total: Double(max(1, prox.meta - base))).tint(Tema.ouro)
            } else {
                Label("Jornada completa! Glória a Deus.", systemImage: "crown.fill").font(.headline).foregroundStyle(Tema.ouro)
            }
            Text(jornada.comoAvanca).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    var historia: some View {
        let h = jornada.historia
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(h.titulo).font(.system(.title3, design: .serif).bold())
                Spacer()
                Text(h.ref).font(.caption.bold()).foregroundStyle(Tema.ouro)
            }
            Text(h.texto).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct CartaoEtapa: View {
    let etapa: Etapa
    let numero: Int
    let aberta: Bool
    let unidade: (String, String)
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(aberta ? Tema.ouro : Color.secondary.opacity(0.15)).frame(width: 34, height: 34)
                if aberta { Text("\(numero)").font(.subheadline.bold()).foregroundStyle(Tema.marinho) }
                else { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary) }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(etapa.nome).font(.subheadline.bold()).foregroundStyle(aberta ? .primary : .secondary)
                    Spacer()
                    Text(etapa.ref).font(.caption2.bold()).foregroundStyle(aberta ? Tema.ouro : .secondary)
                }
                Text(aberta ? etapa.texto : "Abre com \(etapa.meta) \(etapa.meta == 1 ? unidade.0 : unidade.1).")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(aberta ? 1 : 0.75)
    }
}

/// Tela de comemoração de cada etapa (como os prêmios do jogo).
struct ConquistaView: View {
    let jornada: Jornada
    let etapa: Etapa
    let fechar: () -> Void
    @State private var brilho = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: fechar)
            VStack(spacing: 14) {
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        Image(systemName: "sparkle").font(.system(size: 14)).foregroundStyle(Tema.ouro)
                            .offset(y: brilho ? -90 : -20)
                            .rotationEffect(.degrees(Double(i) * 30))
                            .opacity(brilho ? 0 : 1)
                    }
                    Circle().fill(RadialGradient(colors: [Tema.ouro.opacity(0.6), .clear], center: .center, startRadius: 5, endRadius: 70))
                        .frame(width: 140, height: 140).scaleEffect(brilho ? 1.15 : 0.8)
                    Image(systemName: jornada.icone).font(.system(size: 52, weight: .bold)).foregroundStyle(Tema.ouro)
                        .scaleEffect(brilho ? 1 : 0.3)
                }
                .frame(height: 150)
                Text("Nova conquista!").font(.caption.bold()).textCase(.uppercase).foregroundStyle(Tema.ouro)
                Text(etapa.nome).font(.system(.title, design: .serif).bold()).foregroundStyle(.white).multilineTextAlignment(.center)
                Text(etapa.texto).font(.callout).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center)
                Text(etapa.ref).font(.caption.bold()).foregroundStyle(Tema.ouro)
                ShareLink(item: "Conquistei “\(etapa.nome)” na jornada \(jornada.titulo)! \(etapa.texto) (\(etapa.ref))\n\n\(Convite.texto)") {
                    Label("Compartilhar", systemImage: "square.and.arrow.up").font(.subheadline.bold())
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(Tema.ouro, in: Capsule()).foregroundStyle(Tema.marinho)
                }
                Button("Continuar", action: fechar).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
            .padding(24)
            .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Tema.ouro.opacity(0.6), lineWidth: 1.5))
            .padding(28)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
        }
        .onAppear { withAnimation(.spring(duration: 1.1, bounce: 0.4)) { brilho = true } }
    }
}

// MARK: - Desenhos

private let pele = Color(red: 0.87, green: 0.70, blue: 0.55)
private let cabelo = Color(red: 0.32, green: 0.21, blue: 0.13)
private let tunica = Color(red: 0.96, green: 0.94, blue: 0.88)
private let manto = Color(red: 0.62, green: 0.16, blue: 0.18)
private let madeira = Color(red: 0.50, green: 0.33, blue: 0.18)

/// Jesus caminhando: túnica branca, manto vermelho, auréola dourada e cajado.
struct JesusFigura: View {
    var andando = true
    @State private var passo = false
    var body: some View {
        ZStack {
            // cajado
            Capsule().fill(madeira).frame(width: 3.5, height: 66).offset(x: 17, y: 4).rotationEffect(.degrees(passo ? 4 : -4), anchor: .bottom)
            // túnica
            Trapezio(topo: 0.45).fill(tunica).frame(width: 30, height: 46).offset(y: 14)
            // manto
            Trapezio(topo: 0.35).fill(manto).frame(width: 16, height: 42).offset(x: -6, y: 12).rotationEffect(.degrees(-6))
            // braço com o cajado
            Capsule().fill(tunica).frame(width: 6, height: 20).rotationEffect(.degrees(-40)).offset(x: 12, y: 4)
            // pés
            HStack(spacing: 6) {
                Capsule().fill(madeira).frame(width: 7, height: 4).offset(y: passo ? -1.5 : 0)
                Capsule().fill(madeira).frame(width: 7, height: 4).offset(y: passo ? 0 : -1.5)
            }.offset(y: 38)
            // auréola
            Circle().stroke(Tema.ouro, lineWidth: 2).frame(width: 25, height: 25).offset(y: -18)
                .shadow(color: Tema.ouro, radius: 4)
            // cabelo e barba
            Ellipse().fill(cabelo).frame(width: 17, height: 22).offset(y: -15)
            Circle().fill(pele).frame(width: 13, height: 13).offset(y: -18)
            Ellipse().fill(cabelo).frame(width: 11, height: 7).offset(y: -12)
        }
        .frame(width: 50, height: 90)
        .offset(y: passo ? -2 : 0)
        .onAppear {
            guard andando else { return }
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { passo = true }
        }
    }
}

struct Trapezio: Shape {
    var topo: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let m = r.width * (1 - topo) / 2
        p.move(to: CGPoint(x: r.minX + m, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - m, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: Emaús: trilha com 12 cidades; Jesus caminha até a cidade nova.

struct Trilha: Shape {
    var ate: Double
    var animatableData: Double { get { ate } set { ate = newValue } }
    static func ponto(_ t: Double, _ s: CGSize) -> CGPoint {
        CGPoint(x: 46 + t * (s.width - 92), y: s.height * 0.58 + sin(t * .pi * 5) * s.height * 0.22)
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let n = 260
        for k in 0...n {
            let pt = Self.ponto(Double(k) / Double(n) * ate, r.size)
            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

struct NaTrilha: ViewModifier, Animatable {
    var t: Double
    let tamanho: CGSize
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View { content.position(Trilha.ponto(t, tamanho)).offset(y: -40) }
}

struct CenaEmaus: View {
    let progresso: Double   // cidades alcançadas (0...12), animado
    let tamanho = CGSize(width: 1_150, height: 260)

    var body: some View {
        let cidades = Jornada.emaus.etapas
        let t = max(0, min(1, (progresso - 1) / 11))
        ScrollViewReader { leitor in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    // estrelas e colinas
                    ForEach(0..<40, id: \.self) { i in
                        Circle().fill(.white.opacity(0.5)).frame(width: 2, height: 2)
                            .position(x: CGFloat((i * 97) % 1_150), y: CGFloat((i * 53) % 70) + 8)
                    }
                    Trilha(ate: 1).stroke(.white.opacity(0.18), style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [2, 9]))
                    Trilha(ate: t).stroke(Tema.ouro, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .shadow(color: Tema.ouro.opacity(0.7), radius: 5)
                    ForEach(Array(cidades.enumerated()), id: \.offset) { i, c in
                        let p = Trilha.ponto(Double(i) / 11, tamanho)
                        let alcancada = Double(i) < progresso - 0.01
                        VStack(spacing: 4) {
                            Image(systemName: i == 11 ? "house.lodge.fill" : (i == 10 ? "building.columns.fill" : "house.fill"))
                                .font(.system(size: 16))
                                .foregroundStyle(alcancada ? Tema.ouro : .white.opacity(0.35))
                            Text(c.nome).font(.system(size: 10, weight: .semibold)).foregroundStyle(alcancada ? .white : .white.opacity(0.4))
                                .lineLimit(2).multilineTextAlignment(.center).frame(width: 82)
                        }
                        .position(x: p.x, y: p.y + 34)
                        .id(i)
                    }
                    JesusFigura().modifier(NaTrilha(t: t, tamanho: tamanho))
                        .opacity(progresso > 0.01 ? 1 : 0.5)
                }
                .frame(width: tamanho.width, height: tamanho.height)
            }
            .onAppear { leitor.scrollTo(max(0, Int(progresso.rounded()) - 1), anchor: .center) }
            .onChange(of: progresso) { _, v in withAnimation(.easeInOut(duration: 2.2)) { leitor.scrollTo(max(0, Int(v.rounded()) - 1), anchor: .center) } }
        }
        .frame(height: tamanho.height)
    }
}

// MARK: Armadura: guerreiro que vai sendo vestido peça por peça.

struct CenaArmadura: View {
    let pecas: Int
    private let metal = LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.55), Tema.ouro, Color(red: 0.55, green: 0.40, blue: 0.12)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
    private let entrada = AnyTransition.asymmetric(insertion: .scale(scale: 2.4).combined(with: .opacity).combined(with: .offset(y: -60)), removal: .opacity)

    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Tema.ouro.opacity(0.25), .clear], center: .center, startRadius: 10, endRadius: 140))
                .frame(width: 280, height: 280)
            // corpo (sombra do guerreiro)
            Group {
                Circle().fill(pele).frame(width: 34, height: 34).offset(y: -98)
                RoundedRectangle(cornerRadius: 12).fill(tunica).frame(width: 62, height: 82).offset(y: -40)
                Capsule().fill(tunica).frame(width: 15, height: 66).rotationEffect(.degrees(14)).offset(x: -42, y: -38)
                Capsule().fill(tunica).frame(width: 15, height: 66).rotationEffect(.degrees(-14)).offset(x: 42, y: -38)
                Trapezio(topo: 0.75).fill(tunica).frame(width: 62, height: 30).offset(y: 14)
                Capsule().fill(pele).frame(width: 15, height: 62).offset(x: -15, y: 54)
                Capsule().fill(pele).frame(width: 15, height: 62).offset(x: 15, y: 54)
            }
            // 1 cinto com corrente
            if pecas >= 1 {
                ZStack {
                    RoundedRectangle(cornerRadius: 3).fill(metal).frame(width: 68, height: 11)
                    HStack(spacing: 2) { ForEach(0..<7, id: \.self) { _ in Circle().stroke(Color(red: 0.55, green: 0.40, blue: 0.12), lineWidth: 1.5).frame(width: 7, height: 7) } }
                    RoundedRectangle(cornerRadius: 2).stroke(.white.opacity(0.8), lineWidth: 1.5).frame(width: 12, height: 13)
                }.offset(y: 0).transition(entrada)
            }
            // 2 couraça
            if pecas >= 2 {
                ZStack {
                    Couraca().fill(metal).frame(width: 66, height: 62)
                    Couraca().stroke(Color(red: 0.55, green: 0.40, blue: 0.12), lineWidth: 1.5).frame(width: 66, height: 62)
                    Path { p in p.move(to: CGPoint(x: 33, y: 8)); p.addLine(to: CGPoint(x: 33, y: 56)) }
                        .stroke(.white.opacity(0.5), lineWidth: 1.2).frame(width: 66, height: 62)
                }.offset(y: -44).transition(entrada)
            }
            // 3 sandálias
            if pecas >= 3 {
                HStack(spacing: 10) {
                    ForEach(0..<2, id: \.self) { _ in
                        VStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { _ in Capsule().fill(metal).frame(width: 17, height: 3) }
                            Capsule().fill(madeira).frame(width: 24, height: 7)
                        }
                    }
                }.offset(y: 80).transition(entrada)
            }
            // 4 escudo da fé
            if pecas >= 4 {
                ZStack {
                    Escudo().fill(metal).frame(width: 64, height: 78)
                    Escudo().stroke(Color(red: 0.55, green: 0.40, blue: 0.12), lineWidth: 2).frame(width: 64, height: 78)
                    Rectangle().fill(manto).frame(width: 7, height: 44)
                    Rectangle().fill(manto).frame(width: 32, height: 7).offset(y: -8)
                }.offset(x: -70, y: -16).transition(entrada)
            }
            // 5 capacete
            if pecas >= 5 {
                ZStack {
                    Capsule().fill(manto).frame(width: 9, height: 30).offset(y: -22)
                    UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 3, bottomTrailingRadius: 3, topTrailingRadius: 20)
                        .fill(metal).frame(width: 40, height: 26)
                    Rectangle().fill(Color(red: 0.55, green: 0.40, blue: 0.12)).frame(width: 3, height: 16).offset(y: 9)
                }.offset(y: -110).transition(entrada)
            }
            // 6 espada
            if pecas >= 6 {
                ZStack {
                    Espada().fill(LinearGradient(colors: [.white, Color(white: 0.75)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 12, height: 92).offset(y: -50)
                    Capsule().fill(metal).frame(width: 34, height: 7)
                    Capsule().fill(madeira).frame(width: 7, height: 22).offset(y: 14)
                }
                .rotationEffect(.degrees(-20)).offset(x: 66, y: -30)
                .shadow(color: .white.opacity(0.7), radius: 6)
                .transition(entrada)
            }
        }
        .frame(height: 290)
        .animation(.spring(duration: 0.9, bounce: 0.35), value: pecas)
    }
}

struct Couraca: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 6, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 6, y: r.minY), control: CGPoint(x: r.midX, y: r.minY + 14))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 18))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY - 6))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + 18), control: CGPoint(x: r.minX, y: r.maxY - 6))
        p.closeSubpath()
        return p
    }
}

struct Escudo: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + 8))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + 8), control: CGPoint(x: r.midX, y: r.minY - 6))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY * 0.7))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + 8), control: CGPoint(x: r.minX, y: r.maxY * 0.7))
        return p
    }
}

struct Espada: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 14))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + 14))
        p.closeSubpath()
        return p
    }
}

// MARK: Sementes: da semente aos frutos; a cada 21 envios, uma árvore no jardim.

struct CenaSementes: View {
    let estagio: Int      // 0...6
    let arvores: Int
    @State private var vento = false
    private let verde = Color(red: 0.30, green: 0.62, blue: 0.32)
    private let verdeEscuro = Color(red: 0.18, green: 0.45, blue: 0.22)

    var body: some View {
        ZStack(alignment: .bottom) {
            // sol
            Circle().fill(RadialGradient(colors: [Tema.ouro, Tema.ouro.opacity(0)], center: .center, startRadius: 4, endRadius: 50))
                .frame(width: 100, height: 100).offset(x: 110, y: -190)
            // jardim ao fundo
            if arvores > 0 {
                HStack(spacing: 6) {
                    ForEach(0..<min(arvores, 12), id: \.self) { _ in MiniArvore() }
                }.offset(y: -64).opacity(0.75)
            }
            // terra
            Ellipse().fill(LinearGradient(colors: [Color(red: 0.45, green: 0.30, blue: 0.18), Color(red: 0.30, green: 0.20, blue: 0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: 320, height: 90).offset(y: 30)
            // planta
            ZStack(alignment: .bottom) {
                if estagio >= 3 {   // raízes
                    ForEach([-30.0, -12, 10, 28], id: \.self) { a in
                        Capsule().fill(Color(red: 0.62, green: 0.48, blue: 0.30)).frame(width: 2.5, height: 30)
                            .rotationEffect(.degrees(a), anchor: .top).offset(y: 28)
                    }.transition(.opacity)
                }
                if estagio == 1 {
                    Ellipse().fill(Color(red: 0.55, green: 0.38, blue: 0.20)).frame(width: 14, height: 10).offset(y: -2)
                        .transition(.asymmetric(insertion: .offset(y: -200).combined(with: .opacity), removal: .opacity))
                }
                if estagio == 2 || estagio == 3 {
                    ZStack(alignment: .bottom) {
                        Capsule().fill(verde).frame(width: 4, height: estagio == 2 ? 30 : 56)
                        Folha().fill(verde).frame(width: 22, height: 12).rotationEffect(.degrees(-25)).offset(x: -11, y: estagio == 2 ? -24 : -48)
                        Folha().fill(verde).frame(width: 22, height: 12).rotationEffect(.degrees(205)).offset(x: 11, y: estagio == 2 ? -20 : -40)
                        if estagio == 3 {
                            Folha().fill(verdeEscuro).frame(width: 18, height: 10).rotationEffect(.degrees(-30)).offset(x: -9, y: -24)
                        }
                    }
                    .transition(.scale(scale: 0.1, anchor: .bottom).combined(with: .opacity))
                }
                if estagio >= 4 {
                    ZStack(alignment: .bottom) {
                        Trapezio(topo: 0.5).fill(madeira).frame(width: 22, height: 90)
                        ZStack {
                            Circle().fill(verdeEscuro).frame(width: 110).offset(x: -34, y: 8)
                            Circle().fill(verdeEscuro).frame(width: 110).offset(x: 34, y: 8)
                            Circle().fill(verde).frame(width: 130).offset(y: -22)
                            if estagio >= 5 {
                                ForEach(0..<14, id: \.self) { i in
                                    Circle().fill(.white).frame(width: 7).overlay(Circle().fill(Color.pink.opacity(0.6)).frame(width: 3))
                                        .offset(x: CGFloat((i * 37) % 120) - 60, y: CGFloat((i * 23) % 90) - 60)
                                }.transition(.scale.combined(with: .opacity))
                            }
                            if estagio >= 6 {
                                ForEach(0..<10, id: \.self) { i in
                                    Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.75, blue: 0.3), Color(red: 0.85, green: 0.35, blue: 0.15)], center: .topLeading, startRadius: 1, endRadius: 9))
                                        .frame(width: 13)
                                        .offset(x: CGFloat((i * 53) % 130) - 65, y: CGFloat((i * 31) % 80) - 40)
                                }.transition(.scale(scale: 0.1).combined(with: .opacity))
                            }
                        }
                        .rotationEffect(.degrees(vento ? 1.5 : -1.5), anchor: .bottom)
                        .offset(y: -112)
                    }
                    .transition(.scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
                }
            }
            .offset(y: -10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .clipped()
        .animation(.spring(duration: 1.2, bounce: 0.3), value: estagio)
        .onAppear { withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) { vento = true } }
    }
}

struct Folha: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.midY), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.5))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.midY), control: CGPoint(x: r.midX, y: r.maxY + r.height * 0.5))
        return p
    }
}

struct MiniArvore: View {
    var body: some View {
        VStack(spacing: -4) {
            Circle().fill(Color(red: 0.25, green: 0.55, blue: 0.28)).frame(width: 18)
            Rectangle().fill(madeira).frame(width: 3, height: 10)
        }
    }
}

// MARK: Jericó: o povo marcha ao redor; a cada volta uma trombeta acende; na 7ª a muralha cai.

struct CenaJerico: View {
    let voltas: Int   // 0...7
    private let pedra = Color(red: 0.80, green: 0.68, blue: 0.48)
    private let pedraEscura = Color(red: 0.62, green: 0.50, blue: 0.34)

    var body: some View {
        let caiu = voltas >= 7
        VStack(spacing: 10) {
            // 7 trombetas: cada volta acende uma
            HStack(spacing: 10) {
                ForEach(0..<7, id: \.self) { i in
                    Image(systemName: "megaphone.fill").font(.system(size: 15))
                        .foregroundStyle(i < voltas ? Tema.ouro : .white.opacity(0.25))
                        .scaleEffect(i < voltas ? 1 : 0.8)
                        .shadow(color: i < voltas ? Tema.ouro : .clear, radius: 4)
                }
            }
            .padding(.top, 16)
            ZStack(alignment: .bottom) {
                // casas da cidade atrás do muro
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        Rectangle().fill(pedraEscura.opacity(0.8)).frame(width: 26, height: CGFloat(30 + (i * 17) % 34))
                    }
                }.offset(y: -40)
                // muralha de tijolos
                VStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { linha in
                        HStack(spacing: 2) {
                            ForEach(0..<9, id: \.self) { col in
                                let k = linha * 9 + col
                                RoundedRectangle(cornerRadius: 2).fill(k % 3 == 0 ? pedraEscura : pedra)
                                    .frame(width: 30, height: 14)
                                    .rotationEffect(.degrees(caiu ? Double((k * 47) % 120) - 60 : 0))
                                    .offset(x: caiu ? CGFloat((k * 29) % 60) - 30 : 0,
                                            y: caiu ? CGFloat(90 - linha * 16) + CGFloat((k * 13) % 20) : 0)
                                    .animation(.spring(duration: 1.0, bounce: 0.25).delay(caiu ? Double((4 - linha) * 9 + col) * 0.025 : 0), value: caiu)
                            }
                        }.offset(x: linha % 2 == 0 ? 0 : 8)
                    }
                }
                .offset(y: -16)
                // povo marchando
                MarchaPovo(ativa: !caiu && voltas > 0).offset(y: 4)
                if caiu {
                    Text("A muralha caiu!").font(.system(.title2, design: .serif).bold()).foregroundStyle(Tema.ouro)
                        .shadow(color: .black, radius: 4).offset(y: -120)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: 220)
            Text(caiu ? "Nenhuma muralha é maior que o seu Deus." : "Volta \(min(voltas + 1, 7)) de 7")
                .font(.caption.bold()).foregroundStyle(.white.opacity(0.8)).padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .clipped()
        .animation(.spring(duration: 0.8), value: voltas)
    }
}

struct MarchaPovo: View {
    let ativa: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !ativa)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                ForEach(0..<6, id: \.self) { i in
                    let x = (t * 22 + Double(i) * 46).truncatingRemainder(dividingBy: Double(g.size.width) + 40) - 20
                    VStack(spacing: 1) {
                        Circle().fill(pele).frame(width: 7)
                        Trapezio(topo: 0.5).fill(i == 0 ? tunica : (i % 2 == 0 ? manto : Color(red: 0.35, green: 0.45, blue: 0.65)))
                            .frame(width: 11, height: 15)
                    }
                    .offset(y: sin(t * 8 + Double(i)) * 1.5)
                    .position(x: x, y: g.size.height - 14)
                }
            }
        }
        .frame(height: 30)
    }
}

// MARK: Quiz: medalhas que vão abrindo.

struct CenaMedalhas: View {
    let abertas: Int
    var body: some View {
        let etapas = Jornada.quiz.etapas
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
            ForEach(Array(etapas.enumerated()), id: \.offset) { i, e in
                Medalha(nome: e.nome, nivel: i, aberta: i < abertas)
            }
        }
        .padding(18)
        .animation(.spring(duration: 0.9, bounce: 0.4), value: abertas)
    }
}

struct Medalha: View {
    let nome: String
    let nivel: Int
    let aberta: Bool
    static let simbolos = ["hare.fill", "book.fill", "hands.sparkles.fill", "music.note", "flame.fill", "globe.americas.fill", "staroflife.fill", "graduationcap.fill", "crown.fill"]
    var cores: [Color] {
        switch nivel {
        case 0...2: [Color(red: 0.85, green: 0.6, blue: 0.4), Color(red: 0.55, green: 0.33, blue: 0.18)]   // bronze
        case 3...5: [Color(white: 0.95), Color(white: 0.6)]                                                  // prata
        default: [Color(red: 1, green: 0.9, blue: 0.55), Color(red: 0.75, green: 0.55, blue: 0.15)]           // ouro
        }
    }
    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                HStack(spacing: 4) {
                    Trapezio(topo: 1).fill(manto).frame(width: 12, height: 22).rotationEffect(.degrees(15))
                    Trapezio(topo: 1).fill(Color(red: 0.2, green: 0.3, blue: 0.55)).frame(width: 12, height: 22).rotationEffect(.degrees(-15))
                }.offset(y: 26)
                Circle().fill(aberta ? AnyShapeStyle(LinearGradient(colors: cores, startPoint: .topLeading, endPoint: .bottomTrailing))
                                     : AnyShapeStyle(Color.white.opacity(0.12)))
                    .frame(width: 58, height: 58)
                    .overlay(Circle().stroke(aberta ? .white.opacity(0.7) : .white.opacity(0.2), lineWidth: 2).padding(4))
                    .shadow(color: aberta ? cores[0].opacity(0.8) : .clear, radius: 8)
                Image(systemName: aberta ? Self.simbolos[min(nivel, 8)] : "lock.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(aberta ? Tema.marinho.opacity(0.8) : .white.opacity(0.35))
            }
            .scaleEffect(aberta ? 1 : 0.85)
            .rotation3DEffect(.degrees(aberta ? 0 : 180), axis: (x: 0, y: 1, z: 0))
            Text(nome).font(.system(size: 11, weight: .semibold)).foregroundStyle(aberta ? .white : .white.opacity(0.4))
                .multilineTextAlignment(.center).lineLimit(2)
        }
    }
}

// MARK: - Quiz da Bíblia (500 perguntas no arquivo quiz_biblia.json)

struct PerguntaBiblia: Codable {
    let p: String
    let c: String
    let e: [String]
    let r: String
    let n: Int
    let x: String
}

enum BancoQuiz {
    static let perguntas: [PerguntaBiblia] = {
        guard let u = Bundle.main.url(forResource: "quiz_biblia", withExtension: "json"), let d = try? Data(contentsOf: u),
              let l = try? JSONDecoder().decode([PerguntaBiblia].self, from: d) else { return [] }
        return l
    }()
}

struct QuizBiblia: View {
    var aoAcertar: () -> Void = {}
    @AppStorage("jogo.quiz.pontos") private var pontos = 0
    @AppStorage("jogo.quiz.vistas") private var vistasTexto = ""
    @State private var rodada: [Int] = []
    @State private var indice = 0
    @State private var escolhida: String?
    @State private var opcoes: [String] = []
    @State private var acertosRodada = 0

    static let porRodada = 10

    var body: some View {
        let banco = BancoQuiz.perguntas
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("\(pontos) acertos", systemImage: "star.fill").font(.subheadline.bold()).foregroundStyle(Tema.ouro)
                Spacer()
                Text("\(vistas.count)/\(banco.count) perguntas").font(.caption).foregroundStyle(.secondary)
            }
            if banco.isEmpty {
                Text("As perguntas estão chegando na próxima versão.").font(.callout).foregroundStyle(.secondary)
            } else if rodada.isEmpty {
                Button { comecar() } label: {
                    Label("Responder \(Self.porRodada) perguntas", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.borderedProminent).tint(Tema.ouro).foregroundStyle(Tema.marinho)
            } else if indice < rodada.count {
                let q = banco[rodada[indice]]
                ProgressView(value: Double(indice), total: Double(rodada.count)).tint(Tema.ouro)
                Text(["", "Fácil", "Médio", "Difícil"][min(max(q.n, 1), 3)]).font(.caption2.bold()).foregroundStyle(.secondary)
                Text(q.p).font(.system(.title3, design: .serif)).fixedSize(horizontal: false, vertical: true)
                ForEach(opcoes, id: \.self) { o in
                    Button { responder(o, q) } label: {
                        HStack {
                            Text(o).multilineTextAlignment(.leading)
                            Spacer()
                            if escolhida != nil && o == q.c { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            else if escolhida == o { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                        }
                        .padding(12)
                        .background(cor(o, q), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }.buttonStyle(.plain).disabled(escolhida != nil)
                }
                if escolhida != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(escolhida == q.c ? "Acertou! 🙌" : "Resposta: \(q.c)").font(.subheadline.bold())
                        Text(q.x).font(.callout)
                        Text(q.r).font(.caption.bold()).foregroundStyle(Tema.ouro)
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tema.ouro.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    Button(indice + 1 < rodada.count ? "Próxima" : "Ver resultado") {
                        withAnimation(.snappy) { indice += 1; escolhida = nil; embaralhar() }
                    }.font(.headline).frame(maxWidth: .infinity).buttonStyle(.bordered).tint(Tema.ouro)
                }
            } else {
                VStack(spacing: 8) {
                    Text("\(acertosRodada) de \(rodada.count)").font(.system(.largeTitle, design: .serif).bold()).foregroundStyle(Tema.ouro)
                    Text(acertosRodada >= 8 ? "Que conhecimento da Palavra!" : acertosRodada >= 5 ? "Muito bem! Continue aprendendo." : "Cada pergunta é um aprendizado.")
                        .font(.callout)
                    Button("Responder mais \(Self.porRodada)") { comecar() }.buttonStyle(.borderedProminent).tint(Tema.ouro).foregroundStyle(Tema.marinho)
                }.frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .sensoryFeedback(.success, trigger: pontos)
        .animation(.snappy, value: escolhida)
    }

    var vistas: Set<Int> { Set(vistasTexto.split(separator: ",").compactMap { Int($0) }) }

    func cor(_ o: String, _ q: PerguntaBiblia) -> Color {
        guard let e = escolhida else { return Color.secondary.opacity(0.1) }
        if o == q.c { return Color.green.opacity(0.18) }
        if o == e { return Color.red.opacity(0.15) }
        return Color.secondary.opacity(0.06)
    }

    /// Escolhe perguntas ainda não vistas, puxando mais difíceis conforme a pessoa acerta.
    func comecar() {
        let banco = BancoQuiz.perguntas
        var v = vistas
        if v.count >= banco.count { v = []; vistasTexto = "" }
        let nivelAlvo = pontos < 60 ? 1 : pontos < 220 ? 2 : 3
        let livres = banco.indices.filter { !v.contains($0) }
        let perto = livres.filter { abs(banco[$0].n - nivelAlvo) <= 1 }.shuffled()
        var escolha = Array(perto.prefix(Self.porRodada))
        if escolha.count < Self.porRodada { escolha += livres.filter { !escolha.contains($0) }.shuffled().prefix(Self.porRodada - escolha.count) }
        rodada = escolha.sorted { banco[$0].n < banco[$1].n }
        indice = 0; escolhida = nil; acertosRodada = 0
        embaralhar()
    }

    func embaralhar() {
        guard indice < rodada.count else { return }
        let q = BancoQuiz.perguntas[rodada[indice]]
        opcoes = ([q.c] + q.e.prefix(3)).shuffled()
    }

    func responder(_ o: String, _ q: PerguntaBiblia) {
        escolhida = o
        var v = vistas; v.insert(rodada[indice]); vistasTexto = v.sorted().map(String.init).joined(separator: ",")
        if o == q.c { pontos += 1; acertosRodada += 1; aoAcertar() }
    }
}

// MARK: - ADM: liberar cada jornada e testar os gestos

struct AdmJogos: View {
    @State private var atualizar = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ligue para aparecer no Livro das Respostas (só neste iPhone por enquanto).").font(.caption).foregroundStyle(.secondary)
            ForEach(Jornada.allCases) { j in LiberarJornada(jornada: j) }
            Divider()
            Text("Testar: somar gestos de verdade (para ver as animações)").font(.footnote.bold())
            let _ = atualizar
            ForEach([(Gesto.presenca, "Presença no culto"), (.leitura, "Leitura"), (.envio, "Envio"), (.oracao, "Oração")], id: \.0) { g, nome in
                HStack {
                    Text("\(nome): \(Gestos.total(g))").font(.subheadline)
                    Spacer()
                    Button("+1") { Gestos.somar(g); atualizar += 1 }.buttonStyle(.bordered)
                    Button("+5") { Gestos.somar(g, quantos: 5); atualizar += 1 }.buttonStyle(.bordered)
                }
            }
            HStack {
                Text("Acertos no quiz: \(UserDefaults.standard.integer(forKey: "jogo.quiz.pontos"))").font(.subheadline)
                Spacer()
                Button("+10") {
                    UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "jogo.quiz.pontos") + 10, forKey: "jogo.quiz.pontos"); atualizar += 1
                }.buttonStyle(.bordered)
            }
            Text("Perguntas no banco: \(BancoQuiz.perguntas.count)").font(.caption).foregroundStyle(.secondary)
            Button("Zerar todas as jornadas", role: .destructive) { Gestos.zerar(); atualizar += 1 }.font(.footnote)
        }
    }
}

struct LiberarJornada: View {
    let jornada: Jornada
    @AppStorage private var ligado: Bool
    init(jornada: Jornada) {
        self.jornada = jornada
        #if DEBUG
        _ligado = AppStorage(wrappedValue: true, jornada.chave)
        #else
        _ligado = AppStorage(wrappedValue: false, jornada.chave)
        #endif
    }
    var body: some View {
        Toggle(isOn: $ligado) {
            VStack(alignment: .leading, spacing: 1) {
                Label(jornada.titulo, systemImage: jornada.icone)
                Text(jornada.comoAvanca).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
        }.font(.subheadline)
    }
}
