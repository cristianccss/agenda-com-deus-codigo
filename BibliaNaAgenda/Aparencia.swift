import SwiftUI

/// Ajustes › Aparência: tema, cor de destaque, tamanho do texto e como a agenda aparece.
enum Aparencia {
    /// Cores de destaque. Cada uma tem um tom para o escuro e outro mais forte para o claro (leitura melhor no branco).
    static let cores: [(nome: String, escuro: UIColor, claro: UIColor)] = [
        ("Ouro", UIColor(red: 0.81, green: 0.60, blue: 0.24, alpha: 1), UIColor(red: 0.62, green: 0.44, blue: 0.12, alpha: 1)),
        ("Azul céu", UIColor(red: 0.45, green: 0.68, blue: 0.92, alpha: 1), UIColor(red: 0.13, green: 0.40, blue: 0.70, alpha: 1)),
        ("Vinho", UIColor(red: 0.86, green: 0.45, blue: 0.52, alpha: 1), UIColor(red: 0.58, green: 0.16, blue: 0.25, alpha: 1)),
        ("Oliveira", UIColor(red: 0.62, green: 0.75, blue: 0.45, alpha: 1), UIColor(red: 0.33, green: 0.47, blue: 0.18, alpha: 1)),
        ("Lavanda", UIColor(red: 0.72, green: 0.62, blue: 0.92, alpha: 1), UIColor(red: 0.42, green: 0.30, blue: 0.68, alpha: 1)),
    ]

    static func destaque(_ i: Int) -> Color {
        let c = cores[min(max(i, 0), cores.count - 1)]
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? c.escuro : c.claro })
    }

    static let tamanhos: [DynamicTypeSize] = [.xSmall, .small, .medium, .large, .xLarge, .xxLarge, .xxxLarge, .accessibility1, .accessibility2]
    static let nomesTamanho = ["Bem pequeno", "Pequeno", "Médio", "Padrão", "Grande", "Maior", "Bem grande", "Enorme", "Gigante"]

    /// Vibração ao deslizar e confirmar (Ajustes › Aparência).
    static var vibrar: Bool { UserDefaults.standard.object(forKey: "vibrar") as? Bool ?? true }
}

/// Aplica tema, cor e tamanho do texto no app todo.
struct AparenciaRaiz: ViewModifier {
    @AppStorage("tema") private var tema = 0
    @AppStorage("corDestaque") private var cor = 0
    @AppStorage("textoDoIphone") private var textoDoIphone = true
    @AppStorage("tamanhoTexto") private var tamanho = 3

    func body(content: Content) -> some View {
        let base = content
            .tint(Tema.ouro)
            .preferredColorScheme(tema == 1 ? .light : tema == 2 ? .dark : nil)
            .id(cor)   // troca de cor redesenha tudo
        if textoDoIphone {
            base
        } else {
            base.dynamicTypeSize(Aparencia.tamanhos[min(max(tamanho, 0), Aparencia.tamanhos.count - 1)])
        }
    }
}

struct SecaoAparencia: View {
    @AppStorage("tema") private var tema = 0
    @AppStorage("corDestaque") private var cor = 0
    @AppStorage("textoDoIphone") private var textoDoIphone = true
    @AppStorage("tamanhoTexto") private var tamanho = 3
    @AppStorage("compacto") private var compacto = false
    @AppStorage("mostrarFrase") private var mostrarFrase = true
    @AppStorage("mostrarFim") private var mostrarFim = true
    @AppStorage("mostrarVela") private var mostrarVela = true
    @AppStorage("mostrarConcluidos") private var mostrarConcluidos = true
    @AppStorage("vibrar") private var vibrar = true

