# =====================================================================
# Catalogo.gd  —  A "enciclopédia" do jogo: variações de raposa e dons
# ---------------------------------------------------------------------
# NÃO é um Autoload e não vai em nenhum nó. Por ter "class_name Catalogo",
# qualquer script pode ler daqui escrevendo Catalogo.VARIACOES ou Catalogo.DONS.
#
# Quer criar uma variação ou um dom novo? É só adicionar uma entrada
# seguindo o mesmo formato. Nenhum outro script precisa mudar.
# =====================================================================
class_name Catalogo
extends RefCounted

# ---------------------------------------------------------------------
# VARIAÇÕES DE RAPOSA (a "genética" visível)
#   cor        -> cor base do pelo
#   peso       -> quanto maior, mais comum (sorteio ponderado)
#   afinidade  -> dom que essa variação tem 3x mais chance de despertar
# ---------------------------------------------------------------------
const VARIACOES := {
	"Vermelha": {
		"cor": Color(0.85, 0.40, 0.15),
		"peso": 40,
		"afinidade": "fogo",
		"descricao": "A mais comum. Pelo cor de brasa e temperamento corajoso.",
	},
	"Ártica": {
		"cor": Color(0.95, 0.95, 0.97),
		"peso": 25,
		"afinidade": "cura",
		"descricao": "Pelo branco como neve. Calma e protetora.",
	},
	"Fennec": {
		"cor": Color(0.93, 0.80, 0.55),
		"peso": 20,
		"afinidade": "farejar",
		"descricao": "Orelhas enormes, ouve e fareja tudo.",
	},
	"Prateada": {
		"cor": Color(0.55, 0.57, 0.62),
		"peso": 12,
		"afinidade": "guardioes",
		"descricao": "Rara. Pelo cinza-metálico e instinto de guarda.",
	},
	"Lunar": {
		"cor": Color(0.45, 0.50, 0.95),
		"peso": 3,
		"afinidade": "luz_lunar",
		"descricao": "Raríssima. Pelo azulado que brilha de leve à noite.",
	},
}

