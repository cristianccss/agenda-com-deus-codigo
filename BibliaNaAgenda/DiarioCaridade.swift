import SwiftUI

// Diário de gestos de amor: o bem que a pessoa fez pelos outros, pela igreja, pela comunidade
// ou pela humanidade. Cada gesto anotado vale +2 no traço Caridade da persona cristã.
// Fica no iPhone (e no iCloud da pessoa, pela Nuvem).

struct GestoDeAmor: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var data = Date.now
    var para: String      // outros, igreja, comunidade, humanidade
    var texto: String
}

enum ParaQuem: String, CaseIterable, Identifiable {
    case outros, igreja, comunidade, humanidade
    var id: String { rawValue }
    var nome: String {
        switch self { case .outros: "Pelos outros"; case .igreja: "Pela igreja"; case .comunidade: "Pela comunidade"; case .humanidade: "Pela humanidade" }
    }
    var icone: String {
        switch self { case .outros: "hand.raised.fill"; case .igreja: "building.columns.fill"; case .comunidade: "house.and.flag.fill"; case .humanidade: "globe.americas.fill" }
    }
    var sugestoes: [String] {
        switch self {
        case .outros: ["Visitei alguém doente", "Ouvi um amigo que precisava", "Paguei um lanche para alguém", "Perdoei quem me magoou"]
        case .igreja: ["Ajudei no culto", "Fiz uma oferta", "Recebi bem um visitante", "Limpei ou arrumei a igreja"]
        case .comunidade: ["Doei roupas ou comida", "Ajudei um vizinho", "Fui voluntário num projeto", "Visitei um asilo ou orfanato"]
        case .humanidade: ["Doei sangue", "Ajudei uma causa ou ONG", "Orei por um país em guerra", "Cuidei da natureza"]
        }
    }
}

@MainActor
enum DiarioCaridade {
    static let chave = "diario.caridade.v1"
    static func ler() -> [GestoDeAmor] {
        guard let d = UserDefaults.standard.data(forKey: chave), let x = try? JSONDecoder().decode([GestoDeAmor].self, from: d) else { return [] }
        return x
    }
    static func gravar(_ l: [GestoDeAmor]) {
        if let d = try? JSONEncoder().encode(Array(l.prefix(2_000))) { UserDefaults.standard.set(d, forKey: chave) }
    }
    static func anotar(_ g: GestoDeAmor) {
        gravar([g] + ler())
        Gestos.somar(.caridade, unico: "caridade." + g.id)
    }
}

/// Botão de 1 linha no Livro.
struct BotaoDiarioCaridade: View {
    @State private var total = 0
    var body: some View {
        NavigationLink { DiarioCaridadeView() } label: {
            HStack(spacing: 12) {
                Image(systemName: "heart.circle.fill").foregroundStyle(Tema.ouro).frame(width: 34, height: 34)
                    .background(Tema.marinho, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Diário de gestos de amor").font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text("O bem que você fez · +2 na Caridade").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if total > 0 { Text("\(total)").font(.callout.bold()).foregroundStyle(Tema.ouro) }
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onAppear { total = DiarioCaridade.ler().count }
    }
}

struct DiarioCaridadeView: View {
    @Environment(\.colorScheme) private var esquema
    @State private var lista = DiarioCaridade.ler()
    @State private var para: ParaQuem = .outros
    @State private var texto = ""
    @State private var festa = 0
    @FocusState private var focado: Bool

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("“Tudo o que fizestes a um destes meus pequeninos irmãos, a mim o fizestes.”")
                        .font(.subheadline).fontDesign(.serif).italic()
                    Text("Mateus 25:40").font(.caption.bold()).foregroundStyle(Tema.ouro)
                }
            }
            Section("Que bem você fez?") {
                Picker("Para quem", selection: $para) {
                    ForEach(ParaQuem.allCases) { p in Label(p.nome, systemImage: p.icone).tag(p) }
                }
                TextField("Conte em poucas palavras…", text: $texto, axis: .vertical).lineLimit(1...4).focused($focado)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(para.sugestoes, id: \.self) { s in
                            Button(s) { texto = s }.font(.caption).buttonStyle(.bordered).tint(Tema.ouro)
                        }
                    }
                }
                Button {
                    let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    let g = GestoDeAmor(para: para.rawValue, texto: t)
                    DiarioCaridade.anotar(g)
                    withAnimation { lista.insert(g, at: 0) }
                    texto = ""; focado = false; festa += 1
                    AgendaStore.shared.aviso = "❤️ +2 na Caridade. Deus vê o bem que você faz."
                } label: {
                    Label("Anotar (+2 pontos)", systemImage: "heart.fill").font(.body.bold()).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Tema.ouro)
                .disabled(texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .sensoryFeedback(.success, trigger: festa)
            }
            if !lista.isEmpty {
                Section("Seus gestos (\(lista.count))") {
                    ForEach(lista) { g in
                        let p = ParaQuem(rawValue: g.para) ?? .outros
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: p.icone).foregroundStyle(Tema.ouro).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.texto).font(.subheadline)
                                Text("\(p.nome) · \(g.data.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { i in lista.remove(atOffsets: i); DiarioCaridade.gravar(lista) }
                }
            }
        }
        .navigationTitle("Gestos de amor").navigationBarTitleDisplayMode(.inline)
        .tint(Tema.ouro)
    }
}
