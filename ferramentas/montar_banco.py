"""Monta Cerebro/temas.json a partir de:
- fontes/temas_brutos.json (temas e referências dos 2 sites; só tema, referência e palavras)
- ferramentas/categorias.json (palavras de compromisso -> temas, frases, interpretações)
- fontes/blivre/porbr2018_vpl.txt (texto da Bíblia Livre, CC BY 3.0 BR)
Uso: python3 -I ferramentas/montar_banco.py <raiz do projeto>
"""
import json, re, sys, unicodedata

raiz = sys.argv[1]

LIVROS = [  # codigo, nome pt, apelidos (slug do Lírio, nomes do My Bíblia)
 ("GEN","Gênesis",["genesis"]),("EXO","Êxodo",["exodo"]),("LEV","Levítico",["levitico"]),
 ("NUM","Números",["numeros"]),("DEU","Deuteronômio",["deuteronomio"]),("JOS","Josué",["josue"]),
 ("JDG","Juízes",["juizes"]),("RUT","Rute",["rute"]),("1SA","1 Samuel",["i-samuel","1 samuel"]),
 ("2SA","2 Samuel",["ii-samuel","2 samuel"]),("1KI","1 Reis",["i-reis","1 reis"]),("2KI","2 Reis",["ii-reis","2 reis"]),
 ("1CH","1 Crônicas",["i-cronicas","1 cronicas"]),("2CH","2 Crônicas",["ii-cronicas","2 cronicas"]),
 ("EZR","Esdras",["esdras"]),("NEH","Neemias",["neemias"]),("EST","Ester",["ester"]),("JOB","Jó",["jo-livro","jó"]),
 ("PSA","Salmos",["salmos","salmo"]),("PRO","Provérbios",["proverbios"]),("ECC","Eclesiastes",["eclesiastes"]),
 ("SNG","Cânticos",["cantico-dos-canticos","canticos","cantares","cantico dos canticos"]),("ISA","Isaías",["isaias"]),
 ("JER","Jeremias",["jeremias"]),("LAM","Lamentações",["lamentacoes","lamentacoes de jeremias"]),("EZK","Ezequiel",["ezequiel"]),
 ("DAN","Daniel",["daniel"]),("HOS","Oséias",["oseias"]),("JOL","Joel",["joel"]),("AMO","Amós",["amos"]),
 ("OBA","Obadias",["obadias","abdias"]),("JON","Jonas",["jonas"]),("MIC","Miquéias",["miqueias"]),("NAM","Naum",["naum"]),
 ("HAB","Habacuque",["habacuque","habacuc"]),("ZEP","Sofonias",["sofonias"]),("HAG","Ageu",["ageu"]),
 ("ZEC","Zacarias",["zacarias"]),("MAL","Malaquias",["malaquias"]),("MAT","Mateus",["mateus"]),("MRK","Marcos",["marcos"]),
 ("LUK","Lucas",["lucas"]),("JHN","João",["joao"]),("ACT","Atos",["atos","atos dos apostolos"]),("ROM","Romanos",["romanos"]),
 ("1CO","1 Coríntios",["i-corintios","1 corintios"]),("2CO","2 Coríntios",["ii-corintios","2 corintios"]),
 ("GAL","Gálatas",["galatas"]),("EPH","Efésios",["efesios"]),("PHP","Filipenses",["filipenses"]),("COL","Colossenses",["colossenses"]),
 ("1TH","1 Tessalonicenses",["i-tessalonicenses","1 tessalonicenses"]),("2TH","2 Tessalonicenses",["ii-tessalonicenses","2 tessalonicenses"]),
 ("1TI","1 Timóteo",["i-timoteo","1 timoteo"]),("2TI","2 Timóteo",["ii-timoteo","2 timoteo"]),("TIT","Tito",["tito"]),
 ("PHM","Filemom",["filemon","filemom"]),("HEB","Hebreus",["hebreus"]),("JAS","Tiago",["tiago"]),
 ("1PE","1 Pedro",["i-pedro","1 pedro"]),("2PE","2 Pedro",["ii-pedro","2 pedro"]),("1JN","1 João",["i-joao","1 joao"]),
 ("2JN","2 João",["ii-joao","2 joao"]),("3JN","3 João",["iii-joao","3 joao"]),("JUD","Judas",["judas"]),
 ("REV","Apocalipse",["apocalipse"]),
]
NOME = {c: n for c, n, _ in LIVROS}