    var body: some View {
        Section {
            // Tema com miniaturas
            HStack(spacing: 10) {
                miniatura(0, "Automático", claro: true, escuro: true)
                miniatura(1, "Claro", claro: true, escuro: false)
                miniatura(2, "Escuro", claro: false, escuro: true)
            }
            .padding(.vertical, 4)

            // Cor de destaque
            VStack(alignment: .leading, spacing: 8) {
                Text("Cor de destaque").font(.subheadline)
                HStack(spacing: 14) {
                    ForEach(Aparencia.cores.indices, id: \.self) { i in
                        Button { cor = i } label: {
                            Circle().fill(Aparencia.destaque(i)).frame(width: 32, height: 32)
                                .overlay(Circle().strokeBorder(.primary.opacity(cor == i ? 0.9 : 0), lineWidth: 2.5).padding(-4))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Aparencia.cores[i].nome + (cor == i ? ", escolhida" : ""))
                    }
                }
                Text(Aparencia.cores[min(cor, Aparencia.cores.count - 1)].nome).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)

            // Tamanho do texto
            Toggle("Texto do tamanho do iPhone", isOn: $textoDoIphone)
            if !textoDoIphone {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Text("A").font(.system(size: 13))
                        Slider(value: Binding(get: { Double(tamanho) }, set: { tamanho = Int($0.rounded()) }),
                               in: 0...Double(Aparencia.tamanhos.count - 1), step: 1)
                        Text("A").font(.system(size: 24, weight: .semibold))
                    }
                    Text("Tamanho: \(Aparencia.nomesTamanho[min(tamanho, Aparencia.nomesTamanho.count - 1)])")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            // Prévia ao vivo
            previa
        } header: { Text("Aparência") } footer: {
            Text("A prévia mostra como fica um compromisso. No claro, a cor fica um pouco mais forte para ler melhor.")
        }

        Section("Agenda") {
            Toggle("Linhas compactas", isOn: $compacto)
            Toggle("Mostrar a frase da palavra", isOn: $mostrarFrase)
            Toggle("Mostrar hora de fim", isOn: $mostrarFim)
            Toggle("Mostrar vela ao lado", isOn: $mostrarVela)
            Toggle("Mostrar compromissos concluídos", isOn: $mostrarConcluidos)
            Toggle("Vibrar ao deslizar e concluir", isOn: $vibrar)
        }
    }

    private func miniatura(_ valor: Int, _ nome: String, claro: Bool, escuro: Bool) -> some View {
        Button { tema = valor } label: {
            VStack(spacing: 6) {
                ZStack {
                    HStack(spacing: 0) {
                        if claro { Tema.papel }
                        if escuro { Tema.papelEscuro }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Capsule().fill(Aparencia.destaque(cor)).frame(width: 26, height: 5)
                        Capsule().fill(.gray.opacity(0.5)).frame(width: 34, height: 4)
                        Capsule().fill(.gray.opacity(0.35)).frame(width: 22, height: 4)
                    }
                }
                .frame(height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(tema == valor ? Tema.ouro : .gray.opacity(0.3), lineWidth: tema == valor ? 2.5 : 1))
                Text(nome).font(.caption.weight(tema == valor ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tema " + nome + (tema == valor ? ", escolhido" : ""))
    }

    private var previa: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .trailing, spacing: 2) {
                Text("19:30").font(.subheadline.weight(.semibold).monospacedDigit())
                if mostrarFim { Text("21:00").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            }
            .frame(width: 44, alignment: .trailing)
            RoundedRectangle(cornerRadius: 2).fill(Tema.ouro).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text("Culto de quarta").font(.body.weight(.semibold))
                if mostrarFrase {
                    Label("Presença confirmada na casa do Senhor", systemImage: "sparkles")
                        .font(.caption.weight(.medium)).foregroundStyle(Tema.ouro)
                }
            }
            Spacer(minLength: 0)
            if mostrarVela { Image(systemName: "flame.fill").foregroundStyle(Tema.ouro) }
        }
        .padding(.vertical, compacto ? 6 : 12).padding(.horizontal, 6)
        .background(LinearGradient(colors: [Tema.ouro.opacity(0.18), Tema.ouro.opacity(0.03)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Prévia de um compromisso")
    }
}
