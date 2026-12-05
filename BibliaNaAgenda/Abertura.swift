import SwiftUI

// Abertura da primeira vez: amanhecer sobre os montes com a cruz, as 8 perguntas da fé,
// o perfil da pessoa e o app como solução. O céu clareia a cada passo (da noite para a luz).

struct AberturaView: View {
    var aoTerminar: () -> Void
    @EnvironmentObject var agenda: AgendaStore
    @Environment(\.accessibilityReduceMotion) private var reduzir
    @ObservedObject private var musica = MusicaAbertura.shared
    @ObservedObject private var falador = Falador.shared

    enum Passo: Hashable { case inicio, acolhida, pergunta(Int), preparando, resultado, vitrine(Int), final }
    @State private var passo: Passo = .inicio
    @State private var respostas: [Int: Set<String>] = [:]
    @State private var perfil: Perfil?
    @State private var eco: (String, String)?
    @State private var voltando = false

    private var ordem: [Passo] {
        var o: [Passo] = [.inicio, .acolhida]
        for i in 0..<perguntasFe.count { o.append(.pergunta(i)) }
        o.append(.preparando); o.append(.resultado)
        for i in 0..<4 { o.append(.vitrine(i)) }
        o.append(.final)
        return o
    }
    /// 0 = noite, 1 = amanhecer.
    private var luz: Double {
        guard passo != .inicio, let i = ordem.firstIndex(of: passo) else { return 0.12 }
        return min(1, max(0.12, Double(i - 1) / Double(ordem.count - 4)))
    }