def sem_acento(s):
    return "".join(ch for ch in unicodedata.normalize("NFD", s.lower()) if unicodedata.category(ch) != "Mn").strip()

APELIDO = {}
for c, n, aps in LIVROS:
    APELIDO[sem_acento(n)] = c
    for a in aps:
        APELIDO[sem_acento(a)] = c
APELIDO["jo"] = "JOB"
for a, c in {"sao-mateus":"MAT","sao-marcos":"MRK","sao-lucas":"LUK","sao-joao":"JHN","sao-tiago":"JAS","sao-judas":"JUD",
             "i-sao-pedro":"1PE","ii-sao-pedro":"2PE","i-sao-joao":"1JN","ii-sao-joao":"2JN","iii-sao-joao":"3JN",
             "atos-dos-apostolos":"ACT"}.items():
    APELIDO[a] = c
# códigos do arquivo VPL do eBible que diferem do padrão USFM
VPL = {"1JO":"1JN","2JO":"2JN","3JO":"3JN","EZE":"EZK","JAM":"JAS","JOE":"JOL","JOH":"JHN","MAR":"MRK","NAH":"NAM","PHI":"PHP","SOL":"SNG"}  # no Lírio, slug "jo" = Jó (João é "joao")

# Texto da Bíblia Livre
texto = {}
for linha in open(f"{raiz}/fontes/blivre/porbr2018_vpl.txt", encoding="utf-8"):
    m = re.match(r"^(\w{3}) (\d+):(\d+) (.*)$", linha.strip())
    if m:
        texto[(VPL.get(m.group(1), m.group(1)), int(m.group(2)), int(m.group(3)))] = m.group(4).strip()

def ref(codigo, cap, ini, fim):
    return f"{codigo} {cap}:{ini}" + (f"-{fim}" if fim and fim != ini else "")

def parse_ref(s):
    m = re.match(r"^(\w{3}) (\d+):(\d+)(?:-(\d+))?$", s)
    return m.group(1), int(m.group(2)), int(m.group(3)), int(m.group(4) or m.group(3))

MAX_VERSOS = 4
MAX_EXTRAS = 60  # trechos dos temas (My Bíblia) somados às âncoras no pool de cada categoria
versiculos = {}  # ref -> {texto, rotulo}

def guarda(r):
    """Guarda o texto se a passagem existe na Bíblia Livre e é curta. Devolve a ref ou None."""
    c, cap, i, f = parse_ref(r)
    if f - i + 1 > MAX_VERSOS:
        return None
    partes = [texto.get((c, cap, v)) for v in range(i, f + 1)]
    if not all(partes):
        return None
    rot = f"{NOME[c]} {cap}:{i}" + (f"-{f}" if f != i else "")
    if c == "PSA" and i == 1:   # tira o título do salmo ("Cântico dos degraus:", "Salmo de Davi ...:")
        for _ in range(2):  # alguns títulos têm duas partes ("Para o regente, sobre ... . Salmo dos filhos de Coré:")
            m = re.match(r"^(Salmo|Cântico|Canção|Lamentação|Oração|Masquil|Mictão|Ao regente|Para o regente|Louvor)[^:.]*[:.]\s*", partes[0])
            if m and len(partes[0]) - m.end() > 15:
                resto = partes[0][m.end():]
                partes[0] = resto[0].upper() + resto[1:]
    t = " ".join(partes)
    t = re.sub(r"\[\s*([^\]]*?)\s*\]", r"\1", t)          # [palavra ] -> palavra (palavras acrescentadas)
    t = re.sub(r"\s+([,.;:!?])", r"\1", t)
    t = re.sub(r"\s{2,}", " ", t).strip()
    m = re.match(r"^\([^)]{1,8}\)\s*:\s*", t)   # letra hebraica do Salmo 119 ("(Nun): Tua palavra...")
    if m and len(t) - m.end() > 15:
        t = t[m.end()].upper() + t[m.end() + 1:]
    versiculos[r] = {"rotulo": rot, "texto": t}
    return r

brutos = json.load(open(f"{raiz}/fontes/temas_brutos.json", encoding="utf-8"))
temas, sem_livro, longas = {}, set(), 0

