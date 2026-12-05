import SwiftUI
import WidgetKit

// MARK: - Cores do app (azul-marinho e ouro)

enum Cor {
    static let ouro = Color(red: 0.81, green: 0.60, blue: 0.24)
    static let marinho = Color(red: 0.09, green: 0.13, blue: 0.22)
    static let marinhoClaro = Color(red: 0.16, green: 0.23, blue: 0.36)
    static let fundo = LinearGradient(colors: [marinhoClaro, marinho], startPoint: .topLeading, endPoint: .bottomTrailing)
    static func de(_ c: [Double]) -> Color { c.count == 3 ? Color(red: c[0], green: c[1], blue: c[2]) : ouro }
}

/// Cruz latina desenhada (mesma do app).
struct Cruz: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height, t = w * 0.26
        var p = Path()
        p.addRoundedRect(in: CGRect(x: r.midX - t / 2, y: r.minY, width: t, height: h), cornerSize: CGSize(width: t / 3, height: t / 3))
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + h * 0.27, width: w, height: t), cornerSize: CGSize(width: t / 3, height: t / 3))
        return p
    }
}

// MARK: - Linha do tempo

struct Entrada: TimelineEntry {
    let date: Date
    let dados: DadosWidget
    var futuros: [DadosWidget.Item] { dados.proximos.filter { $0.fim > date } }
    var proximo: DadosWidget.Item? { futuros.first }
    var palavra: DadosWidget.PalavraDia? { dados.palavra(do: date) }
}

struct Fornecedor: TimelineProvider {
    func placeholder(in context: Context) -> Entrada { Entrada(date: .now, dados: .exemplo) }
    func getSnapshot(in context: Context, completion: @escaping (Entrada) -> Void) {
        let d = DadosWidget.ler()
        completion(Entrada(date: .now, dados: context.isPreview && d.proximos.isEmpty ? .exemplo : d))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entrada>) -> Void) {
        let d = DadosWidget.ler()
        let cal = Calendar.current
        // Uma entrada agora, uma no fim de cada compromisso e uma à meia-noite (troca a palavra do dia).
        var datas: [Date] = [.now] + d.proximos.map(\.fim).filter { $0 > .now }
        if let meia = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now)) { datas.append(meia) }
        let entradas = Array(Set(datas)).sorted().prefix(30).map { Entrada(date: $0, dados: d) }
        let depois = cal.date(byAdding: .hour, value: 6, to: .now)!
        completion(Timeline(entries: entradas, policy: .after(min(entradas.last?.date ?? depois, depois))))
    }
}

private func link(_ id: String?) -> URL { URL(string: "biblianaagenda://abrir" + (id.map { "?id=\($0)" } ?? ""))! }
private func hora(_ i: DadosWidget.Item) -> String {
    i.diaInteiro ? "dia todo" : i.inicio.formatted(date: .omitted, time: .shortened)
}
private func diaCurto(_ d: Date) -> String {
    Calendar.current.isDateInToday(d) ? "Hoje" : Calendar.current.isDateInTomorrow(d) ? "Amanhã" : d.formatted(.dateTime.weekday(.abbreviated))
}

/// "em 25 min" que corre sozinho; "agora" durante o compromisso.
struct Falta: View {
    let i: DadosWidget.Item
    let agora: Date
    var body: some View {
        if i.diaInteiro { Text(diaCurto(i.inicio)) }
        else if i.inicio <= agora { Text("agora") }
        else if i.inicio.timeIntervalSince(agora) < 6 * 3600 { Text("em ") + Text(i.inicio, style: .relative) }
        else { Text(diaCurto(i.inicio) + " · " + hora(i)) }
    }
}

// MARK: - 1. Próximo compromisso + mensagem

struct ProximoView: View {
    @Environment(\.widgetFamily) var familia
    let e: Entrada