    var body: some View {
        ZStack {
            CenaAmanhecer(luz: luz, animar: !reduzir)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 1.6), value: luz)
            LinearGradient(colors: [.clear, Color(red: 0.03, green: 0.05, blue: 0.1).opacity(0.35), Color(red: 0.03, green: 0.05, blue: 0.1).opacity(0.85)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            conteudo
                .id(passo)
                .transition(.asymmetric(insertion: .move(edge: voltando ? .leading : .trailing).combined(with: .opacity),
                                        removal: .opacity))
        }
        .overlay(alignment: .topTrailing) {
            // Liga e desliga a música de fundo.
            Button { musica.ligada.toggle() } label: {
                Image(systemName: musica.ligada ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                    .frame(width: 36, height: 36).background(.white.opacity(0.1), in: Circle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(musica.ligada ? "Desligar música" : "Ligar música")
            .padding(.trailing, 18).padding(.top, 4)
        }
        .preferredColorScheme(.dark)
        .tint(Tema.ouro)
        .sensoryFeedback(.selection, trigger: passo)
        .onAppear { musica.tocar() }
        .onDisappear { musica.encerrar() }
        .onChange(of: falador.falando) { _, v in musica.abaixar(v != nil) }
    }

    @ViewBuilder private var conteudo: some View {
        switch passo {
        case .inicio: TelaInicio { ir(.acolhida) }
        case .acolhida: telaAcolhida
        case .pergunta(let i): telaPergunta(i)
        case .preparando: TelaPreparando { ir(.resultado) }
        case .resultado: if let perfil { TelaResultado(perfil: perfil) { ir(.vitrine(0)) } }
        case .vitrine(let i): TelaVitrine(indice: i, perfil: perfil) { ir(i < 3 ? .vitrine(i + 1) : .final) }
        case .final: telaFinal
        }
    }

    private func ir(_ p: Passo, voltar: Bool = false) {
        voltando = voltar
        if case .pergunta = p, eco == nil { VozAbertura.shared.parar() }
        if case .vitrine = p { VozAbertura.shared.parar() }
        withAnimation(.spring(duration: 0.7, bounce: 0.1)) { passo = p }
    }

    // MARK: Acolhida
    private var telaAcolhida: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            Rotulo("Você não chegou aqui por acaso")
            Text("Algo em você está buscando a Palavra de Deus.")
                .font(.system(size: 36, weight: .semibold, design: .serif)).foregroundStyle(.white)
            Text("Vamos conhecer seu coração em 8 perguntas rápidas. Com elas, cada versículo vai chegar na hora certa, do jeito que fala com você.")
                .font(.body).foregroundStyle(Abertura.creme.opacity(0.85))
            BotaoOuro("Sim, estou buscando") { ir(.pergunta(0)) }.padding(.top, 18)
            Button("Leva menos de 1 minuto") { ir(.pergunta(0)) }
                .font(.subheadline).foregroundStyle(Abertura.creme.opacity(0.7)).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 26).padding(.bottom, 24)
    }

    // MARK: Perguntas
    private func telaPergunta(_ i: Int) -> some View {
        let q = perguntasFe[i]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button { ir(i == 0 ? .acolhida : .pergunta(i - 1), voltar: true) } label: {
                    Image(systemName: "chevron.left").font(.headline).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(.white.opacity(0.1), in: Circle())
                }
                GeometryReader { g in
                    Capsule().fill(.white.opacity(0.15))
                        .overlay(alignment: .leading) {
                            Capsule().fill(LinearGradient(colors: [Abertura.ouro, Abertura.ouroClaro], startPoint: .leading, endPoint: .trailing))
                                .frame(width: g.size.width * Double(i + 1) / Double(perguntasFe.count))
                                .shadow(color: Abertura.ouroClaro, radius: 5)
                        }
                }.frame(height: 4)
                Text("\(i + 1)/\(perguntasFe.count)").font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Abertura.ouroClaro)
            }
            .padding(.bottom, 22).padding(.trailing, 46)   // espaço do botão da música
            Rotulo("Sua jornada com Deus")
            Text(q.titulo).font(.system(size: 31, weight: .semibold, design: .serif)).foregroundStyle(.white)
                .padding(.top, 8).fixedSize(horizontal: false, vertical: true)
            Text(q.sub).font(.subheadline).foregroundStyle(Abertura.creme.opacity(0.75)).padding(.top, 6).padding(.bottom, 18)
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(q.opcoes.enumerated()), id: \.element.id) { k, o in
                        OpcaoFe(icone: o.icone, texto: o.texto, marcado: respostas[i, default: []].contains(o.id), atraso: Double(k) * 0.07) {
                            escolher(i, o.id, varias: q.varias)
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            .opacity(eco == nil ? 1 : 0.12)
            .animation(.easeInOut(duration: 0.5), value: eco == nil)
            if q.varias {
                BotaoOuro("Continuar") { proxima(i) }
                    .disabled(respostas[i, default: []].isEmpty)
                    .opacity(respostas[i, default: []].isEmpty ? 0.4 : 1)
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 20)
        .overlay {
            if let eco {
                VStack(alignment: .leading, spacing: 8) {
                    Text("“\(eco.0)”").font(.system(size: 21, design: .serif)).italic().foregroundStyle(Abertura.creme)
                    Text(eco.1.uppercased()).font(.caption.weight(.semibold)).tracking(1).foregroundStyle(Abertura.ouroClaro)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Abertura.ouroClaro.opacity(0.45)))
                .padding(.horizontal, 22)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
    }

    private func escolher(_ i: Int, _ id: String, varias: Bool) {
        if varias {
            if respostas[i, default: []].contains(id) { respostas[i, default: []].remove(id) } else { respostas[i, default: []].insert(id) }
            return
        }
        respostas[i] = [id]
        if i == 0, let e = Abertura.eco[id] {
            // Deus "responde" ao coração antes da próxima pergunta.
            withAnimation(.spring(duration: 0.5)) { eco = e }
            Task {
                try? await Task.sleep(for: .seconds(3.2))
                withAnimation { eco = nil }
                proxima(i)
            }
        } else {
            Task { try? await Task.sleep(for: .seconds(0.38)); proxima(i) }
        }
    }

    private func proxima(_ i: Int) {
        guard passo == .pergunta(i) else { return }
        if i < perguntasFe.count - 1 { ir(.pergunta(i + 1)); return }
        perfil = Perfil.montar(respostas)
        UserDefaults.standard.set(true, forKey: "jornada.mostrada")
        Task { await agenda.atualizar() }
        ir(.preparando)
    }

    // MARK: Final
    private var telaFinal: some View {
        VStack(spacing: 14) {
            Spacer()
            Rotulo("Tudo pronto")
            Text("Seu dia começa\ncom Deus.").font(.system(size: 42, weight: .semibold, design: .serif))
                .foregroundStyle(.white).multilineTextAlignment(.center)
            Text("Agora o app vai pedir acesso ao seu Calendário, para cada compromisso receber a sua palavra.")
                .font(.body).foregroundStyle(Abertura.creme.opacity(0.85)).multilineTextAlignment(.center)
            Label("Hoje é tudo liberado, de presente", systemImage: "gift.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Abertura.ouroClaro)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Abertura.ouroClaro.opacity(0.16), in: Capsule())
                .overlay(Capsule().stroke(Abertura.ouroClaro.opacity(0.4)))
                .padding(.vertical, 10)
            BotaoOuro("Começar minha jornada") {
                Metricas.usar("abertura.fim")
                musica.encerrar()
                VozAbertura.shared.parar()
                aoTerminar()
            }
        }
        .padding(.horizontal, 26).padding(.bottom, 24)
    }
}

// MARK: - Cores e textos

enum Abertura {
    static let ouro = Color(red: 0.85, green: 0.70, blue: 0.37)
    static let ouroClaro = Color(red: 0.95, green: 0.84, blue: 0.54)
    static let creme = Color(red: 0.96, green: 0.92, blue: 0.83)
    static let eco: [String: (String, String)] = [
        "paz": ("A paz de Deus, que excede todo entendimento, guardará o seu coração.", "Filipenses 4:7"),
        "ansioso": ("Lancem sobre Ele toda a ansiedade, porque Ele tem cuidado de vocês.", "1 Pedro 5:7"),
        "cansado": ("Vinde a mim, todos os que estais cansados, e eu vos aliviarei.", "Mateus 11:28"),
        "triste": ("Perto está o Senhor dos que têm o coração quebrantado.", "Salmos 34:18"),
        "grato": ("Este é o dia que o Senhor fez; alegremo-nos nele.", "Salmos 118:24"),
    ]
}

private struct Rotulo: View {
    let texto: String
    init(_ t: String) { texto = t }
    var body: some View {
        Text(texto.uppercased()).font(.caption.weight(.bold)).tracking(2).foregroundStyle(Abertura.ouroClaro)
    }
}

private struct BotaoOuro: View {
    let titulo: String
    let acao: () -> Void
    init(_ t: String, acao: @escaping () -> Void) { titulo = t; self.acao = acao }
    var body: some View {
        Button(action: acao) {
            Text(titulo).font(.headline).foregroundStyle(Tema.marinho)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(LinearGradient(colors: [Abertura.ouroClaro, Abertura.ouro], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Abertura.ouro.opacity(0.45), radius: 16, y: 8)
        }
        .buttonStyle(Apertar())
    }
}

private struct Apertar: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

private struct OpcaoFe: View {
    let icone: String, texto: String, marcado: Bool, atraso: Double
    let acao: () -> Void
    @State private var visivel = false
    var body: some View {
        Button(action: acao) {
            HStack(spacing: 14) {
                Image(systemName: icone).font(.title3).foregroundStyle(Abertura.ouroClaro)
                    .frame(width: 40, height: 40)
                    .background(Abertura.ouro.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(texto).font(.body.weight(.medium)).foregroundStyle(.white).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if marcado { Image(systemName: "checkmark").font(.headline).foregroundStyle(Abertura.ouroClaro).transition(.scale) }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(.ultraThinMaterial.opacity(0.7), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .background(Abertura.ouro.opacity(marcado ? 0.28 : 0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(marcado ? Abertura.ouroClaro : .white.opacity(0.12), lineWidth: marcado ? 1.5 : 1))
            .shadow(color: marcado ? Abertura.ouroClaro.opacity(0.35) : .clear, radius: 12)
        }
        .buttonStyle(Apertar())
        .sensoryFeedback(.selection, trigger: marcado)
        .opacity(visivel ? 1 : 0)
        .offset(y: visivel ? 0 : 14)
        .onAppear { withAnimation(.spring(duration: 0.55).delay(0.15 + atraso)) { visivel = true } }
        .animation(.snappy, value: marcado)
    }
}

// MARK: - Início (versículo escrito letra a letra)

private struct TelaInicio: View {
    let seguir: () -> Void
    private let verso = "“Vinde a mim, todos os que estais cansados e sobrecarregados, e eu vos aliviarei.”"
    @State private var mostrado = ""
    @State private var refVisivel = false
    @State private var brilho = false
    @Environment(\.accessibilityReduceMotion) private var reduzir

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            CruzLatina().fill(Abertura.ouroClaro).frame(width: 22, height: 34)
                .frame(width: 76, height: 76)
                .background(LinearGradient(colors: [Color(red: 0.11, green: 0.17, blue: 0.27), Tema.marinho], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .shadow(color: Abertura.ouroClaro.opacity(brilho ? 0.85 : 0.45), radius: brilho ? 34 : 20)
                .padding(.bottom, 18)
            Rotulo("Agenda com Deus")
            Text("Antes de tudo,\nrespire.").font(.system(size: 44, weight: .semibold, design: .serif))
                .foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 8)
            ZStack(alignment: .top) {
                Text(verso).hidden()   // reserva o espaço do versículo inteiro
                Text(mostrado)
            }
            .font(.system(size: 21, design: .serif)).italic().foregroundStyle(Abertura.creme)
            .multilineTextAlignment(.center).padding(.top, 18)
            Text("MATEUS 11:28").font(.footnote.weight(.semibold)).tracking(1.5).foregroundStyle(Abertura.ouroClaro)
                .opacity(refVisivel ? 1 : 0).padding(.top, 8)
            BotaoOuro("Começar", acao: seguir).padding(.top, 30)
        }
        .padding(.horizontal, 26).padding(.bottom, 24)
        .task {
            withAnimation(.easeInOut(duration: 2).repeatForever()) { brilho = true }
            if reduzir { mostrado = verso; refVisivel = true; return }
            for ch in verso {
                mostrado.append(ch)
                try? await Task.sleep(for: .milliseconds(38))
            }
            withAnimation(.easeIn(duration: 0.6)) { refVisivel = true }
        }
    }
}

// MARK: - Preparando

private struct TelaPreparando: View {
    let seguir: () -> Void
    private let etapas = ["Ouvindo o seu coração", "Escolhendo versículos para você", "Ligando a Palavra aos seus compromissos", "Preparando sua jornada com Deus"]
    @State private var feitas = 0

    var body: some View {
        VStack(spacing: 30) {
            Spacer()
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                ZStack {
                    ForEach(0..<3) { k in
                        let f = (t / 2.4 + Double(k) / 3).truncatingRemainder(dividingBy: 1)
                        Circle().stroke(Abertura.ouroClaro.opacity(0.6 * (1 - f)), lineWidth: 1.5)
                            .scaleEffect(0.4 + f)
                    }
                    CruzLatina().fill(Abertura.ouroClaro).frame(width: 34, height: 52)
                        .shadow(color: Abertura.ouroClaro, radius: 14)
                }
                .frame(width: 170, height: 170)
            }
            Text("Preparando sua Palavra…").font(.system(size: 30, weight: .semibold, design: .serif)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(etapas.enumerated()), id: \.offset) { i, e in
                    HStack(spacing: 10) {
                        Image(systemName: i < feitas ? "sparkle" : "circle.dotted")
                            .foregroundStyle(i < feitas ? Abertura.ouroClaro : .white.opacity(0.4))
                            .contentTransition(.symbolEffect(.replace))
                        Text(e).foregroundStyle(.white.opacity(i < feitas ? 1 : 0.35))
                    }
                    .font(.callout)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 26)
        .task {
            for i in 1...etapas.count {
                try? await Task.sleep(for: .milliseconds(800))
                withAnimation(.easeOut(duration: 0.4)) { feitas = i }
            }
            try? await Task.sleep(for: .milliseconds(700))
            seguir()
        }
        .sensoryFeedback(.impact(weight: .light), trigger: feitas)
    }
}

// MARK: - Resultado

private struct TelaResultado: View {
    let perfil: Perfil
    let seguir: () -> Void
    @State private var cheio = false
    @State private var pulso = false

    private var icone: String {
        switch perfil.precisa {
        case "consolo": "bird.fill"
        case "forca": "shield.fill"
        case "sabedoria": "safari.fill"
        default: "rainbow"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    Rotulo("Seu jeito de ouvir Deus").padding(.top, 20)
                    Image(systemName: icone).font(.system(size: 44)).symbolRenderingMode(.multicolor)
                        .foregroundStyle(Abertura.ouroClaro)
                        .frame(width: 110, height: 110)
                        .background(RadialGradient(colors: [Abertura.ouroClaro.opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: 60))
                        .scaleEffect(pulso ? 1.06 : 1)
                    Text(perfil.nome).font(.system(size: 32, weight: .semibold, design: .serif))
                        .foregroundStyle(.white).multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("“\(perfil.versiculoDoPerfil.0)”").font(.system(size: 20, design: .serif)).italic().foregroundStyle(Abertura.creme)
                        Text(perfil.versiculoDoPerfil.1.uppercased()).font(.caption.weight(.semibold)).tracking(1).foregroundStyle(Abertura.ouroClaro)
                        VStack(spacing: 12) {
                            barra("Proximidade com Deus", perfil.fe, 5)
                            barra("Vida de oração", perfil.entrega, 5)
                            barra("Conhecimento da Palavra", perfil.conhecimento, 4)
                        }.padding(.top, 8)
                    }
                    .padding(20)
                    .background(.ultraThinMaterial.opacity(0.75), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Abertura.ouroClaro.opacity(0.35)))
                }
            }
            .scrollIndicators(.hidden)
            BotaoOuro("Ver como Deus vai falar comigo", acao: seguir).padding(.top, 14)
        }
        .padding(.horizontal, 24).padding(.bottom, 24)
        .sensoryFeedback(.success, trigger: cheio)
        .onAppear {
            withAnimation(.spring(duration: 1.4, bounce: 0.1).delay(0.3)) { cheio = true }
            withAnimation(.easeInOut(duration: 1.5).repeatForever()) { pulso = true }
        }
    }

    private func barra(_ nome: String, _ v: Int, _ max: Int) -> some View {
        VStack(spacing: 6) {
            HStack { Text(nome); Spacer(); Text("\(v) de \(max)") }
                .font(.footnote).foregroundStyle(Abertura.creme.opacity(0.8))
            GeometryReader { g in
                Capsule().fill(.white.opacity(0.12)).overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Abertura.ouro, Abertura.ouroClaro], startPoint: .leading, endPoint: .trailing))
                        .frame(width: cheio ? g.size.width * Double(v) / Double(max) : 0)
                }
            }.frame(height: 5)
        }
    }
}

