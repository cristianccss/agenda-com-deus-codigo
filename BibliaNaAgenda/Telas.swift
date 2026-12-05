import SwiftUI
import SwiftData
import EventKit
import UserNotifications

struct RaizView: View {
    @EnvironmentObject var agenda: AgendaStore
    @State private var mostrarLivro = false
    @State private var mostrarAjustes = false
    @State private var mostrarAssinatura = false
    @ObservedObject private var loja = Assinatura.shared
    @AppStorage("premiumTeste") private var premiumTeste = false
    @AppStorage("corDestaque") private var corDestaque = 0
    @State private var jornada = false
    @State private var mostrarTop = false

    var body: some View {
        Group {
            if agenda.acesso == .liberado {
                abas
                    .safeAreaInset(edge: .bottom) { if loja.emCortesia { FaixaTeste() } }
                    // Primeira entrada: teste "Sua jornada com Deus" calibra o tom (uma vez; depois fica em Ajustes).
                    .task {
                        guard Perfil.ler() == nil, !UserDefaults.standard.bool(forKey: "jornada.mostrada") else { return }
                        UserDefaults.standard.set(true, forKey: "jornada.mostrada")
                        try? await Task.sleep(for: .seconds(1.2))
                        jornada = true
                    }
                    .fullScreenCover(isPresented: $jornada) { JornadaView() }
            } else {
                BoasVindasView()
            }
        }
        .sheet(item: $agenda.pedirResposta) { ComoFoiView(pedido: $0) }
    }

    var abas: some View {
        envolver(DiaView().id(corDestaque), "Agenda")
            .sheet(isPresented: $mostrarLivro) { NavigationStack { LivroRespostasView() } }
            .task { if Capturar.livro { mostrarLivro = true } }
            .sheet(isPresented: $mostrarAjustes) { NavigationStack { AjustesView() } }
            .sheet(isPresented: $mostrarAssinatura) { AssinaturaView() }
            .sheet(isPresented: $mostrarTop) { TelaTopGospel() }
            .task { await loja.conferir() }
    }

    func envolver<V: View>(_ v: V, _ titulo: String) -> some View {
        NavigationStack {
            v.navigationTitle(titulo).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { mostrarAjustes = true; Metricas.usar("ajustes.abrir") } label: { Image(systemName: "gearshape") }
                            .accessibilityLabel("Ajustes")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { mostrarTop = true; Metricas.usar("top20.abrir") } label: { Image(systemName: "music.note") }
                            .accessibilityLabel("Top 20 gospel")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            if loja.ativo || (Assinatura.simulacaoPermitida && premiumTeste) { mostrarLivro = true } else { mostrarAssinatura = true }
                            Metricas.usar("livro.abrir")
                        } label: { Image(systemName: "book.closed.fill") }
                            .accessibilityLabel("Livro das Respostas")
                    }
                }
                .refreshable { await agenda.atualizar() }
        }
    }
}

// MARK: Boas-vindas

struct BoasVindasView: View {
    @EnvironmentObject var agenda: AgendaStore
    @Environment(\.colorScheme) var esquema

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "book.pages.fill")
                    .font(.system(size: 64)).foregroundStyle(Tema.ouro).padding(.top, 40)
                Text("Agenda com Deus").font(.largeTitle.bold()).fontDesign(.serif)
                Text("Antes de cada compromisso, uma palavra da Bíblia escolhida para aquele momento.")
                    .font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
                if let p = agenda.palavraDoDia() {
                    CartaoPalavra(titulo: "Palavra de hoje", hora: nil, palavra: p).padding(.top, 8)
                }
                Label("Sua agenda não sai do celular. Tudo acontece no seu iPhone.", systemImage: "lock.fill")
                    .font(.footnote).foregroundStyle(.secondary)
                if agenda.acesso == .negado {
                    Text("O acesso à agenda está desligado. Ligue em Ajustes > Agenda com Deus > Calendários > Acesso Total.")
                        .font(.callout).multilineTextAlignment(.center)
                    Button("Abrir Ajustes") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }.buttonStyle(.borderedProminent)
                } else {
                    Button { Task { await agenda.pedirAcesso() } } label: {
                        Text("Ler minha agenda").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                }
            }.padding(24)
        }
        .background(Tema.fundo(esquema).ignoresSafeArea())
    }
}

// MARK: Cartão da palavra (usado em várias abas)

struct CartaoPalavra: View {
    let titulo: String
    let hora: String?
    let palavra: Palavra
    var compacto = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: Tema.icone(do: palavra.tom)).foregroundStyle(Tema.cor(do: palavra.tom))
                Text(titulo).font(.headline).lineLimit(2)
                Spacer()
                if let hora { Text(hora).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
            }
            Text(palavra.frase).font(.title3.weight(.semibold))
            Text("“\(palavra.texto)”").font(.body).fontDesign(.serif).italic()
            Text(palavra.rotulo).font(.footnote.weight(.semibold)).foregroundStyle(Tema.ouro)
            if !compacto {
                Text(palavra.porque).font(.callout).foregroundStyle(.secondary)
                ShareLink(item: palavra.textoParaEnviar(convite: Convite.texto)) {
                    Label("Mandar para alguém", systemImage: "paperplane.fill")
                }.font(.callout.weight(.semibold))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Tema.ouro.opacity(0.35)))
        .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
    }
}

struct VazioView: View {
    @EnvironmentObject var agenda: AgendaStore
    var body: some View {
        VStack(spacing: 16) {
            Text("Nenhum compromisso nos próximos 7 dias.").font(.headline)
            Text("Coloque algo na agenda do iPhone e volte aqui. Enquanto isso, a palavra de hoje:")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            if let p = agenda.palavraDoDia() { CartaoPalavra(titulo: "Palavra de hoje", hora: nil, palavra: p) }
        }.padding()
    }
}

// MARK: 1. Agenda do dia (lista normal; toque abre a palavra)