    var body: some View {
        if let i = e.proximo {
            switch familia {
            case .accessoryInline:
                Label { Text("\(hora(i)) \(i.titulo)") } icon: { Image(systemName: i.culto ? "building.columns" : "sparkles") }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Image(systemName: i.culto ? "building.columns.fill" : "sparkles").font(.caption2)
                        Falta(i: i, agora: e.date).font(.caption2.weight(.semibold))
                    }
                    Text(i.titulo).font(.headline).lineLimit(1).widgetAccentable()
                    Text(i.frase).font(.caption2).lineLimit(2)
                }.frame(maxWidth: .infinity, alignment: .leading)
            case .systemSmall:
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Falta(i: i, agora: e.date).font(.caption.weight(.bold)).foregroundStyle(Cor.ouro)
                        Spacer()
                        Cruz().fill(Cor.ouro).frame(width: 9, height: 13)
                    }
                    Text(i.titulo).font(.headline).foregroundStyle(.white).lineLimit(2)
                    Spacer(minLength: 2)
                    Text(i.frase).font(.system(size: 13, weight: .medium, design: .serif)).italic()
                        .foregroundStyle(Cor.ouro).lineLimit(3).minimumScaleFactor(0.85)
                }
            default:
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(diaCurto(i.inicio).uppercased()).font(.caption2.weight(.heavy)).foregroundStyle(Cor.ouro)
                        Text(hora(i)).font(.system(size: 28, weight: .bold, design: .rounded)).foregroundStyle(.white)
                            .minimumScaleFactor(0.6).lineLimit(1)
                        Falta(i: i, agora: e.date).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                        Spacer(minLength: 0)
                        Cruz().fill(Cor.ouro).frame(width: 11, height: 16)
                    }.frame(width: 86, alignment: .leading)
                    Rectangle().fill(Cor.ouro.opacity(0.5)).frame(width: 1)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(i.titulo).font(.headline).foregroundStyle(.white).lineLimit(2)
                        Text(i.frase).font(.system(size: 15, weight: .semibold, design: .serif))
                            .foregroundStyle(Cor.ouro).lineLimit(2)
                        Spacer(minLength: 0)
                        Text("“\(i.texto)”").font(.system(size: 11, design: .serif)).italic()
                            .foregroundStyle(.white.opacity(0.75)).lineLimit(2)
                        Text(i.rotulo).font(.caption2.weight(.bold)).foregroundStyle(Cor.ouro.opacity(0.85))
                    }
                }
            }
        } else {
            SemCompromisso(e: e)
        }
    }
}