// MARK: - Vitrine: o app como solução

private struct TelaVitrine: View {
    let indice: Int
    let perfil: Perfil?
    let seguir: () -> Void
    @State private var visivel = false

    private let textos: [(String, String, String)] = [
        ("Sua agenda, cheia de Deus", "Um versículo para cada compromisso.", "O app lê seu Calendário e, antes de cada momento, entrega a palavra certa."),
        ("Ouça a Palavra", "Deus falando com você, em voz alta.", "No carro, na cozinha ou antes de dormir. Toque no ícone de som."),
        ("Livro das Respostas", "Veja, com o tempo, como Deus agiu.", "Depois de cada compromisso, o app pergunta “Como foi?”. Sua resposta vira testemunho."),
        ("Na tela de início", "A Palavra sem nem abrir o app.", "Widgets com o próximo compromisso e o versículo do dia."),
    ]

    var body: some View {
        let t = textos[indice]
        VStack(alignment: .leading, spacing: 0) {
            Rotulo(t.0).padding(.top, 12)
            Text(t.1).font(.system(size: 31, weight: .semibold, design: .serif)).foregroundStyle(.white)
                .padding(.top, 8).fixedSize(horizontal: false, vertical: true)
            Text(t.2).font(.callout).foregroundStyle(Abertura.creme.opacity(0.8)).padding(.top, 8)
            palco.padding(.top, 22)
            Spacer(minLength: 10)
            HStack(spacing: 6) {
                ForEach(0..<4) { k in
                    Capsule().fill(k == indice ? Abertura.ouroClaro : .white.opacity(0.25))
                        .frame(width: k == indice ? 22 : 7, height: 7)
                }
            }.frame(maxWidth: .infinity).padding(.bottom, 14)
            BotaoOuro("Continuar", acao: seguir)
        }
        .padding(.horizontal, 22).padding(.bottom, 24)
        .onAppear { visivel = true }
    }