# ---------------------------------------------------------------------
# DONS MÁGICOS
#   tipo        -> "coleta", "combate", "suporte" ou "exploracao"
#   infantil    -> o que o dom faz na fase infantil
#   adolescente -> o que o dom faz depois de crescer (mais forte)
# (O efeito de cada dom está programado em filhote.gd, na função _usar_dom.)
# ---------------------------------------------------------------------
const DONS := {
	"coletores": {
		"nome": "Invocar Coletores",
		"tipo": "coleta",
		"infantil": "Invoca 1 espírito que recolhe frutas por perto.",
		"adolescente": "Invoca 3 espíritos que recolhem qualquer recurso.",
	},
	"guardioes": {
		"nome": "Invocar Guardiões",
		"tipo": "combate",
		"infantil": "Invoca 1 guardião pequeno que distrai inimigos.",
		"adolescente": "Invoca 2 guardiões que lutam de verdade.",
	},
	"fogo": {
		"nome": "Fogo de Raposa",
		"tipo": "combate",
		"infantil": "2 chamas azuis giram em volta; uma voa até a Sombra e a deixa queimando.",
		"adolescente": "3 chamas em volta, mais fortes e mais rápidas.",
	},
	"cura": {
		"nome": "Toque Curativo",
		"tipo": "suporte",
		"infantil": "Cura um pouco da mãe quando está perto dela.",
		"adolescente": "Cura toda a família em volta.",
	},
	"farejar": {
		"nome": "Faro Místico",
		"tipo": "exploracao",
		"infantil": "Mostra recursos num raio pequeno.",
		"adolescente": "Mostra recursos e perigos num raio grande.",
	},
	# ----- Dons novos (Módulo 8) -----
	"escudo": {
		"nome": "Escudo de Folhas",
		"tipo": "suporte",
		"infantil": "A cada 12 s dá um escudo de 10 para a família por perto.",
		"adolescente": "Escudo de 20, num raio maior.",
	},
	"raio": {
		"nome": "Raio Celeste",
		"tipo": "combate",
		"infantil": "A cada 6 s um raio cai numa Sombra por perto.",
		"adolescente": "Raios mais fortes, a cada 4 s e de mais longe.",
	},
	"raizes": {
		"nome": "Raízes Prendedoras",
		"tipo": "controle",
		"infantil": "Raízes deixam as Sombras por perto lentas por 2,5 s.",
		"adolescente": "Prende por 4 s, num raio maior.",
	},
	"luz_lunar": {
		"nome": "Luz da Lua",
		"tipo": "combate",
		"infantil": "À noite brilha e queima as Sombras que chegam perto.",
		"adolescente": "Brilho maior e queimadura mais forte (só à noite).",
	},
	"fartura": {
		"nome": "Bênção da Fartura",
		"tipo": "coleta",
		"infantil": "A cada 30 s faz 1 fonte vazia rebrotar.",
		"adolescente": "Faz 2 fontes vazias rebrotarem a cada 18 s.",
	},
	# ----- Módulo 14: filhos SEM DOM (35% dos nascimentos) -----
	# Não usam magia nem invocam espíritos. Habilidade passiva FORÇA FÍSICA:
	# coletam/mineram 50% mais rápido, levam o DOBRO para o estoque e usam o
	# Machado e a Picareta da mochila da família (coleta e luta corpo a corpo).
	# NÃO entra no sorteio normal de dons (FamiliaManager.chance_sem_dom).
	"sem_dom": {
		"nome": "Trabalhador Nato",
		"tipo": "trabalho",
		"sem_magia": true,
		"infantil": "Sem magia. Força Física: coleta 50% mais rápido e leva o dobro para o estoque.",
		"adolescente": "Sem magia. Força Física: coleta e minera 50% mais rápido, leva o dobro e usa Machado e Picareta (coleta e luta).",
	},
}

# ---------------------------------------------------------------------
# CONSTRUÇÕES (Módulo 8)
#   custo          -> {recurso: quantidade}
#   limite         -> quantas dá para ter ao mesmo tempo
#   so_area_segura -> true = só pode ser construída dentro da Área Segura
# ---------------------------------------------------------------------
const CONSTRUCOES := {
	"totem": {
		"nome": "Totem Protetor",
		"custo": {"graveto": 3, "pedra": 2},
		"limite": 3,
		"so_area_segura": true,
		"descricao": "Aumenta a Área Segura em 2 m (até 3 totens).",
	},
	"cama": {
		"nome": "Cama de Folhas",
		"custo": {"graveto": 2, "fruta": 2},
		"limite": 4,
		"so_area_segura": true,
		"descricao": "À noite cura quem estiver perto. Aperte E nela para dormir até de manhã.",
	},
	"fogueira": {
		"nome": "Fogueira",
		"custo": {"graveto": 3, "pedra": 1},
		"limite": 5,
		"so_area_segura": false,
		"descricao": "Ilumina e espanta as Sombras num raio de 5 m. Pode ficar FORA da Área Segura.",
	},
	"altar": {
		"nome": "Altar Lunar",
		"custo": {"cristal": 3, "pedra": 3},
		"limite": 1,
		"so_area_segura": true,
		"descricao": "Filhotes que nascerem terão mais chance de dons raros.",
	},
	"boneco": {
		"nome": "Boneco de Treino",
		"custo": {"graveto": 4, "fruta": 2},
		"limite": 2,
		"so_area_segura": true,
		"descricao": "De dia, filhotes perto dele treinam Força e Agilidade.",
	},
	# --- Módulo 14 (sandbox): melhorias da toca ---
	"toca": {
		"nome": "Toca Melhorada",
		"custo": {"graveto": 6, "pedra": 4},
		"limite": 1,
		"so_area_segura": true,
		"descricao": "A família recupera energia e vida 2x mais rápido (e cura quem estiver perto).",
	},
	"totem_espiritual": {
		"nome": "Totem Espiritual",
		"custo": {"graveto": 4, "pedra": 3, "cristal": 2},
		"limite": 1,
		"so_area_segura": true,
		"descricao": "Aumenta o dano mágico (Fogo de Raposa e Relâmpagos) de toda a família.",
	},
	"celeiro": {
		"nome": "Celeiro",
		"custo": {"graveto": 8, "pedra": 2},
		"limite": 1,
		"so_area_segura": true,
		"descricao": "Aumenta o limite de comida guardada no estoque.",
	},
}