struct DiaView: View {
    @EnvironmentObject var agenda: AgendaStore
    @Environment(\.colorScheme) var esquema
    @State private var diaEscolhido = Calendar.current.startOfDay(for: .now)
    @State private var aberto: String?
    @State private var novo = false
    @State private var mes = false
    @State private var editar: EKEvent?
    /// Ajuste "Abrir o app em": dia ou próximos 7 dias.
    @State private var seteDias = UserDefaults.standard.integer(forKey: "telaInicial") == 1

    @AppStorage("mostrarConcluidos") private var mostrarConcluidos = true
    var doDia: [Compromisso] { itens(diaEscolhido) }
    func itens(_ dia: Date) -> [Compromisso] {
        agenda.compromissos.filter { Calendar.current.isDate($0.inicio, inSameDayAs: dia)
            && (mostrarConcluidos || !agenda.concluidos.contains($0.id))
            && !($0.aniversario && Aniversario.ligado) }
    }
    func aniversarios(_ dia: Date) -> [Compromisso] {
        guard Aniversario.ligado else { return [] }
        return agenda.compromissos.filter { $0.aniversario && Calendar.current.isDate($0.inicio, inSameDayAs: dia) }
    }

    /// Lista de compromissos de um dia, no cartão branco.
    @ViewBuilder func cartao(_ lista: [Compromisso]) -> some View {
        VStack(spacing: 0) {
            ForEach(lista) { c in
                LinhaAgenda(c: c, aberto: aberto == c.id, feito: agenda.concluidos.contains(c.id),
                            tocar: { if aberto != c.id { Metricas.usar("palavra.abrir"); Gestos.somar(.leitura, unico: "abriu." + c.id) }; withAnimation(.snappy(duration: 0.3)) { aberto = (aberto == c.id) ? nil : c.id } },
                            editar: { editar = agenda.evento(de: c) })
                if c.id != lista.last?.id { Divider() }
            }
        }
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// Faixas do dia: data especial, campanhas e aniversários.
    @ViewBuilder func extrasDoDia(_ dia: Date) -> some View {
        if let d = DatasEspeciais.doDia(dia) { FaixaDataEspecial(data: d) }
        ForEach(Campanhas.doDia(dia), id: \.campanha.id) { FaixaCampanha(campanha: $0.campanha, dia: $0.dia) }
        ForEach(aniversarios(dia)) { CartaoAniversario(nome: Aniversario.nome($0.titulo)) }
    }

    var listaSeteDias: some View {
        let cal = Calendar.current
        return ForEach(0..<7, id: \.self) { i in
            let d = cal.date(byAdding: .day, value: i, to: diaEscolhido) ?? diaEscolhido
            let lista = itens(d)
            VStack(alignment: .leading, spacing: 8) {
                Button { diaEscolhido = d; withAnimation(.snappy) { seteDias = false } } label: {
                    HStack(spacing: 8) {
                        Text(cal.isDateInToday(d) ? "Hoje" : cal.isDateInTomorrow(d) ? "Amanhã" : d.formatted(.dateTime.weekday(.wide)).capitalized)
                            .font(.headline)
                        Text(d.formatted(.dateTime.day().month(.abbreviated))).font(.subheadline).foregroundStyle(.secondary)
                        if Culto.diaDeCulto(d) { CruzLatina().fill(Tema.ouro).frame(width: 9, height: 14) }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain).accessibilityHint("Abre o dia")
                extrasDoDia(d)
                if lista.isEmpty {
                    Text("Livre").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    cartao(lista)
                }
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Button { mes = true } label: { CabecalhoData(dia: diaEscolhido) }
                    .buttonStyle(.plain).accessibilityHint("Abre o mês")
                FaixaSemana(escolhido: $diaEscolhido)
                Picker("Ver", selection: $seteDias.animation(.snappy)) { Text("Dia").tag(false); Text("7 dias").tag(true) }
                    .pickerStyle(.segmented)
                if seteDias {
                    listaSeteDias
                } else {
                if let culto = doDia.first(where: { Culto.eh($0.titulo) }) {
                    Button { withAnimation(.snappy(duration: 0.3)) { aberto = culto.id } } label: {
                        FaixaCulto(dia: culto.inicio, linha: culto.diaInteiro ? culto.titulo : "\(culto.titulo) · \(culto.horaTexto)")
                    }.buttonStyle(.plain)
                } else if Culto.diaDeCulto(diaEscolhido) {
                    FaixaCulto(dia: diaEscolhido, linha: Culto.igreja.isEmpty ? "Dia de culto" : "Culto · \(Culto.igreja)")
                }
                extrasDoDia(diaEscolhido)
                if doDia.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nenhum compromisso neste dia.").font(.headline)
                        Button { withAnimation(.snappy) { novo = true } } label: { Label("Criar compromisso", systemImage: "plus.circle.fill") }
                            .font(.callout.weight(.semibold))
                        if let p = agenda.palavraDoDia() {
                            Divider()
                            LinhaAberta(palavra: p, titulo: "Palavra do dia")
                        }
                    }
                    .padding(16)
                    .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    cartao(doDia)
                }
                }
            }.padding()
        }
        .background(Tema.fundo(esquema).ignoresSafeArea())
        // Tarefas fixas embaixo; os compromissos rolam por trás delas.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .trailing, spacing: 10) {
                AvisoBarra()
                if !novo {
                    Button { withAnimation(.snappy) { novo = true } } label: {
                        CruzLatina().fill(Tema.ouro).frame(width: 18, height: 26)
                            .frame(width: 60, height: 60)
                            .background(Tema.marinho, in: Circle())
                            .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                    }
                    .accessibilityLabel("Novo compromisso")
                }
                QuadroTarefas(dia: diaEscolhido)
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.12), radius: 12, y: -2)
            }
            .padding(.horizontal).padding(.bottom, 0)
            .background(alignment: .bottom) {
                LinearGradient(colors: [Tema.fundo(esquema).opacity(0), Tema.fundo(esquema)], startPoint: .top, endPoint: .center)
                    .padding(.top, 70).ignoresSafeArea()
            }
        }
        .overlay(alignment: .bottom) {
            if novo {
                ZStack(alignment: .bottom) {
                    Color.black.opacity(0.15).ignoresSafeArea().onTapGesture { withAnimation(.snappy) { novo = false } }
                    BarraRapida(aberta: $novo, diaBase: diaEscolhido)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .sheet(isPresented: $mes) {
            NavigationStack {
                DatePicker("Dia", selection: $diaEscolhido, displayedComponents: .date)
                    .datePickerStyle(.graphical).tint(Tema.ouro).padding()
                    .environment(\.calendar, { var c = Calendar.current; c.firstWeekday = UserDefaults.standard.object(forKey: "inicioSemana") as? Int ?? 1; return c }())
                    .navigationTitle("Escolha o dia").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Pronto") { mes = false } } }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $editar) { EditorDoCalendario(evento: $0, loja: agenda.loja) }
        .onChange(of: diaEscolhido) { _, d in diaEscolhido = Calendar.current.startOfDay(for: d); mes = false }
        .onAppear { if aberto == nil { aberto = agenda.proximo?.id } }
        .onChange(of: agenda.abrirID) { _, id in
            guard let id, let c = agenda.compromissos.first(where: { $0.id == id }) else { return }
            diaEscolhido = Calendar.current.startOfDay(for: c.inicio); aberto = id; agenda.abrirID = nil
        }
    }
}

extension EKEvent: @retroactive Identifiable { public var id: String { eventIdentifier ?? UUID().uuidString } }

/// Barra de aviso no pé da tela ("Adiado para…", "Compromisso apagado · Desfazer").
struct AvisoBarra: View {
    @EnvironmentObject var agenda: AgendaStore
    @EnvironmentObject var tarefas: TarefasStore
    var body: some View {
        Group {
            if tarefas.apagada != nil {
                HStack {
                    Text("Tarefa apagada").font(.callout)
                    Spacer()
                    Button("Desfazer") { tarefas.desfazerApagar() }.font(.callout.bold()).foregroundStyle(Tema.ouro)
                }
                .task { try? await Task.sleep(for: .seconds(6)); tarefas.apagada = nil }
            } else if agenda.desfazer != nil {
                HStack {
                    Text("Compromisso apagado").font(.callout)
                    Spacer()
                    Button("Desfazer") { agenda.desfazerApagar() }.font(.callout.bold()).foregroundStyle(Tema.ouro)
                }
                .task { try? await Task.sleep(for: .seconds(7)); agenda.desfazer = nil }
            } else if let a = agenda.aviso {
                Text(a).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                    .task(id: a) { try? await Task.sleep(for: .seconds(3)); agenda.aviso = nil }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .foregroundStyle(.white)
        .background(agenda.desfazer != nil || agenda.aviso != nil || tarefas.apagada != nil ? Tema.marinho : .clear, in: Capsule())
        .padding(.horizontal, 16)
        .animation(.snappy, value: agenda.aviso)
    }
}

/// Data grande no estilo do ícone: "SÁB." dourado e o número.
struct CabecalhoData: View {
    let dia: Date
    @Environment(\.colorScheme) private var esquema
    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                // Frase forte do dia, ao lado da data (muda todo dia).
                Text(FraseDoDia.doDia(dia))
                    .font(.system(size: 21, weight: .bold, design: .serif))
                    .foregroundStyle(esquema == .dark ? Tema.ouro : Tema.marinho)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Text((Calendar.current.isDateInToday(dia) ? "Hoje · " : "") + dia.formatted(.dateTime.day().month(.wide)))
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }.font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 0) {
                Text(dia.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(Tema.ouro)
                Text(dia.formatted(.dateTime.day()))
                    .font(.system(size: 44, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
            .frame(width: 84, height: 84)
            .background(LinearGradient(colors: [Tema.marinhoClaro, Tema.marinho], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct FaixaSemana: View {
    @EnvironmentObject var agenda: AgendaStore
    @Binding var escolhido: Date
    var dias: [Date] {
        var cal = Calendar.current
        cal.firstWeekday = UserDefaults.standard.object(forKey: "inicioSemana") as? Int ?? 1
        let hoje = cal.startOfDay(for: .now)
        // Começa hoje; se o dia escolhido estiver fora, começa na semana dele.
        let inicio = (escolhido >= hoje && escolhido < (cal.date(byAdding: .day, value: 7, to: hoje) ?? hoje.addingTimeInterval(7 * 86400)))
            ? hoje : (cal.dateInterval(of: .weekOfYear, for: escolhido)?.start ?? escolhido)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: inicio) }
    }
    var body: some View {
        HStack(spacing: 6) {
            ForEach(dias, id: \.self) { d in
                let sel = Calendar.current.isDate(d, inSameDayAs: escolhido)
                Button { escolhido = d } label: {
                    VStack(spacing: 2) {
                        Text(d.formatted(.dateTime.weekday(.narrow))).font(.caption2.bold())
                        Text(d.formatted(.dateTime.day())).font(.callout.weight(.semibold))
                        CruzLatina().fill(Tema.ouro).frame(width: 5, height: 8)
                            .opacity(temCulto(d) ? 1 : 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(sel ? Color.white : .primary)
                    .background(sel ? Tema.marinho : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }.buttonStyle(.plain)
            }
        }
    }
    private func temCulto(_ d: Date) -> Bool {
        Culto.diaDeCulto(d) || agenda.compromissos.contains { Calendar.current.isDate($0.inicio, inSameDayAs: d) && Culto.eh($0.titulo) }
    }
}

struct LinhaAgenda: View {
    @AppStorage("botoesCompactos") private var compactos = true
    @EnvironmentObject var agenda: AgendaStore
    let c: Compromisso
    let aberto: Bool
    let feito: Bool
    let tocar: () -> Void
    let editar: () -> Void
    var acesa: Bool { agenda.velasAcesas.contains(c.id) }
    var culto: Bool { Culto.eh(c.titulo) }
    @AppStorage("mostrarFim") private var mostrarFim = true
    @AppStorage("mostrarVela") private var mostrarVela = true
    @AppStorage("compacto") private var compacto = false
    @AppStorage("mostrarFrase") private var mostrarFrase = true
    @State private var mudarDia = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: tocar) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(c.diaInteiro ? "dia" : c.inicio.formatted(date: .omitted, time: .shortened))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                        if !c.diaInteiro && mostrarFim {
                            Text(c.fim.formatted(date: .omitted, time: .shortened))
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }.frame(width: 44, alignment: .trailing)
                    RoundedRectangle(cornerRadius: 2).fill(culto ? Tema.ouro : c.cor).frame(width: culto ? 6 : 4)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.titulo).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                            .strikethrough(feito).foregroundStyle(feito ? .secondary : .primary)
                        // Subtítulo dourado fino = título da palavra (não repete embaixo).
                        if culto {
                            Label(Culto.selo(c.id), systemImage: "building.columns.fill")
                                .font(.caption.weight(.bold)).foregroundStyle(Tema.ouro)
                            if let i = IgrejaLocal.atual {
                                Label(i.endereco.isEmpty ? i.nome : i.endereco, systemImage: "mappin")
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        } else if mostrarFrase {
                            Label(c.palavra.frase, systemImage: "sparkles")
                                .font(.caption.weight(.medium)).foregroundStyle(Tema.ouro)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                    // Vela do lado direito.
                    if mostrarVela { Button {
                        withAnimation(.spring(duration: 0.6)) {
                            if acesa { agenda.velasAcesas.remove(c.id) } else { agenda.velasAcesas.insert(c.id); Metricas.usar("vela.acender") }
                        }
                    } label: { VelaPequena(acesa: acesa) }
                    .buttonStyle(.plain)
                    .padding(.top, -12) }

                }
                .padding(.vertical, compacto ? 6 : 12).padding(.leading, 6).padding(.trailing, 8)
                .background(culto ? LinearGradient(colors: [Tema.ouro.opacity(0.20), Tema.ouro.opacity(0.04)],
                                                   startPoint: .leading, endPoint: .trailing)
                                  : LinearGradient(colors: [c.cor.opacity(0.13), c.cor.opacity(0.03)],
                                                   startPoint: .leading, endPoint: .trailing))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(aberto ? "Fecha a palavra" : "Revela a palavra deste compromisso")
            .contentShape(.contextMenuPreview, Rectangle())
            .contextMenu { acoes }
            .deslizar(
                esquerda: [AcaoDeslizar(titulo: "Editar", icone: "pencil", cor: Tema.marinho) { editar() },
                           AcaoDeslizar(titulo: "Mudar dia", icone: "calendar", cor: Tema.marinhoClaro) { mudarDia = true }],
                direita: [AcaoDeslizar(titulo: "Adiar 1h", icone: "clock.arrow.circlepath", cor: Tema.ouro) { agenda.adiar(c, segundos: 3600) },
                          AcaoDeslizar(titulo: "Excluir", icone: "trash", cor: Color(red: 0.75, green: 0.28, blue: 0.25)) { agenda.apagar(c) }])
            .sheet(isPresented: $mudarDia) { MudarDiaView(titulo: c.titulo, atual: c.inicio) { agenda.mover(c, para: $0) } }

            if acesa {
                // Mensagem extra que a vela libera: uma oração curta para este compromisso.
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "flame.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Oração").font(.caption.bold()).foregroundStyle(Tema.ouro)
                        Text(Cerebro.compartilhado.oracao(categoriaID: c.palavra.categoriaID, semente: c.id))
                            .font(.callout).fontDesign(.serif).italic()
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.leading, 62).padding(.trailing, 14).padding(.bottom, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if aberto {
                VStack(alignment: .leading, spacing: 14) {
                    LinhaAberta(palavra: c.palavra, titulo: nil, mostrarFrase: culto, mostrarEnviar: !compactos, convite: Convite.para(culto: culto))
                    if culto, let i = IgrejaLocal.atual {
                        HStack(spacing: 14) {
                            Button { i.comoChegar() } label: { Label("Como chegar", systemImage: "car.fill") }
                            ShareLink(item: i.convite) { Label("Chamar um irmão", systemImage: "person.2.wave.2.fill") }
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(Tema.ouro).buttonStyle(.plain)
                    }
                    Button { withAnimation(.snappy) { agenda.outraPalavra(c) } } label: {
                        Label("Outra palavra", systemImage: "arrow.triangle.2.circlepath")
                            .font(.footnote.weight(.semibold)).foregroundStyle(Tema.ouro)
                    }.buttonStyle(.plain)
                    HStack(spacing: compactos ? 6 : 8) {
                        if compactos {
                            ShareLink(item: c.palavra.textoParaEnviar(convite: Convite.para(culto: culto))) {
                                BotaoAcao(icone: "paperplane.fill", texto: "Mandar", compacto: true)
                            }
                            .simultaneousGesture(TapGesture().onEnded { Gosto.registrar(.mandou, c.palavra) })
                        }
                        Menu { acoesAdiar } label: { BotaoAcao(icone: "clock.arrow.circlepath", texto: "Adiar", compacto: compactos) }
                        Button(action: editar) { BotaoAcao(icone: "pencil", texto: "Editar", compacto: compactos) }
                        Button { agenda.alternarConcluido(c) } label: {
                            BotaoAcao(icone: feito ? "arrow.uturn.backward" : (culto ? "hand.raised.fill" : "checkmark"),
                                      texto: feito ? "Reabrir" : (culto ? "Eu fui" : "Concluir"), compacto: compactos)
                        }
                        Button(role: .destructive) { agenda.apagar(c) } label: { BotaoAcao(icone: "trash", texto: "Apagar", compacto: compactos) }
                    }.buttonStyle(.plain)
                }
                .padding(.leading, 62).padding(.trailing, 14).padding(.bottom, 14)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipped()
    }

    @ViewBuilder var acoesAdiar: some View {
        Button("15 minutos") { agenda.adiar(c, segundos: 15 * 60) }
        Button("1 hora") { agenda.adiar(c, segundos: 3600) }
        Button("Amanhã, mesmo horário") { agenda.adiar(c, segundos: 86_400) }
        Button("Próxima semana") { agenda.adiar(c, segundos: 7 * 86_400) }
    }
    @ViewBuilder var acoes: some View {
        Menu("Adiar") { acoesAdiar }
        Button("Editar", systemImage: "pencil", action: editar)
        Button(feito ? "Reabrir" : "Concluir", systemImage: "checkmark") { agenda.alternarConcluido(c) }
        Button("Apagar", systemImage: "trash", role: .destructive) { agenda.apagar(c) }
    }
}

struct BotaoAcao: View {
    let icone: String
    let texto: String
    /// Ajuste "Botões compactos": ícone menor e botão mais baixo; o nome aparece sempre embaixo.
    var compacto = false
    @Environment(\.colorScheme) private var esquema
    var body: some View {
        VStack(spacing: compacto ? 2 : 4) {
            Image(systemName: icone).font(compacto ? .callout.weight(.semibold) : .body.weight(.semibold))
            Text(texto).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)   // nome sempre visível
        }
        .frame(maxWidth: .infinity, minHeight: compacto ? 46 : 52)
        .accessibilityElement(children: .ignore).accessibilityLabel(texto)
        // No escuro o azul-marinho some no fundo preto: usa o dourado (cor de destaque).
        .foregroundStyle(esquema == .dark ? Tema.ouro : Tema.marinho)
        .background(Tema.ouro.opacity(esquema == .dark ? 0.22 : 0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// O que aparece ao desenrolar: frase, versículo, referência, por que ler agora e o botão de mandar.
struct LinhaAberta: View {
    let palavra: Palavra
    let titulo: String?
    var mostrarFrase = true
    var mostrarEnviar = true
    var convite = Convite.texto
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let titulo { Text(titulo).font(.caption.bold()).foregroundStyle(Tema.ouro) }
            if mostrarFrase { Text(palavra.frase).font(.headline) }
            VersiculoComSom(texto: palavra.texto, referencia: palavra.rotulo, mensagem: palavra.porque)
            Button { trecho = BibliaCompleta.compartilhada.trecho(de: palavra.referencia); Gosto.registrar(.leuMais, palavra) } label: {
                Label("\(palavra.rotulo) · ler trecho maior", systemImage: "book.pages")
                    .font(.footnote.weight(.bold)).foregroundStyle(Tema.ouro)
            }.buttonStyle(.plain)
            Text(palavra.porque).font(.callout).foregroundStyle(.secondary)
            if mostrarEnviar {
                ShareLink(item: palavra.textoParaEnviar(convite: convite)) {
                    Label("Mandar para alguém", systemImage: "paperplane.fill").font(.callout.weight(.semibold))
                }
                .simultaneousGesture(TapGesture().onEnded { Gosto.registrar(.mandou, palavra) })
            }
        }
        .sheet(item: $trecho) { TrechoView(trecho: $0) }
    }
    @State private var trecho: Trecho?
}

struct TrechoView: View {
    let trecho: Trecho
    @Environment(\.dismiss) private var fechar
    @Environment(\.colorScheme) private var esquema
    var body: some View {
        NavigationStack {
            ScrollViewReader { leitor in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(trecho.versos) { v in
                            (Text("\(v.id) ").font(.caption.bold()).foregroundStyle(Tema.ouro)
                             + Text(v.texto).font(.body).fontDesign(.serif))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(v.destaque ? Tema.ouro.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 10))
                                .id(v.id)
                        }
                        Text(Cerebro.compartilhado.credito).font(.caption2).foregroundStyle(.secondary).padding(.top, 12)
                    }.padding()
                }
                .onAppear { if let v = trecho.versos.first(where: \.destaque) { leitor.scrollTo(v.id, anchor: .center) } }
            }
            .background(Tema.fundo(esquema).ignoresSafeArea())
            .navigationTitle(trecho.titulo).navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .top) { FaixaPreparandoVoz().padding(.top, 4) }
            .toolbar {
                // Lê o trecho inteiro em voz alta (ícone de som no canto esquerdo).
                ToolbarItem(placement: .topBarLeading) {
                    BotaoOuvirTrecho(texto: trecho.titulo.replacingOccurrences(of: ":", with: ", versículos ") + ". "
                                     + trecho.versos.map(\.texto).joined(separator: " "))
                }
                ToolbarItem(placement: .topBarLeading) { MenuVozes() }
                ToolbarItem(placement: .confirmationAction) { Button("Fechar") { fechar() } }
            }
            .onDisappear { Falador.shared.parar(); VozNatural.shared.parar() }
        }
    }
}

/// Ícone de som no canto esquerdo do trecho maior: toca para ouvir, toca de novo para parar.
struct BotaoOuvirTrecho: View {
    let texto: String
    @ObservedObject private var falador = Falador.shared
    @ObservedObject private var natural = VozNatural.shared
    var body: some View {
        let tocando = falador.falando == texto || natural.falando == texto
        Button { falador.alternar(texto) } label: {
            Image(systemName: tocando ? "stop.fill" : "speaker.wave.2.fill")
                .foregroundStyle(Tema.ouro)
                .symbolEffect(.variableColor.iterative, isActive: tocando)
        }
        .accessibilityLabel(tocando ? "Parar a leitura" : "Ouvir este trecho")
    }
}

func diaHora(_ c: Compromisso) -> String {
    let cal = Calendar.current
    if cal.isDateInToday(c.inicio) { return c.horaTexto }
    if cal.isDateInTomorrow(c.inicio) { return "Amanhã \(c.horaTexto)" }
    return c.inicio.formatted(.dateTime.weekday(.abbreviated)) + " " + c.horaTexto
}

func diasAgrupados(_ lista: [Compromisso]) -> [(String, [Compromisso])] {
    let cal = Calendar.current
    var ordem: [String] = []
    var grupos: [String: [Compromisso]] = [:]
    for c in lista {
        let nome: String
        if cal.isDateInToday(c.inicio) { nome = "HOJE" }
        else if cal.isDateInTomorrow(c.inicio) { nome = "AMANHÃ" }
        else { nome = c.inicio.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased() }
        if grupos[nome] == nil { ordem.append(nome) }
        grupos[nome, default: []].append(c)
    }
    return ordem.map { ($0, grupos[$0]!) }
}

// MARK: Livro das Respostas

struct LinhaDoTempoView: View {
    @Query(sort: \Resposta.criadaEm, order: .reverse) private var respostas: [Resposta]
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var fechar
    @AppStorage("premiumTeste") private var premium = false

    var body: some View {
        List {
            if respostas.isEmpty {
                ContentUnavailableView("Ainda vazio", systemImage: "book.closed",
                                       description: Text("Depois de cada compromisso, o app pergunta “Como foi?”. Suas respostas ficam aqui."))
            }
            ForEach(respostas) { r in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(r.titulo).font(.headline)
                        Spacer()
                        Button { r.oracaoAtendida.toggle(); try? ctx.save() } label: {
                            Image(systemName: r.oracaoAtendida ? "checkmark.seal.fill" : "seal")
                                .foregroundStyle(r.oracaoAtendida ? Tema.ouro : .secondary)
                        }.buttonStyle(.plain).accessibilityLabel(r.oracaoAtendida ? "Oração atendida" : "Marcar como oração atendida")
                    }
                    Text(r.dataCompromisso.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    Text(r.resposta)
                    Text("\(r.rotulo): “\(r.texto)”").font(.caption).italic().foregroundStyle(.secondary).lineLimit(3)
                }
            }
            .onDelete { idx in idx.map { respostas[$0] }.forEach(ctx.delete); try? ctx.save() }
        }
        .navigationTitle("Como foi?")
    }
}

struct ComoFoiView: View {
    let pedido: PedidoResposta
    @State private var texto = ""
    @Environment(\.dismiss) private var fechar

    var body: some View {
        NavigationStack {
            Form {
                Section(pedido.titulo) {
                    Text("“\(pedido.texto)” — \(pedido.rotulo)").font(.callout).italic()
                }
                Section("Como foi?") {
                    TextField("Conte em poucas palavras", text: $texto, axis: .vertical).lineLimit(3...8)
                }
            }
            .navigationTitle("Como foi?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Depois") { fechar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { LivroRespostas.guardar(pedido, resposta: texto); fechar() }
                        .disabled(texto.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: Ajustes

struct AjustesView: View {
    @EnvironmentObject var agenda: AgendaStore
    @Environment(\.dismiss) private var fechar
    @State private var perguntar: Compromisso?
    @AppStorage("calendarioPadrao") private var padrao = ""
    @AppStorage("lembretePadrao") private var lembretePadrao = 15
    @AppStorage("duracaoPadrao") private var duracaoPadrao = 60
    @AppStorage("inicioSemana") private var inicioSemana = 1
    @AppStorage("mostrarDiaTodo") private var mostrarDiaTodo = true
    @AppStorage("minutosPalavra") private var minutosPalavra = 30
    @AppStorage("perguntarComoFoi") private var perguntarComoFoi = true
    @AppStorage("tema") private var tema = 0
    @AppStorage("mostrarFim") private var mostrarFim = true
    @AppStorage("mostrarVela") private var mostrarVela = true
    @AppStorage("mostrarConcluidos") private var mostrarConcluidos = true
    @AppStorage("silencioLigado") private var silencioLigado = false
    @AppStorage("silencioInicio") private var silencioInicio = 22
    @AppStorage("silencioFim") private var silencioFim = 7
    @AppStorage("resumoManha") private var resumoManha = true
    @AppStorage("resumoHora") private var resumoHora = 7
    @AppStorage("meuNome") private var nome = ""
    @AppStorage("avisoNaHora") private var avisoNaHora = false
    @AppStorage("somLigado") private var somLigado = true
    @AppStorage("badgeModo") private var badgeModo = 1
    @AppStorage("minhaIgreja") private var igreja = ""
    @AppStorage("diasCulto") private var diasCultoTexto = ""
    @AppStorage("oracaoLigada") private var oracaoLigada = false
    @AppStorage("oracaoHora") private var oracaoHora = 21
    @AppStorage("premiumTeste") private var premiumTeste = false
    @AppStorage("cultosNoCalendarioIgreja") private var cultosNoCalIgreja = true
    @AppStorage("datasCristas") private var datasCristas = true
    @AppStorage("aniversarios") private var aniversarios = true
    @AppStorage("telaInicial") private var telaInicial = 0
    @AppStorage("botoesCompactos") private var botoesCompactos = true
    @State private var adm = false
    @State private var jornada = false
    static let versaoApp: String = {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "1.0") (\(i?["CFBundleVersion"] as? String ?? "-"))"
    }()
    @AppStorage("dizimoLigado") private var dizimoLigado = false
    @AppStorage("dizimoDia") private var dizimoDia = 5
    @AppStorage("resumoNoite") private var resumoNoite = true
    @AppStorage("noiteHora") private var noiteHora = 21
    @AppStorage("esconderTitulo") private var esconderTitulo = false
    @State private var avisosNegados = false
    @ObservedObject private var loja = Assinatura.shared
    @State private var mostrarAssinatura = false
    private var premium: Bool { loja.ativo || (Assinatura.simulacaoPermitida && premiumTeste) }
    /// Liga só para quem comprou o Premium; para os outros, abre a tela de compra.
    private func premiumLiga(_ b: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { b.wrappedValue && premium }, set: { v in if premium { b.wrappedValue = v } else if v { mostrarAssinatura = true } })
    }
    private var diasCulto: Set<Int> { Set(diasCultoTexto.split(separator: ",").compactMap { Int($0) }) }

    @ViewBuilder private var secaoIgreja: some View {
        Section {
            TextField("Seu nome", text: $nome)
            LinhaIgrejaMapa(igreja: $igreja)
            VStack(alignment: .leading, spacing: 8) {
                Text("Dias de culto").font(.subheadline)
                HStack(spacing: 6) {
                    ForEach(Array(zip(1...7, ["D", "S", "T", "Q", "Q", "S", "S"])), id: \.0) { d, letra in
                        let on = diasCulto.contains(d)
                        Button {
                            var x = diasCulto; if on { x.remove(d) } else { x.insert(d) }
                            diasCultoTexto = x.sorted().map(String.init).joined(separator: ",")
                        } label: {
                            Text(letra).font(.callout.bold()).frame(width: 36, height: 36)
                                .foregroundStyle(on ? Tema.marinho : .secondary)
                                .background(on ? Tema.ouro : Color.primary.opacity(0.06), in: Circle())
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(.vertical, 4)
            ForEach(diasCulto.sorted(), id: \.self) { d in
                DatePicker("Culto de \(Calendar.current.weekdaySymbols[d - 1])",
                           selection: Binding(get: {
                               let (h, m) = Culto.horario(d)
                               return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: .now) ?? .now
                           }, set: { nova in
                               let c = Calendar.current.dateComponents([.hour, .minute], from: nova)
                               Culto.definirHorario(d, c.hour ?? 19, c.minute ?? 0)
                           }), displayedComponents: .hourAndMinute)
            }
            if !diasCulto.isEmpty {
                Button { _ = agenda.criarCultosSemanais() } label: { Label("Pôr os cultos na minha agenda", systemImage: "calendar.badge.plus") }
            }
            Toggle("Cultos e escalas no calendário “Igreja”", isOn: $cultosNoCalIgreja)
            NavigationLink { EscalaView() } label: { Label("Minha escala de ministério", systemImage: "person.2.fill") }
            NavigationLink { CampanhasView() } label: { Label("Jejuns e campanhas", systemImage: "flame.fill") }
        } header: { Text("Você e sua igreja") } footer: {
            Text("Nos dias de culto a agenda ganha destaque dourado com o horário. O botão cria um compromisso semanal para cada culto, com aviso 1 hora antes, num calendário “Igreja” só dele.")
        }
        Section {
            Toggle(premium ? "Momento de oração diário" : "Momento de oração diário 🔒", isOn: premiumLiga($oracaoLigada))
            if oracaoLigada && premium {
                Picker("Horário", selection: $oracaoHora) { ForEach([6, 7, 8, 12, 18, 20, 21, 22], id: \.self) { Text("\($0)h").tag($0) } }
            }
        } header: { Text("Oração") } footer: {
            Text("Um convite para orar, com os nomes do caderno “Estou orando por” e os pedidos da família.")
        }
        .onChange(of: oracaoLigada) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: oracaoHora) { _, _ in Task { await agenda.atualizar() } }
    }

    @ViewBuilder private var secaoCalendario: some View {
        Section("Calendário") {
            NavigationLink("Calendários visíveis") { CalendariosView() }
            Picker("Calendário padrão", selection: $padrao) {
                ForEach(agenda.calendariosGravaveis, id: \.calendarIdentifier) { c in
                    Label { Text(c.title) } icon: { Tema.bolinha(Tema.corDoCalendario(c.cgColor)) }
                        .tag(c.calendarIdentifier)
                }
            }
            Picker("Abrir o app em", selection: $telaInicial) { Text("Dia").tag(0); Text("Próximos 7 dias").tag(1) }
            Toggle("Botões compactos no compromisso", isOn: $botoesCompactos)
            Toggle("Feriados e datas cristãs", isOn: $datasCristas)
            Toggle("Aniversários com bênção", isOn: $aniversarios)
            Picker("Lembrete padrão", selection: $lembretePadrao) {
                Text("Nenhum").tag(-1); Text("Na hora").tag(0); Text("5 min antes").tag(5); Text("15 min antes").tag(15)
                Text("30 min antes").tag(30); Text("1 h antes").tag(60); Text("1 dia antes").tag(1440)
            }
            Picker("Duração padrão", selection: $duracaoPadrao) {
                Text("15 min").tag(15); Text("30 min").tag(30); Text("1 hora").tag(60); Text("1h30").tag(90); Text("2 horas").tag(120)
            }
            Picker("Semana começa", selection: $inicioSemana) { Text("Domingo").tag(1); Text("Segunda").tag(2) }
            Toggle("Mostrar compromissos de dia inteiro", isOn: $mostrarDiaTodo)
                .onChange(of: mostrarDiaTodo) { _, _ in Task { await agenda.atualizar() } }
        }
    }

    @ViewBuilder private var secaoAlertas: some View {
        Section {
            Picker("Palavra antes do compromisso", selection: $minutosPalavra) {
                Text("10 min antes").tag(10); Text("15 min antes").tag(15); Text("30 min antes").tag(30)
                Text("1 h antes").tag(60); Text("2 h antes").tag(120)
            }
            .onChange(of: minutosPalavra) { _, _ in Task { await agenda.atualizar() } }
            Toggle("Avisar na hora que começa", isOn: $avisoNaHora)
            Toggle("Perguntar “Como foi?” depois", isOn: $perguntarComoFoi)
                .onChange(of: perguntarComoFoi) { _, _ in Task { await agenda.atualizar() } }
            Toggle(premium ? "Resumo da manhã" : "Resumo da manhã 🔒", isOn: premiumLiga($resumoManha))
            if resumoManha && premium {
                Picker("Horário do resumo", selection: $resumoHora) { ForEach(5..<11) { Text("\($0)h").tag($0) } }
            }
            if avisosNegados {
                Button {
                    if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
                } label: {
                    Label("Os avisos estão desligados no iPhone. Toque para ligar.", systemImage: "bell.slash.fill")
                        .foregroundStyle(.red)
                }
            }
            Toggle("Esconder o nome nos avisos", isOn: $esconderTitulo)
                .onChange(of: esconderTitulo) { _, _ in Task { await agenda.atualizar() } }
            Toggle("Resumo da noite", isOn: $resumoNoite)
            if resumoNoite {
                Picker("Horário da noite", selection: $noiteHora) { ForEach(19..<24) { Text("\($0)h").tag($0) } }
            }
            Toggle("Horário de silêncio", isOn: $silencioLigado)
            if silencioLigado {
                Picker("Silêncio a partir de", selection: $silencioInicio) { ForEach(19..<24) { Text("\($0)h").tag($0) } }
                Picker("Até", selection: $silencioFim) { ForEach(5..<10) { Text("\($0)h").tag($0) } }
            }
            Toggle("Som nos avisos", isOn: $somLigado)
            Picker("Número no ícone", selection: $badgeModo) {
                Text("Desligado").tag(0); Text("Compromissos que faltam hoje").tag(1)
                Text("Tarefas pendentes").tag(2); Text("Compromissos + tarefas").tag(3)
            }
            Button("Ajustes de notificação do iPhone") {
                if let u = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(u) }
            }
        } header: { Text("Alertas") } footer: {
            Text("A palavra chega antes de cada compromisso. O resumo chega de manhã com o dia e a frase forte; o da noite, com o que tem amanhã. No silêncio, nenhum aviso toca.")
        }
        .onChange(of: avisoNaHora) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: somLigado) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: badgeModo) { _, _ in Icone.atualizar() }
        .onChange(of: resumoManha) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: resumoHora) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: resumoNoite) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: noiteHora) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: silencioLigado) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: silencioInicio) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: silencioFim) { _, _ in Task { await agenda.atualizar() } }
        Section {
            Toggle("Lembrete do dízimo e da oferta", isOn: $dizimoLigado)
            if dizimoLigado {
                Picker("Dia do mês (dia do salário)", selection: $dizimoDia) { ForEach(1...28, id: \.self) { Text("Dia \($0)").tag($0) } }
            }
        } header: { Text("Dízimo e oferta") } footer: {
            Text("Todo mês, às 9h do dia escolhido, um versículo de gratidão para honrar a Deus com seus bens.")
        }
        .onChange(of: dizimoLigado) { _, _ in Task { await agenda.atualizar() } }
        .onChange(of: dizimoDia) { _, _ in Task { await agenda.atualizar() } }
    }

    var body: some View {
        Form {
            Section {
                if loja.comprado {
                    Label("Liberado para sempre. Que Deus abençoe seu dia.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Tema.ouro)
                } else if premium && !loja.emTeste {
                    Label("Liberado no modo de teste (ADM)", systemImage: "checkmark.seal.fill").foregroundStyle(Tema.ouro)
                } else {
                    Button { mostrarAssinatura = true } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Liberar para sempre").font(.headline).foregroundStyle(Tema.ouro)
                            Text(loja.emTeste ? "Teste grátis: \(loja.diasRestantes == 1 ? "último dia" : "faltam \(loja.diasRestantes) dias"). Depois, R$ 4,90 uma vez só."
                                              : "R$ 4,90 uma vez só. Sem assinatura.").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Restaurar compras") { Task { await loja.restaurar() } }
                Button("Ver apresentação do app") { UserDefaults.standard.set(false, forKey: "abertura.v2.vista") }
            } header: { Text("Premium") }
            SecaoVozNatural()
            secaoIgreja
            secaoCalendario
            secaoAlertas
            SecaoAparencia()
            if Nuvem.disponivelNoBuild { SecaoNuvem() }
            Section {
                ShareLink(item: Convite.texto) { Label("Indicar o app", systemImage: "square.and.arrow.up") }
            } footer: {
                // Versão (ADM escondido: 5 toques) e, embaixo, o crédito da Bíblia Livre.
                VStack(spacing: 6) {
                    Text("Agenda com Deus · versão \(Self.versaoApp)")
                        .font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 5) { adm = true }
                    Text(Cerebro.compartilhado.credito)
                        .font(.caption2).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.top, 20)
            }
        }
        .navigationTitle("Ajustes")
        .sheet(isPresented: $adm) { AdmPortaView() }
        .fullScreenCover(isPresented: $jornada) { JornadaView() }
        .task { avisosNegados = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fechar") { fechar() } } }
        .sheet(item: $perguntar) { ComoFoiView(pedido: PedidoResposta(c: $0)) }
        .sheet(isPresented: $mostrarAssinatura) { AssinaturaView() }
        .onChange(of: loja.ativo) { _, _ in Task { await agenda.atualizar() } }
    }
}

/// Cruz latina (haste vertical mais longa, travessa mais alta) — usada no botão de criar.
struct CruzLatina: Shape {
    func path(in r: CGRect) -> Path {
        let e = r.width * 0.26            // espessura
        var p = Path()
        p.addRoundedRect(in: CGRect(x: r.midX - e / 2, y: r.minY, width: e, height: r.height),
                         cornerSize: CGSize(width: e / 3, height: e / 3))
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + r.height * 0.26, width: r.width, height: e),
                         cornerSize: CGSize(width: e / 3, height: e / 3))
        return p
    }
}


/// Faixa do 1º dia: o app já está todo liberado; um toque ativa os 3 dias grátis (compra de R$ 0 na Apple).
struct FaixaTeste: View {
    @ObservedObject private var loja = Assinatura.shared
    var body: some View {
        Button {
            Task { if await loja.comecarTeste() { Metricas.usar("teste.comecar.faixa") } }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "gift.fill").foregroundStyle(Tema.ouro)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Ative seus 3 dias grátis").font(.subheadline.bold()).foregroundStyle(.white)
                    Text("Sem cobrança. Um toque e confirme na Apple.").font(.caption).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                if loja.comprando { ProgressView().tint(Tema.ouro) }
                else { Text("Ativar").font(.subheadline.bold()).foregroundStyle(Tema.marinho)
                    .padding(.horizontal, 14).padding(.vertical, 7).background(Tema.ouro, in: Capsule()) }
            }
            .padding(12)
            .background(Tema.marinho.opacity(0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Tema.ouro.opacity(0.5), lineWidth: 1))
            .padding(.horizontal, 12).padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .disabled(loja.comprando)
        .task { await loja.carregar() }
    }
}