for t in brutos["lirio"]:
    refs = []
    for x in t["refs"]:
        c = APELIDO.get(sem_acento(x["livro"] or ""))
        if not c or not x["cap"] or not x["ini"]:
            sem_livro.add(x["livro"]); continue
        try:
            r = ref(c, int(x["cap"]), int(x["ini"]), int(x["fim"]) if x["fim"] else None)
        except ValueError:
            continue
        if guarda(r): refs.append(r)
        else: longas += 1
    temas["lirio:" + t["slug"]] = {"nome": t["tema"], "fonte": "liriocatolico.com.br",
                                    "tambem": t.get("tambem", ""), "refs": sorted(set(refs))}

for t in brutos["mybiblia"]:
    refs = []
    for x in t["refs"]:
        m = re.match(r"^(.+?)\s+(\d+):(\d+)(?:-(\d+))?$", x)
        if not m:
            continue
        c = APELIDO.get(sem_acento(m.group(1)))
        if not c:
            sem_livro.add(m.group(1)); continue
        r = ref(c, int(m.group(2)), int(m.group(3)), int(m.group(4)) if m.group(4) else None)
        if guarda(r): refs.append(r)
        else: longas += 1
    temas["my:" + t["slug"]] = {"nome": t["tema"], "fonte": "mybibliaonline.com.br", "refs": sorted(set(refs))}

categorias = json.load(open(f"{raiz}/ferramentas/categorias.json", encoding="utf-8"))
for cat in categorias:
    cat["palavras"] = sorted({sem_acento(p) for p in cat["palavras"]})
    ok = []
    for a in cat["ancoras"]:
        if guarda(a): ok.append(a)
        else: print("ÂNCORA SEM TEXTO:", cat["id"], a)
    cat["ancoras"] = ok
    for tid in cat["temas"]:
        if tid not in temas:
            print("TEMA INEXISTENTE:", cat["id"], tid)

# ---- Qualidade: mensagens fortes e diretas, sem nomes bíblicos, mais Salmos ----
PESO = {"PSA": 5, "PRO": 3, "ISA": 3, "LAM": 3, "ZEP": 2, "NAM": 2, "HAB": 2, "MIC": 1, "JER": 2, "DEU": 1, "JOS": 1,
        "PHP": 3, "ROM": 2, "2CO": 2, "EPH": 2, "COL": 2, "HEB": 2, "1PE": 2, "1JN": 2, "JAS": 2, "2TI": 2, "1TH": 2,
        "GAL": 2, "2TH": 1, "1CO": 1, "1TI": 1, "MAT": 1, "JHN": 1, "REV": 1, "ECC": 1, "JOB": 0}
PERMITIDAS = {"Deus", "SENHOR", "Senhor", "Jesus", "Cristo", "Espírito", "Santo", "Pai", "Filho", "Altíssimo", "Eu",
              "Ele", "Rei", "Salvador", "Pastor", "Criador", "Amém", "Aleluia", "Todo", "Poderoso", "Todo-Poderoso",
              "Deus,", "Tu", "Teu", "Tua", "Ó", "Oh", "Porque", "Pois", "Mas", "E", "Não", "Bem-aventurado", "Bem-aventurados"}
NARRATIVA = re.compile(r"\b(disse|respondeu|responderam|saiu|entrou|foram|veio a|levantou-se|matou|mataram|ferirei|"
                       r"destruirei|holocausto|sacrif[ií]cio|levitas|sacerdote|filisteus|gentios|circuncis|prepúcio|"
                       r"concubina|meretriz|ira do SENHOR|ímpios? serão|vingança)\b", re.I)

POSITIVO = re.compile(r"(SENHOR|Deus|Senhor|paz|for[çt]a|fortale|amor|ama |amou|alegr|esperan|confi|guard|ajud|socorr|"
                      r"luz|ben[çd]|aben[çc]o|ref[úu]gio|fiel|fidelidade|miseric[óo]rd|gra[çc]a|sabedoria|cuid|[âa]nimo|"
                      r"consol|salv|descans|n[ãa]o temas|contigo|comigo|sustent|bondade|vida|corag|vit[óo]ria|perto)", re.I)