    @ViewBuilder private var palco: some View {
        switch indice {
        case 0:
            VStack(spacing: 10) {
                Evento(hora: "09:00", titulo: "Entrevista de emprego", verso: "Não temas, porque eu sou contigo.", ref: "Isaías 41:10", atraso: 0.2)
                Evento(hora: "14:30", titulo: "Consulta médica", verso: "Ele sara os quebrantados de coração.", ref: "Salmos 147:3", atraso: 0.5)
                Evento(hora: "19:30", titulo: "Culto", verso: "Alegrei-me quando me disseram: vamos à casa do Senhor.", ref: "Salmos 122:1", atraso: 0.8)
            }
        case 1:
            CartaoVoz(perfil: perfil)
        case 2:
            VStack(alignment: .leading, spacing: 8) {
                Text("TERÇA · 09:00").font(.caption.weight(.semibold)).tracking(1).foregroundStyle(Color(red: 0.61, green: 0.52, blue: 0.34))
                Text("Como foi a entrevista?").font(.headline).foregroundStyle(Color(white: 0.15))
                Text("“Fui aprovado! Senti paz o tempo todo.”").font(.system(size: 20, design: .serif)).italic()
                    .foregroundStyle(Color(red: 0.23, green: 0.29, blue: 0.38))
                Label("Oração respondida", systemImage: "hands.and.sparkles.fill").font(.caption.weight(.semibold))
                    .foregroundStyle(Color(red: 0.61, green: 0.52, blue: 0.34)).padding(.top, 6)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.98, green: 0.96, blue: 0.92), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 20, y: 12)
            .rotationEffect(.degrees(visivel ? -2 : -8))
            .offset(y: visivel ? 0 : 40).opacity(visivel ? 1 : 0)
            .animation(.spring(duration: 0.9, bounce: 0.3).delay(0.2), value: visivel)
        default:
            HStack(spacing: 12) {
                WidgetFalso(rotulo: "PRÓXIMO", grande: "15:00", linha: "Dentista", verso: "Tudo posso naquele que me fortalece.",
                            cores: [Color(red: 0.13, green: 0.22, blue: 0.35), Tema.marinho])
                WidgetFalso(rotulo: "VERSÍCULO DO DIA", grande: nil, linha: nil, verso: "O Senhor é o meu pastor.",
                            cores: [Color(red: 0.78, green: 0.60, blue: 0.27), Color(red: 0.54, green: 0.39, blue: 0.15)])
            }
            .scaleEffect(visivel ? 1 : 0.85).opacity(visivel ? 1 : 0)
            .animation(.spring(duration: 0.8, bounce: 0.35).delay(0.2), value: visivel)
        }
    }
}

