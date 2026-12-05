"""Monta o pacote mensal de conteúdo extra (baixado pelo app).

Entrada: ferramentas/pacotes/<mes>.json, escrito à mão, no formato
  {"versao": "2026-12", "categorias": {"<id>": {"ancoras": ["ISA 41:10", ...],
                                                "frases": [...], "porque": [...], "oracoes": [...]}}}
  (só referências; o texto vem da Bíblia Livre, limpo igual ao montar_banco.py)

Saída:
  site/conteudo/<mes>.json  -> só o conteúdo daquele mês
  site/conteudo/atual.json  -> SOMA de todos os ferramentas/pacotes/*.json (o app troca o pacote
                               anterior por este, então ele precisa ter todos os meses), sem repetir
                               referências nem textos; "versao" = mês mais recente.
  Formato das duas: {"versao": ..., "categorias": {...}, "versiculos": {"REF": {"rotulo", "texto"}}}

Uso: python3 -I ferramentas/montar_pacote.py <raiz do projeto> <mes AAAA-MM>
Avisa (sem parar) quando uma referência já é âncora/pool no banco (Cerebro/temas.json) ou repete outro mês;
para (erro) quando a categoria não existe, a passagem não existe/é longa, ou "porque" não tem {c}.
"""
import contextlib, glob, io, json, os, sys

raiz, mes = sys.argv[1], sys.argv[2]

# Reaproveita as funções do montar_banco.py (livros, texto da Bíblia Livre, guarda/limpeza),
# executando só a parte de cima do script (antes de ler os temas e gravar arquivos).
fonte = open(f"{raiz}/ferramentas/montar_banco.py", encoding="utf-8").read().split("\nbrutos = ")[0]
mb = {"__name__": "montar_banco_funcoes"}
argv = sys.argv
sys.argv = [argv[0], raiz]
with contextlib.redirect_stdout(io.StringIO()):
    exec(compile(fonte, "montar_banco.py", "exec"), mb)
sys.argv = argv
guarda, versiculos = mb["guarda"], mb["versiculos"]

banco = json.load(open(f"{raiz}/Cerebro/temas.json", encoding="utf-8"))
cats_banco = {c["id"]: c for c in banco["categorias"]}
no_banco = {r for c in banco["categorias"] for r in c["ancoras"] + c["pool"]}

def ler(caminho):
    return json.load(open(caminho, encoding="utf-8"))

def montar(pacote, nome):
    erros, avisos = [], []
    saida = {"versao": pacote["versao"], "categorias": {}, "versiculos": {}}
    for cid, c in pacote["categorias"].items():
        if cid not in cats_banco:
            erros.append(f"{nome}: categoria inexistente {cid}"); continue
        for p in c.get("porque", []):
            if "{c}" not in p: erros.append(f"{nome}/{cid}: porque sem {{c}}: {p}")
        for o in c.get("oracoes", []):
            if not o.rstrip().endswith("Amém."): avisos.append(f"{nome}/{cid}: oração sem 'Amém.': {o}")
        refs = []
        for r in c.get("ancoras", []):
            if not guarda(r):
                erros.append(f"{nome}/{cid}: passagem inexistente ou com mais de 4 versículos: {r}"); continue
            if r in cats_banco[cid]["ancoras"] or r in cats_banco[cid]["pool"]:
                avisos.append(f"{nome}/{cid}: {r} já está no banco desta categoria")
            elif r in no_banco:
                avisos.append(f"{nome}/{cid}: {r} já é âncora/pool de outra categoria")
            refs.append(r)
            saida["versiculos"][r] = versiculos[r]
        saida["categorias"][cid] = {"ancoras": refs, "frases": c.get("frases", []),
                                    "porque": c.get("porque", []), "oracoes": c.get("oracoes", [])}
    return saida, erros, avisos

def somar(a, b):
    for cid, c in b["categorias"].items():
        d = a["categorias"].setdefault(cid, {"ancoras": [], "frases": [], "porque": [], "oracoes": []})
        for k in ("ancoras", "frases", "porque", "oracoes"):
            for x in c.get(k, []):
                if x not in d[k]: d[k].append(x)
    a["versiculos"].update(b["versiculos"])
    return a

def gravar(obj, caminho):
    os.makedirs(os.path.dirname(caminho), exist_ok=True)
    json.dump(obj, open(caminho, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

arquivos = sorted(glob.glob(f"{raiz}/ferramentas/pacotes/*.json"))
if f"{raiz}/ferramentas/pacotes/{mes}.json" not in arquivos:
    sys.exit(f"não achei ferramentas/pacotes/{mes}.json")

todos_erros, todos_avisos = [], []
acumulado = {"versao": "", "categorias": {}, "versiculos": {}}
vistos = {}
for arq in arquivos:
    nome = os.path.basename(arq)[:-5]
    pacote = ler(arq)
    pacote.setdefault("versao", nome)
    saida, erros, avisos = montar(pacote, nome)
    todos_erros += erros; todos_avisos += avisos
    for cid, c in saida["categorias"].items():
        for r in c["ancoras"]:
            if (cid, r) in vistos and vistos[(cid, r)] != nome:
                todos_avisos.append(f"{nome}/{cid}: {r} já saiu no pacote {vistos[(cid, r)]}")
            vistos.setdefault((cid, r), nome)
    if nome == mes:
        do_mes = saida
    if nome <= mes:
        acumulado = somar(acumulado, saida)
        acumulado["versao"] = max(acumulado["versao"], saida["versao"])

for a in todos_avisos: print("AVISO:", a)
if todos_erros:
    for e in todos_erros: print("ERRO:", e)
    sys.exit(1)

gravar(do_mes, f"{raiz}/site/conteudo/{mes}.json")
gravar(acumulado, f"{raiz}/site/conteudo/atual.json")
n = lambda p, k: sum(len(c[k]) for c in p["categorias"].values())
print(f"{mes}.json: {len(do_mes['categorias'])} categorias, {n(do_mes, 'ancoras')} âncoras, "
      f"{n(do_mes, 'frases')} frases, {n(do_mes, 'porque')} porque, {n(do_mes, 'oracoes')} orações")
print(f"atual.json (versão {acumulado['versao']}, soma de {sum(1 for a in arquivos if os.path.basename(a)[:-5] <= mes)} mês/meses): "
      f"{n(acumulado, 'ancoras')} âncoras, {len(acumulado['versiculos'])} versículos")