NEGATIVO = re.compile(r"(inimig|[íi]mpio|maldi|maldit|tolo|insensat|credor|saque|esc[áa]rnio|destru|\bira\b|furor|vergonha|"
                      r"perec|sangue|espada|matar|morrer[ãa]o|lament|castig|ju[íi]zo|condena|maligno|violent|pregui[çc]os|"
                      r"adult|prostitu|b[êe]bad|vinho|abomina|fogo|inferno|serpente|cad[áa]ver|ossos|chorar[ãa]o|ai de|"
                      r"pecador|transgress|iniquidade|soberb|vingan|tremer|desprez|fornica|rebanho|preg[ãa]o|naç[õo]es|deuses|persegu|afront|calamidade|ruas|abatid|confrontar)", re.I)

def nomes_proprios(t):
    # palavra com maiúscula que não vem depois de início de frase/aspas e não é permitida
    achou = []
    for m in re.finditer(r"(?<=[\s,;(])([A-ZÁÉÍÓÚÂÊÔÃÕ][a-záéíóúâêôãõç\-]+)", t):
        antes = t[:m.start()].rstrip()
        if antes.endswith((".", ":", "!", "?", "“", "\"", "‘")):
            continue
        if m.group(1).strip(",") not in PERMITIDAS:
            achou.append(m.group(1))
    return achou

def nota(r):
    v = versiculos.get(r)
    if not v: return None
    c = r.split()[0]
    t = v["texto"]
    if c not in PESO or PESO[c] <= 0: return None
    if not (35 <= len(t) <= 230): return None
    if nomes_proprios(t) or NARRATIVA.search(t) or NEGATIVO.search(t) or not POSITIVO.search(t): return None
    return PESO[c] + (1 if len(t) <= 160 else 0)

for cat in categorias:
    # Extras só dos temas do My Bíblia (devocionais); o Lírio Católico fica no banco como referência de temas.
    my = [t for t in cat["temas"] if t.startswith("my:")]
    candidatos = {}
    for tid in my:
        for r in temas.get(tid, {}).get("refs", []):
            n = nota(r)
            if n is not None and n >= 4 and r not in cat["ancoras"]:
                candidatos[r] = max(candidatos.get(r, 0), n + (1 if tid.startswith("my:") else 0))
    ordem = sorted(candidatos, key=lambda r: (-candidatos[r], r))[:MAX_EXTRAS]
    cat["pool"] = cat["ancoras"] + ordem
    print(f"{cat['id']}: {len(cat['pool'])} trechos ({sum(1 for r in cat['pool'] if r.startswith('PSA'))} Salmos)")

banco = {
    "versao": 1,
    "traducao": {"nome": "Bíblia Livre (BLIVRE)", "licenca": "Creative Commons Atribuição 3.0 Brasil",
                  "credito": "Texto: Bíblia Livre — Diego Santos, Mario Sérgio e Marco Teles (CC BY 3.0 BR)."},
    "fontes_temas": ["https://www.liriocatolico.com.br/biblia_temas/", "https://mybibliaonline.com.br/temas"],
    "categorias": categorias,
    "temas": temas,
    "versiculos": versiculos,
}
json.dump(banco, open(f"{raiz}/Cerebro/temas.json", "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
print("temas:", len(temas), "| com versículo curto:", sum(1 for t in temas.values() if t["refs"]),
      "| versículos guardados:", len(versiculos), "| passagens longas/deuterocanônicas fora:", longas)
print("livros sem código:", sorted(x for x in sem_livro if x)[:40])

# ---- Bíblia inteira compacta, para "ler trecho maior" (capítulo em volta do versículo) ----
biblia = {}
for (c, cap, v), t in sorted(texto.items(), key=lambda x: (x[0][0], x[0][1], x[0][2])):
    t = re.sub(r"\[\s*([^\]]*?)\s*\]", r"\1", t)
    t = re.sub(r"\s+([,.;:!?])", r"\1", t)
    caps = biblia.setdefault(c, {})
    caps.setdefault(str(cap), {})[str(v)] = re.sub(r"\s{2,}", " ", t).strip()
json.dump({"nomes": NOME, "livros": biblia}, open(f"{raiz}/Cerebro/biblia.json", "w", encoding="utf-8"),
          ensure_ascii=False, separators=(",", ":"))
print("biblia.json:", sum(len(c) for c in biblia.values()), "capítulos")