private struct Evento: View {
    let hora: String, titulo: String, verso: String, ref: String, atraso: Double
    @State private var entrou = false
    @State private var abriu = false
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(hora).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(Color(red: 0.69, green: 0.54, blue: 0.23))
            VStack(alignment: .leading, spacing: 4) {
                Text(titulo).font(.subheadline.weight(.semibold)).foregroundStyle(Color(white: 0.1))
                if abriu {
                    Text("“\(verso)”").font(.system(size: 16, design: .serif)).italic()
                        .foregroundStyle(Color(red: 0.17, green: 0.23, blue: 0.32))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                Text(ref).font(.caption2).foregroundStyle(Color(red: 0.54, green: 0.48, blue: 0.35))
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
        .offset(x: entrou ? 0 : 40).opacity(entrou ? 1 : 0)
        .onAppear {
            withAnimation(.spring(duration: 0.7).delay(atraso)) { entrou = true }
            withAnimation(.easeOut(duration: 0.7).delay(atraso + 0.8)) { abriu = true }
        }
    }
}

private struct CartaoVoz: View {
    let perfil: Perfil?
    @ObservedObject private var voz = VozAbertura.shared
    /// O versículo gerado para o perfil da pessoa (o mesmo do resultado), lido pelo Alex.
    private var chave: String {
        let k = perfil?.precisa ?? ""
        return ["consolo", "forca", "sabedoria"].contains(k) ? k : "esperanca"
    }
    private var arquivo: String { perfil == nil ? "alex_salmo23" : "alex_verso_" + chave }
    private var texto: String { perfil?.versiculoDoPerfil.0 ?? "O Senhor é o meu pastor; nada me faltará." }
    private var referencia: String { perfil?.versiculoDoPerfil.1 ?? "Salmos 23:1" }
    var body: some View {
        let tocando = voz.falando == arquivo
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text("“\(texto)”").font(.system(size: 21, design: .serif)).italic().foregroundStyle(Abertura.creme)
                Spacer(minLength: 8)
                Button { tocando ? voz.parar() : voz.falar(arquivo, forcar: true) } label: {
                    Image(systemName: tocando ? "stop.circle.fill" : "speaker.wave.2.circle.fill")
                        .font(.title2).symbolRenderingMode(.hierarchical).foregroundStyle(Abertura.ouroClaro)
                        .symbolEffect(.variableColor.iterative, isActive: tocando)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tocando ? "Parar leitura" : "Ouvir versículo")
            }
            Text(referencia.uppercased()).font(.caption.weight(.semibold)).tracking(1).foregroundStyle(Abertura.ouroClaro)
            TimelineView(.animation(paused: !tocando)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                HStack(spacing: 5) {
                    ForEach(0..<22) { i in
                        let alvo = 10 + abs(sin(Double(i) * 0.7)) * 44
                        let h = tocando ? 10 + (alvo - 10) * (0.5 + 0.5 * sin(t * 6 + Double(i) * 0.5)) : 6
                        Capsule().fill(LinearGradient(colors: [Abertura.ouroClaro, Abertura.ouro], startPoint: .top, endPoint: .bottom))
                            .frame(width: 5, height: h)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 60)
            }
            Text(tocando ? "Tocando…" : "Toque no ícone de som para ouvir")
                .font(.footnote).foregroundStyle(Abertura.ouroClaro).frame(maxWidth: .infinity)
        }
        .padding(20)
        .background(.ultraThinMaterial.opacity(0.75), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Abertura.ouroClaro.opacity(0.35)))
        .onAppear { voz.falar(arquivo, depois: 0.9) }
        .onDisappear { voz.parar() }
    }
}

