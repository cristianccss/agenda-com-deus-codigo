// Frase forte do dia: aparece no topo da Agenda. Muda todo dia e só repete depois de 90 dias.
import Foundation

public enum FraseDoDia {
    public static let frases: [String] = [
        "Hoje Deus vai na sua frente.", "Você não está sozinho em nenhum compromisso de hoje.",
        "O que te assusta não assusta o seu Deus.", "Hoje é dia de vitória.", "Deus já está onde você vai chegar.",
        "Filho do Rei não anda com medo.", "A sua força hoje vem do alto.", "Hoje a paz de Deus guarda o seu coração.",
        "Nenhuma porta que Deus abre alguém fecha.", "Sua história está nas mãos certas.",
        "Hoje você vai mais longe do que imagina.", "Deus cuida de cada detalhe do seu dia.",
        "Levante a cabeça: você é amado.", "O melhor de Deus ainda está por vir.", "Hoje o impossível tem prazo.",
        "Coragem: o Senhor é contigo.", "Seu dia começa com uma promessa.", "Quem confia não se abala.",
        "Deus não perde nenhuma das suas lutas.", "Hoje é dia de agradecer antes de ver.", "Você foi escolhido para vencer.",
        "A fé fala mais alto que o medo.", "Deus está no controle da sua agenda.", "Hoje a graça é maior que o cansaço.",
        "O choro pode durar uma noite, a alegria vem pela manhã.", "Ande hoje como quem já recebeu.",
        "Seu socorro vem do Senhor.", "Hoje você é mais que vencedor.", "Deus termina o que começou em você.",
        "A sua oração foi ouvida.", "Firme. Fiel. Forte.", "Hoje é dia de ver a bondade de Deus.",
        "Deus fala com você em cada compromisso.", "Mesmo cansado, você não está derrotado.",
        "O Senhor é o seu pastor: nada vai faltar.", "Hoje o céu está a seu favor.", "Descanse: Deus está trabalhando.",
        "Você é obra-prima de Deus.", "Hoje é dia de recomeço.", "O Deus de ontem é o mesmo de hoje.",
        "Sua fé vai ser vista hoje.", "Não tema: Ele segura a sua mão.", "Hoje a luz vence qualquer escuridão.",
        "Quem tem Deus tem tudo.", "Hoje você colhe o que plantou com fé.", "Deus abre caminho onde não há caminho.",
        "Seu valor não depende do resultado de hoje.", "Hoje o Espírito Santo te dá sabedoria.",
        "A promessa é maior que o problema.", "Você vai sair dessa mais forte.", "Hoje é dia de honrar a Deus no que fizer.",
        "Entregue o dia e descanse no Senhor.", "Deus é fiel. Sempre foi. Sempre será.", "O amor de Deus não tira folga.",
        "Hoje o seu coração vai ficar em paz.", "Deus te guarda na saída e na chegada.", "Sua vida tem propósito.",
        "Hoje você fala com autoridade de filho.", "Nada vai te separar do amor de Deus.", "Hoje é dia de milagre.",
        "Deus está mais perto do que parece.", "A vitória começa na oração.", "Hoje você não carrega peso sozinho.",
        "Deus transforma luta em testemunho.", "Seja forte e corajoso hoje.", "O Senhor luta por você.",
        "Hoje cada passo é guiado.", "Deus vê o que ninguém vê.", "Sua família está nas mãos de Deus.",
        "Hoje é dia de fazer tudo de coração.", "O Deus que te chamou te sustenta.", "Você é luz onde chegar hoje.",
        "A misericórdia de Deus se renova hoje.", "Confie: o tempo de Deus é perfeito.", "Hoje é dia de esperar o melhor.",
        "Deus te deu força para hoje, não para o ano todo.", "A sua fé move montanhas.", "Hoje você anda em paz.",
        "Deus cumpre o que promete.", "Você não chegou até aqui à toa.", "Hoje o Senhor renova as suas forças.",
        "Sua causa está nas mãos do melhor Advogado.", "Hoje é dia de louvar no meio da luta.",
        "O Senhor é a sua rocha.", "Deus ama você do jeito que você chegou.", "Hoje a resposta está a caminho.",
        "Fique firme: a colheita vem.", "O seu Deus nunca chega atrasado.", "Hoje você é sustentado pela graça.",
        "Toda a glória a Deus por mais um dia.",
    ]

    public static func doDia(_ data: Date = .now) -> String {
        let dia = Calendar.current.ordinality(of: .day, in: .era, for: data) ?? 0
        return frases[dia % frases.count]
    }
}