## Limite de frutinhas (comida) no estoque sem Celeiro.
const LIMITE_COMIDA_BASE := 20

# ---------------------------------------------------------------------
# NÍVEIS DAS CONSTRUÇÕES (Módulo 14)
# Mire numa construção:  R = melhorar  |  V = mover  |  X = demolir
# O nível 1 é a construção recém-feita (o custo dela fica em CONSTRUCOES).
# Cada nível seguinte tem o "custo" da melhoria e os valores do efeito:
#   totem    -> bonus_area : metros a mais de Área Segura
#   cama     -> cura (vida por segundo à noite), raio (m), casais (quantos cabem)
#   fogueira -> raio (m) em que as Sombras não entram; luz (alcance da luz)
#   altar    -> sorte: sorteios extras de raridade para quem nascer
# Demolir devolve metade de TUDO que foi gasto (construção + melhorias).
# ---------------------------------------------------------------------
const NIVEIS_CONSTRUCAO := {
	"totem": [
		{"titulo": "Totem Protetor", "bonus_area": 2.0},
		{"titulo": "Totem Firme", "custo": {"graveto": 4, "pedra": 4}, "bonus_area": 3.5},
		{"titulo": "Totem Ancestral", "custo": {"pedra": 5, "cristal": 2}, "bonus_area": 5.0},
	],
	"cama": [
		{"titulo": "Cama de Folhas", "cura": 3.0, "raio": 3.0, "casais": 1},
		{"titulo": "Cama Dupla", "custo": {"graveto": 3, "fruta": 4}, "cura": 5.0, "raio": 4.0, "casais": 2},
		{"titulo": "Ninho Macio", "custo": {"fruta": 5, "cristal": 1}, "cura": 8.0, "raio": 5.0, "casais": 2},
	],
	"fogueira": [
		{"titulo": "Fogueira", "raio": 5.0, "luz": 7.0},
		{"titulo": "Fogueira Grande", "custo": {"graveto": 4, "pedra": 2}, "raio": 7.0, "luz": 9.5},
		{"titulo": "Fogo Eterno", "custo": {"pedra": 3, "cristal": 1}, "raio": 9.0, "luz": 12.0},
	],
	"altar": [
		{"titulo": "Altar Lunar", "sorte": 1},
		{"titulo": "Altar Brilhante", "custo": {"cristal": 4, "pedra": 3}, "sorte": 2},
		{"titulo": "Santuário da Lua", "custo": {"cristal": 6}, "sorte": 3},
	],
	# Módulo 15 — treino: XP por segundo (Força e Agilidade) para cada filhote
	# a até "raio" metros, só de dia
	"boneco": [
		{"titulo": "Boneco de Treino", "treino": 0.6, "raio": 4.0},
		{"titulo": "Boneco Reforçado", "custo": {"graveto": 4, "pedra": 3}, "treino": 1.0, "raio": 5.0},
		{"titulo": "Campo de Treino", "custo": {"pedra": 4, "cristal": 2}, "treino": 1.6, "raio": 6.0},
	],
	# Módulo 14 (sandbox)
	#   toca             -> descanso: multiplica a recuperação de energia e vida; cura (vida/s) a até "raio" m
	#   totem_espiritual -> magia: multiplica o dano do Fogo de Raposa e dos Relâmpagos
	#   celeiro          -> comida: frutinhas a mais no limite do estoque
	"toca": [
		{"titulo": "Toca Melhorada", "descanso": 2.0, "cura": 1.0, "raio": 5.0},
		{"titulo": "Toca Aconchegante", "custo": {"graveto": 6, "fruta": 6}, "descanso": 2.5, "cura": 1.5, "raio": 6.0},
		{"titulo": "Grande Toca", "custo": {"pedra": 6, "cristal": 2}, "descanso": 3.0, "cura": 2.0, "raio": 7.0},
	],
	"totem_espiritual": [
		{"titulo": "Totem Espiritual", "magia": 1.25},
		{"titulo": "Totem Ancestral das Chamas", "custo": {"cristal": 3, "pedra": 3}, "magia": 1.45},
		{"titulo": "Totem da Lua Cheia", "custo": {"cristal": 6}, "magia": 1.7},
	],
	"celeiro": [
		{"titulo": "Celeiro", "comida": 20},
		{"titulo": "Celeiro Grande", "custo": {"graveto": 8, "pedra": 4}, "comida": 45},
		{"titulo": "Armazém da Família", "custo": {"pedra": 6, "cristal": 2}, "comida": 80},
	],
}