private struct WidgetFalso: View {
    let rotulo: String, grande: String?, linha: String?, verso: String, cores: [Color]
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(rotulo).font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(Abertura.ouroClaro)
            if let grande { Text(grande).font(.system(size: 26, weight: .bold).monospacedDigit()).foregroundStyle(.white) }
            if let linha { Text(linha).font(.footnote).foregroundStyle(.white) }
            Spacer(minLength: 4)
            Text("“\(verso)”").font(.system(size: 15, design: .serif)).italic().foregroundStyle(Abertura.creme)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aspectRatio(1, contentMode: .fit)
        .background(LinearGradient(colors: cores, startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 16, y: 10)
    }
}

// MARK: - Cena: céu, estrelas, sol, raios, montes, cruz e partículas de luz

struct CenaAmanhecer: View, Animatable {
    var luz: Double
    var animar = true
    var animatableData: Double { get { luz } set { luz = newValue } }

    private static func mistura(_ a: (Double, Double, Double), _ b: (Double, Double, Double), _ t: Double) -> Color {
        let r = a.0 + (b.0 - a.0) * t
        let g = a.1 + (b.1 - a.1) * t
        let b2 = a.2 + (b.2 - a.2) * t
        return Color(red: r, green: g, blue: b2)
    }

    private var ceu: LinearGradient {
        let c0 = Self.mistura((0.04, 0.08, 0.14), (0.36, 0.50, 0.69), luz)
        let c1 = Self.mistura((0.09, 0.15, 0.24), (0.92, 0.68, 0.44), luz)
        let c2 = Self.mistura((0.16, 0.21, 0.31), (0.98, 0.89, 0.68), luz)
        return LinearGradient(stops: [.init(color: c0, location: 0), .init(color: c1, location: 0.58), .init(color: c2, location: 0.78)],
                              startPoint: .top, endPoint: .bottom)
    }

