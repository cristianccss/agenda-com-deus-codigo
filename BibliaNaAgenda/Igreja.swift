import SwiftUI
import MapKit

// Igreja da pessoa com endereço e mapa: aparece pequeno no compromisso do culto,
// abre "Como chegar" e vai no convite "Chame um irmão para a sua igreja".
// A busca usa o Mapas da Apple (de graça, sem chave, nada sai do iPhone além da busca).
// O link enviado no WhatsApp é do Google Maps, que abre em qualquer celular (iPhone ou Android).

struct IgrejaLocal: Codable, Equatable {
    var nome: String
    var endereco: String
    var lat: Double
    var lon: Double

    static let chave = "igreja.local.v1"

    static var atual: IgrejaLocal? {
        guard let d = UserDefaults.standard.data(forKey: chave) else { return nil }
        return try? JSONDecoder().decode(IgrejaLocal.self, from: d)
    }
    func gravar() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.chave) }
        UserDefaults.standard.set(nome, forKey: "minhaIgreja")
    }
    static func apagar() { UserDefaults.standard.removeObject(forKey: chave) }

    /// Link que abre em qualquer celular (Google Maps no navegador ou no app).
    var linkMapa: String { "https://www.google.com/maps/search/?api=1&query=\(lat),\(lon)" }

    /// Abre o app de mapas do iPhone com a rota até a igreja.
    func comoChegar() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon)))
        item.name = nome
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
    }

    /// Mensagem de convite para outro irmão.
    var convite: String {
        "Vem comigo ao culto na \(nome)! 🙏\n📍 \(endereco)\n\(linkMapa)\n\n\(Convite.texto)"
    }
}

extension Convite {
    /// No culto, a mensagem leva o convite para a igreja; nos outros compromissos, o convite do app.
    static func para(culto: Bool) -> String {
        if culto, let i = IgrejaLocal.atual {
            return "Vem comigo ao culto na \(i.nome)! 📍 \(i.endereco)\n\(i.linkMapa)\n\n\(texto)"
        }
        return texto
    }
}

/// Busca a igreja pelo nome (e cidade) no mapa.
struct BuscaIgrejaView: View {
    @Environment(\.dismiss) private var fechar
    @State private var busca = UserDefaults.standard.string(forKey: "minhaIgreja") ?? ""
    @State private var achados: [MKMapItem] = []
    @State private var buscando = false
    @State private var nada = false
    var escolheu: (IgrejaLocal) -> Void

    var body: some View {
        List {
            Section {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Nome da igreja e cidade", text: $busca).submitLabel(.search).onSubmit { Task { await buscar() } }
                        .autocorrectionDisabled()
                    if buscando { ProgressView() }
                }
            } footer: { Text("Ex.: Assembleia de Deus Centro Curitiba, Paróquia São José Lages.") }
            if nada { Text("Não achei. Tente com o bairro ou a cidade.").foregroundStyle(.secondary) }
            ForEach(achados, id: \.self) { item in
                Button {
                    let c = item.placemark.coordinate
                    let i = IgrejaLocal(nome: item.name ?? busca, endereco: Self.endereco(item), lat: c.latitude, lon: c.longitude)
                    i.gravar(); escolheu(i); fechar()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "building.columns.fill").foregroundStyle(Tema.ouro)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name ?? "").font(.body.weight(.semibold)).foregroundStyle(.primary)
                            Text(Self.endereco(item)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Achar minha igreja")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { fechar() } } }
        .task { if !busca.isEmpty { await buscar() } }
    }

    func buscar() async {
        let t = busca.trimmingCharacters(in: .whitespaces)
        guard t.count >= 3 else { return }
        buscando = true; nada = false
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = t
        r.resultTypes = [.pointOfInterest, .address]
        let itens = (try? await MKLocalSearch(request: r).start())?.mapItems ?? []
        achados = Array(itens.prefix(15))
        nada = achados.isEmpty
        buscando = false
    }

    static func endereco(_ item: MKMapItem) -> String {
        let p = item.placemark
        let rua = [p.thoroughfare, p.subThoroughfare].compactMap { $0 }.joined(separator: ", ")
        return [rua, p.subLocality, p.locality].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Linha da igreja nos Ajustes. Depois de achar no mapa vira uma informação só (2 linhas):
/// nome + endereço, com 3 botões redondos: como chegar, chamar um irmão, trocar.
struct LinhaIgrejaMapa: View {
    @Binding var igreja: String
    @State private var local = IgrejaLocal.atual
    @State private var buscar = false

    var body: some View {
        Group {
            if let i = local {
                HStack(spacing: 10) {
                    Image(systemName: "mappin.circle.fill").font(.title2).foregroundStyle(Tema.ouro)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(i.nome).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(i.endereco).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    botao("car.fill", "Como chegar") { i.comoChegar() }
                    ShareLink(item: i.convite) { circulo("person.2.wave.2.fill") }
                        .buttonStyle(.borderless).accessibilityLabel("Chame um irmão para a sua igreja")
                    botao("arrow.triangle.2.circlepath", "Trocar a igreja") { buscar = true }
                }
            } else {
                TextField("Sua igreja (ex.: Igreja Reino)", text: $igreja)
                Button { buscar = true } label: { Label("Achar minha igreja no mapa", systemImage: "mappin.and.ellipse") }
            }
        }
        .sheet(isPresented: $buscar) { NavigationStack { BuscaIgrejaView { local = $0; igreja = $0.nome } } }
    }

    func circulo(_ icone: String) -> some View {
        Image(systemName: icone).font(.footnote.weight(.semibold)).foregroundStyle(Tema.marinho)
            .frame(width: 34, height: 34).background(Tema.ouro, in: Circle())
    }
    func botao(_ icone: String, _ nome: String, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) { circulo(icone) }.buttonStyle(.borderless).accessibilityLabel(nome)
    }
}