# ---------------------------------------------------------------------
# RARIDADE DOS DONS
# Cada filhote sorteia, ao nascer, uma raridade para o dom dele.
#   peso          -> chance no sorteio (maior = mais comum)
#   poder         -> multiplica dano, cura e alcance; também deixa a recarga mais curta
#   minions_extra -> minions a mais para Guardiões e Coletores
#   cor           -> cor da plaquinha do filhote
# A ORDEM importa: de cima (mais fraca) para baixo (mais forte).
# ---------------------------------------------------------------------
const RARIDADES := {
	"comum":    {"nome": "Comum",    "peso": 50, "poder": 1.0,  "minions_extra": 0, "cor": Color(0.85, 0.85, 0.85)},
	"raro":     {"nome": "Raro",     "peso": 28, "poder": 1.25, "minions_extra": 0, "cor": Color(0.35, 0.6, 1.0)},
	"epico":    {"nome": "Épico",    "peso": 14, "poder": 1.5,  "minions_extra": 1, "cor": Color(0.7, 0.35, 1.0)},
	"lendario": {"nome": "Lendário", "peso": 6,  "poder": 2.0,  "minions_extra": 1, "cor": Color(1.0, 0.65, 0.1)},
	"mitico":   {"nome": "Mítico",   "peso": 2,  "poder": 3.0,  "minions_extra": 2, "cor": Color(1.0, 0.25, 0.45)},
}

# ---------------------------------------------------------------------
# RECURSOS (Módulo 6 — coleta)
#   nome  -> como aparece no HUD
#   fonte -> nome da "fonte" no mundo (o que o pai vê na mira)
#   onde  -> em qual área nasce: "segura" ou "perigosa"
# ---------------------------------------------------------------------
const RECURSOS := {
	"fruta":   {"nome": "Frutinha",      "fonte": "Arbusto de frutinhas", "onde": "segura"},
	"graveto": {"nome": "Madeira",       "fonte": "Árvore seca",          "onde": "segura"},
	"pedra":   {"nome": "Pedra",         "fonte": "Rocha",                "onde": "perigosa"},
	"cristal": {"nome": "Cristal Lunar", "fonte": "Cristais",             "onde": "perigosa"},
	"areia":   {"nome": "Areia",         "fonte": "Monte de areia",       "onde": "segura"},
}