    private var sol: some View {
        let a = Color(red: 1, green: 0.9, blue: 0.67).opacity(0.35 + luz * 0.6)
        let b = Color(red: 1, green: 0.78, blue: 0.47).opacity(luz * 0.35)
        return Circle().fill(RadialGradient(colors: [a, b, .clear], center: .center, startRadius: 0, endRadius: 260))
            .frame(width: 520, height: 520)
    }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            ZStack {
                ceu
                sol.position(x: w / 2, y: h * 0.62)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !animar)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    Canvas { ctx, size in desenhar(&ctx, size, t) }
                }
                .allowsHitTesting(false)
                Montes(luz: luz).frame(width: w, height: h * 0.46).position(x: w / 2, y: h * 0.77)
            }
        }
    }

    private func desenhar(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let centro = CGPoint(x: size.width / 2, y: size.height * 0.62)
        // Raios de luz girando devagar.
        var raios = ctx
        raios.opacity = 0.25 + luz * 0.75
        let giro = t / 90 * 2 * Double.pi
        let r = Double(max(size.width, size.height))
        let cor = Color(red: 1, green: 0.89, blue: 0.63).opacity(0.22)
        let shading = GraphicsContext.Shading.radialGradient(Gradient(colors: [cor, .clear]), center: centro, startRadius: 10, endRadius: r * 0.55)
        for k in 0..<24 {
            let a = giro + Double(k) * (2 * Double.pi / 24)
            var p = Path()
            p.move(to: centro)
            p.addLine(to: CGPoint(x: centro.x + cos(a) * r, y: centro.y + sin(a) * r))
            p.addLine(to: CGPoint(x: centro.x + cos(a + 0.07) * r, y: centro.y + sin(a + 0.07) * r))
            p.closeSubpath()
            raios.fill(p, with: shading)
        }
        // Estrelas (somem com o dia).
        let estrelas = max(0, 1 - luz * 1.4)
        if estrelas > 0 {
            var gs = Semente(1)
            for _ in 0..<60 {
                let x = gs.proximo() * size.width
                let y = gs.proximo() * size.height * 0.55
                let fase = gs.proximo() * 6
                let brilho = 0.5 + 0.5 * sin(t * 2 + fase)
                let a = (0.35 + 0.65 * brilho) * estrelas
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(.white.opacity(a)))
            }
        }
        // Partículas de luz subindo.
        var gp = Semente(7)
        for _ in 0..<26 {
            let x0 = gp.proximo() * size.width
            let periodo = 9 + gp.proximo() * 10
            let f = ((t + gp.proximo() * 18) / periodo).truncatingRemainder(dividingBy: 1)
            let deriva = (gp.proximo() - 0.5) * 60
            let tam = 2 + gp.proximo() * 3
            let y = size.height * (1.05 - f * 1.15)
            let a = f < 0.1 ? f * 9 : (1 - f) * 0.9
            let rect = CGRect(x: x0 + deriva * f, y: y, width: tam, height: tam)
            ctx.fill(Path(ellipseIn: rect.insetBy(dx: -tam, dy: -tam)), with: .color(Abertura.ouroClaro.opacity(a * 0.25)))
            ctx.fill(Path(ellipseIn: rect), with: .color(Abertura.ouroClaro.opacity(a)))
        }
    }
}

