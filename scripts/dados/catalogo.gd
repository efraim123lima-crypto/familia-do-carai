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
		"infantil": "Solta uma faísca fraca à frente.",
		"adolescente": "Lança 3 chamas que perseguem o inimigo.",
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
}

# ---------------------------------------------------------------------
# ROUPAS (Módulo 4 — guarda-roupa)
#   slot   -> onde vai: "cabeca", "pescoco" ou "corpo" (1 peça por slot)
#   forma  -> qual "molde" 3D o Vestimenta.gd monta (chapeu, laco, coroa,
#             lenco, cachecol, vestido, colete, capa)
#   cor    -> cor da peça
# Para criar uma roupa nova: copie uma linha, mude o id, o nome e a cor.
# ---------------------------------------------------------------------
const ROUPAS := {
	"chapeu_palha":   {"nome": "Chapéu de Palha",   "slot": "cabeca",  "forma": "chapeu",   "cor": Color(0.90, 0.78, 0.45)},
	"chapeu_noite":   {"nome": "Chapéu Noturno",    "slot": "cabeca",  "forma": "chapeu",   "cor": Color(0.15, 0.15, 0.30)},
	"laco_rosa":      {"nome": "Laço Rosa",         "slot": "cabeca",  "forma": "laco",     "cor": Color(1.00, 0.50, 0.70)},
	"laco_azul":      {"nome": "Laço Azul",         "slot": "cabeca",  "forma": "laco",     "cor": Color(0.35, 0.55, 1.00)},
	"coroa_flores":   {"nome": "Coroa de Flores",   "slot": "cabeca",  "forma": "coroa",    "cor": Color(0.35, 0.70, 0.30)},
	"lenco_vermelho": {"nome": "Lenço Vermelho",    "slot": "pescoco", "forma": "lenco",    "cor": Color(0.80, 0.10, 0.15)},
	"lenco_amarelo":  {"nome": "Lenço Amarelo",     "slot": "pescoco", "forma": "lenco",    "cor": Color(1.00, 0.80, 0.20)},
	"cachecol_azul":  {"nome": "Cachecol Azul",     "slot": "pescoco", "forma": "cachecol", "cor": Color(0.20, 0.40, 0.85)},
	"vestido_verde":  {"nome": "Vestido Verde",     "slot": "corpo",   "forma": "vestido",  "cor": Color(0.30, 0.65, 0.35)},
	"vestido_lilas":  {"nome": "Vestido Lilás",     "slot": "corpo",   "forma": "vestido",  "cor": Color(0.75, 0.60, 0.90)},
	"colete_couro":   {"nome": "Colete de Couro",   "slot": "corpo",   "forma": "colete",   "cor": Color(0.45, 0.28, 0.15)},
	"capa_viajante":  {"nome": "Capa de Viajante",  "slot": "corpo",   "forma": "capa",     "cor": Color(0.45, 0.25, 0.60)},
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
	"graveto": {"nome": "Graveto",       "fonte": "Árvore seca",          "onde": "segura"},
	"pedra":   {"nome": "Pedra",         "fonte": "Rocha",                "onde": "perigosa"},
	"cristal": {"nome": "Cristal Lunar", "fonte": "Cristais",             "onde": "perigosa"},
}

# Nomes dos slots como aparecem na tela
const SLOTS_ROUPA := {"cabeca": "Cabeça", "pescoco": "Pescoço", "corpo": "Corpo"}

# Nomes possíveis para os filhotes (adicione os seus!)
const NOMES := [
	"Amora", "Tico", "Luma", "Brasa", "Nina", "Faísca", "Pipoca", "Cacau",
	"Lis", "Bento", "Mel", "Raio", "Juju", "Kira", "Caju", "Neve", "Fubá", "Aurora",
	# Mais nomes para as novas gerações (Módulo 9)
	"Tufo", "Brisa", "Canela", "Orvalho", "Pitanga", "Sol", "Lua", "Trovão", "Jabuti",
	"Ameixa", "Grafite", "Sálvia", "Nuvem", "Ipê", "Vento", "Âmbar", "Pinhão", "Estrela",
]