# ---------------------------------------------------------------------
# ITENS FEITOS NA MOCHILA (Módulo 14 — inventário e construção em grade)
# Os RECURSOS acima também são itens (empilham na mochila/hotbar).
#   tipo:
#     "ferramenta" -> Machado (madeira rápido), Picareta (pedra e cristal)
#     "bloco"      -> colocado na grade de 1 m (forma: cubo, piso, parede)
#     "construcao" -> vira a construção de mesmo nome (Fogueira, Cama)
#   receita -> o que gasta para fabricar   |   faz -> quantos saem
#   cor     -> cor do ícone (e do bloco, se não houver textura)
# ---------------------------------------------------------------------
const ITENS := {
	"machado": {"nome": "Machado", "tipo": "ferramenta", "receita": {"graveto": 3, "pedra": 2}, "faz": 1,
		"cor": Color(0.75, 0.55, 0.3), "descricao": "Corta madeira 2x mais rápido e bate mais forte."},
	"picareta": {"nome": "Picareta", "tipo": "ferramenta", "receita": {"graveto": 3, "pedra": 3}, "faz": 1,
		"cor": Color(0.6, 0.62, 0.68), "descricao": "Minera pedra e cristal 2x mais rápido."},
	"bloco_madeira": {"nome": "Bloco de Madeira", "tipo": "bloco", "forma": "cubo", "receita": {"graveto": 2}, "faz": 2,
		"cor": Color(0.62, 0.45, 0.28), "textura": "res://assets/biomas/texturas/tabuas_cor.jpg"},
	"bloco_pedra": {"nome": "Bloco de Pedra", "tipo": "bloco", "forma": "cubo", "receita": {"pedra": 2}, "faz": 2,
		"cor": Color(0.55, 0.55, 0.58), "textura": "res://assets/biomas/texturas/rocha_cor.jpg"},
	"bloco_areia": {"nome": "Bloco de Areia", "tipo": "bloco", "forma": "cubo", "receita": {"areia": 2}, "faz": 2,
		"cor": Color(0.86, 0.76, 0.52), "textura": "res://assets/biomas/texturas/areia_cor.jpg"},
	"piso": {"nome": "Piso / Ponte", "tipo": "bloco", "forma": "piso", "receita": {"graveto": 1}, "faz": 2,
		"cor": Color(0.7, 0.52, 0.32), "textura": "res://assets/biomas/texturas/tabuas_cor.jpg",
		"descricao": "Chão fino de tábuas. Em cima da água vira PONTE."},
	"parede": {"nome": "Parede", "tipo": "bloco", "forma": "parede", "receita": {"graveto": 2, "pedra": 1}, "faz": 1,
		"cor": Color(0.58, 0.42, 0.26), "textura": "res://assets/biomas/texturas/tabuas_cor.jpg",
		"descricao": "Parede de 2 m de altura (gira para onde você olha)."},
	"fogueira": {"nome": "Fogueira", "tipo": "construcao", "construcao": "fogueira", "receita": {"graveto": 3, "pedra": 1}, "faz": 1,
		"cor": Color(1.0, 0.5, 0.15)},
	"cama": {"nome": "Cama", "tipo": "construcao", "construcao": "cama", "receita": {"graveto": 2, "fruta": 2}, "faz": 1,
		"cor": Color(0.45, 0.65, 0.35)},
}


## Nome de qualquer item (recurso ou item fabricado).
static func nome_item(id: String) -> String:
	if RECURSOS.has(id):
		return RECURSOS[id]["nome"]
	return ITENS.get(id, {}).get("nome", id)


## Informação do item ({} para recursos simples).
static func info_item(id: String) -> Dictionary:
	return ITENS.get(id, {})

# Nomes possíveis para os filhotes (adicione os seus!)
const NOMES := [
	"Amora", "Tico", "Luma", "Brasa", "Nina", "Faísca", "Pipoca", "Cacau",
	"Lis", "Bento", "Mel", "Raio", "Juju", "Kira", "Caju", "Neve", "Fubá", "Aurora",
	# Mais nomes para as novas gerações (Módulo 9)
	"Tufo", "Brisa", "Canela", "Orvalho", "Pitanga", "Sol", "Lua", "Trovão", "Jabuti",
	"Ameixa", "Grafite", "Sálvia", "Nuvem", "Ipê", "Vento", "Âmbar", "Pinhão", "Estrela",
]