/// Gerador simples e fixo para estrelas e partículas sempre no mesmo lugar.
private struct Semente {
    var s: UInt64
    init(_ v: UInt64) { s = v &* 2_654_435_761 &+ 1 }
    mutating func proximo() -> Double {
        s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(s >> 33) / Double(1 << 31)
    }
}

private struct Escala {
    let sx: Double, sy: Double
    func callAsFunction(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
}

private struct Montes: View {
    let luz: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let sx = w / 390
            let sy = h / 390
            let pt = Escala(sx: sx, sy: sy)
            ZStack {
                Path { p in
                    p.move(to: pt(0, 210))
                    p.addCurve(to: pt(150, 160), control1: pt(60, 170), control2: pt(100, 190))
                    p.addCurve(to: pt(300, 175), control1: pt(200, 130), control2: pt(250, 150))
                    p.addCurve(to: pt(390, 180), control1: pt(340, 190), control2: pt(370, 165))
                    p.addLine(to: pt(390, 390)); p.addLine(to: pt(0, 390)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.31, blue: 0.45), Color(red: 0.13, green: 0.19, blue: 0.30)], startPoint: .top, endPoint: .bottom))
                .opacity(0.75)
                Path { p in
                    p.move(to: pt(0, 255))
                    p.addCurve(to: pt(175, 225), control1: pt(70, 220), control2: pt(120, 245))
                    p.addCurve(to: pt(330, 238), control1: pt(230, 205), control2: pt(280, 215))
                    p.addCurve(to: pt(390, 240), control1: pt(360, 250), control2: pt(380, 232))
                    p.addLine(to: pt(390, 390)); p.addLine(to: pt(0, 390)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.20, blue: 0.31), Color(red: 0.08, green: 0.12, blue: 0.2)], startPoint: .top, endPoint: .bottom))
                // Brilho e cruz no alto do monte.
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.91, blue: 0.69).opacity(0.5 + luz * 0.4), .clear],
                                             center: .center, startRadius: 0, endRadius: 70 * sx))
                    .frame(width: 140 * sx, height: 140 * sx).position(pt(195, 200))
                CruzLatina()
                    .fill(Color(red: 0.04, green: 0.07, blue: 0.13))
                    .overlay(CruzLatina().stroke(Color(red: 1, green: 0.89, blue: 0.63).opacity(0.55), lineWidth: 1))
                    .frame(width: 42 * sx, height: 98 * sy)
                    .position(pt(195, 199))
                Path { p in
                    p.move(to: pt(0, 300))
                    p.addCurve(to: pt(195, 248), control1: pt(60, 262), control2: pt(130, 250))
                    p.addCurve(to: pt(390, 290), control1: pt(260, 246), control2: pt(320, 262))
                    p.addLine(to: pt(390, 390)); p.addLine(to: pt(0, 390)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Color(red: 0.07, green: 0.11, blue: 0.18), Color(red: 0.03, green: 0.05, blue: 0.10)], startPoint: .top, endPoint: .bottom))
            }
        }
    }
}