struct SemCompromisso: View {
    @Environment(\.widgetFamily) var familia
    let e: Entrada
    var body: some View {
        let p = e.palavra
        switch familia {
        case .accessoryInline: Text(p?.fraseForte ?? "Agenda livre. Deus está contigo.")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Agenda livre").font(.caption2.weight(.semibold))
                Text(p?.fraseForte ?? "Deus está contigo.").font(.caption).lineLimit(3)
            }.frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Cruz().fill(Cor.ouro).frame(width: 11, height: 16)
                Text("Agenda livre").font(.caption.weight(.bold)).foregroundStyle(Cor.ouro)
                Text(p?.fraseForte ?? "Deus está contigo.").font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(.white).lineLimit(4)
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ProximoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "proximo", provider: Fornecedor()) { e in
            ProximoView(e: e).containerBackground(for: .widget) { Cor.fundo }.widgetURL(link(e.proximo?.id))
        }
        .configurationDisplayName("Próximo compromisso")
        .description("O próximo compromisso e a palavra que Deus separou para ele.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - 2. Três próximos

struct TresView: View {
    @Environment(\.widgetFamily) var familia
    let e: Entrada
    var body: some View {
        let itens = Array(e.futuros.prefix(familia == .systemLarge ? 5 : 3))
        if itens.isEmpty { SemCompromisso(e: e) }
        else if familia == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(itens) { i in
                    HStack(spacing: 4) {
                        Text(hora(i)).font(.caption2.weight(.bold).monospacedDigit())
                        Text(i.titulo).font(.caption2).lineLimit(1)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: familia == .systemLarge ? 10 : 6) {
                HStack {
                    Text("PRÓXIMOS").font(.caption2.weight(.heavy)).foregroundStyle(Cor.ouro).kerning(1)
                    Spacer()
                    Cruz().fill(Cor.ouro).frame(width: 9, height: 13)
                }
                ForEach(itens) { i in
                    Link(destination: link(i.id)) {
                        HStack(alignment: .top, spacing: 8) {
                            RoundedRectangle(cornerRadius: 2).fill(i.culto ? Cor.ouro : Cor.de(i.cor)).frame(width: 3)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(diaCurto(i.inicio) == "Hoje" ? hora(i) : "\(diaCurto(i.inicio)) \(hora(i))")
                                        .font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.white.opacity(0.8))
                                    Text(i.titulo).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                                }
                                Text(i.frase).font(.system(size: 11, design: .serif)).italic()
                                    .foregroundStyle(Cor.ouro).lineLimit(1)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                if familia == .systemLarge, let p = e.palavra {
                    Divider().overlay(Cor.ouro.opacity(0.4))
                    Text(p.fraseForte).font(.system(size: 14, weight: .semibold, design: .serif)).foregroundStyle(.white).lineLimit(2)
                }
            }
        }
    }
}

struct TresWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "tres", provider: Fornecedor()) { e in
            TresView(e: e).containerBackground(for: .widget) { Cor.fundo }.widgetURL(link(nil))
        }
        .configurationDisplayName("Meus próximos")
        .description("Os próximos compromissos, cada um com sua palavra.")
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: - 3. Só a mensagem

struct PalavraView: View {
    @Environment(\.widgetFamily) var familia
    let e: Entrada
    var body: some View {
        let p = e.palavra ?? DadosWidget.exemplo.palavras[0]
        switch familia {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Cruz().frame(width: 10, height: 14)
                    Text(p.rotulo.components(separatedBy: " ").last ?? "").font(.system(size: 9, weight: .bold)).minimumScaleFactor(0.6)
                }
            }
        case .accessoryInline:
            Text(p.fraseForte)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(p.fraseForte).font(.caption.weight(.semibold)).lineLimit(2).widgetAccentable()
                Text(p.rotulo).font(.caption2)
            }.frame(maxWidth: .infinity, alignment: .leading)
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                Cruz().fill(Cor.ouro).frame(width: 11, height: 16)
                Text(p.fraseForte).font(.system(size: 15, weight: .bold, design: .serif)).foregroundStyle(.white)
                    .lineLimit(5).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Text(p.rotulo).font(.caption2.weight(.bold)).foregroundStyle(Cor.ouro)
            }.frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: familia == .systemLarge ? 14 : 8) {
                HStack {
                    Text("PALAVRA DE HOJE").font(.caption2.weight(.heavy)).kerning(1).foregroundStyle(Cor.ouro)
                    Spacer()
                    Cruz().fill(Cor.ouro).frame(width: 11, height: 16)
                }
                Text(p.fraseForte).font(.system(size: familia == .systemLarge ? 24 : 17, weight: .bold, design: .serif))
                    .foregroundStyle(.white).lineLimit(3).minimumScaleFactor(0.8)
                if familia == .systemLarge { Spacer(minLength: 0) }
                Text("“\(p.texto)”").font(.system(size: familia == .systemLarge ? 17 : 12, design: .serif)).italic()
                    .foregroundStyle(.white.opacity(0.8)).lineLimit(familia == .systemLarge ? 6 : 2)
                Text(p.rotulo).font(.caption.weight(.bold)).foregroundStyle(Cor.ouro)
                if familia == .systemLarge {
                    Spacer(minLength: 0)
                    Text(p.frase).font(.callout.weight(.medium)).foregroundStyle(Cor.ouro.opacity(0.9))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct PalavraWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "palavra", provider: Fornecedor()) { e in
            PalavraView(e: e).containerBackground(for: .widget) { Cor.fundo }.widgetURL(link(nil))
        }
        .configurationDisplayName("Palavra do dia")
        .description("Uma frase forte e um versículo, todo dia.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryRectangular, .accessoryCircular])
    }
}

@main
struct BibliaWidgets: WidgetBundle {
    var body: some Widget {
        ProximoWidget()
        TresWidget()
        PalavraWidget()
    }
}
