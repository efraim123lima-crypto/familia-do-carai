# =====================================================================
# DadosFilhote.gd  —  A "ficha" de um filhote
# ---------------------------------------------------------------------
# É um Resource: um pacote de dados, sem corpo 3D. Cada filhote que
# nasce ganha uma ficha dessas. O boneco 3D (filhote.gd) só LÊ esta
# ficha para saber a cor, o tamanho e o nome.
#
# Separar dados de visual é importante: o Save (Módulo 7) salva só
# estas fichas.
# =====================================================================
class_name DadosFilhote
extends Resource

enum Fase { INFANTIL, ADOLESCENTE, ADULTO }

@export var nome: String = ""
@export var sexo: String = ""                 # "fêmea" ou "macho"
@export var variacao: String = ""             # chave de Catalogo.VARIACOES
@export var cor_pelo: Color = Color.WHITE
## Aparência: caminho do .glb sorteado no nascimento (CatalogoModelos).
## É o mesmo modelo em todas as fases; só o tamanho muda.
@export var modelo: String = ""
@export var dom_id: String = ""               # chave de Catalogo.DONS
@export var dom_raridade: String = "comum"    # chave de Catalogo.RARIDADES (comum ... mitico)
@export var dom_desperto: bool = false        # o dom vem "adormecido" e desperta depois
@export var fase: Fase = Fase.INFANTIL
@export var minuto_nascimento: int = 0        # minuto absoluto do TimeManager


# Ciclo de vida (Módulo 9)
@export var geracao: int = 1                  # 1 = filhos, 2 = netos, 3 = bisnetos...
@export var mae_nome: String = ""             # "" = filho(a) da mãe principal
@export var pai_nome: String = ""
@export var parceiro: String = ""             # nome do par (casal); "" = solteiro(a)
@export var de_fora: bool = false             # true = veio de outra toca para formar casal
@export var gravidez_inicio: int = -1         # minuto absoluto em que engravidou; -1 = não está grávida

# Atributos (Módulo 15: sobem com treino até ATRIBUTO_MAX)
@export var forca: int = 1
@export var agilidade: int = 1
@export var magia: int = 1
# Experiência acumulada em cada atributo (quando enche, o atributo sobe 1)
@export var xp_forca: float = 0.0
@export var xp_agilidade: float = 0.0
@export var xp_magia: float = 0.0

# Módulo 16 — necessidades (0 a 100) e jeito de ser
@export var energia: float = 100.0     # 0 = exausto(a), 100 = descansado(a)
@export var fome: float = 0.0          # 0 = satisfeito(a), 100 = faminto(a)
@export var personalidade: String = "" # Corajoso, Curioso, Protetor ou Brincalhão

const PERSONALIDADES := ["Corajoso", "Curioso", "Protetor", "Brincalhão"]
const ATRIBUTO_MAX := 20
const ATRIBUTOS := ["forca", "agilidade", "magia"]
const NOME_ATRIBUTO := {"forca": "Força", "agilidade": "Agilidade", "magia": "Magia"}


# ---------------------------------------------------------------------
# Treino (Módulo 15)
#   Força     -> +4% de vida máxima por ponto acima de 1
#   Agilidade -> +3% de velocidade por ponto acima de 1
#   Magia     -> +4% de poder do dom por ponto acima de 1 (dano, cura,
#                alcance e recarga mais curta)
# ---------------------------------------------------------------------

## XP que falta encher para subir do valor atual para o próximo.
static func xp_para_subir(valor: int) -> float:
	return 20.0 + 10.0 * valor


## Soma XP num atributo. Devolve quantos pontos ele subiu (0 se não subiu).
func ganhar_xp(atributo: String, quantidade: float) -> int:
	if not atributo in ATRIBUTOS or quantidade <= 0.0:
		return 0
	var valor: int = get(atributo)
	if valor >= ATRIBUTO_MAX:
		return 0
	var xp: float = get("xp_" + atributo) + quantidade
	var subiu := 0
	while valor < ATRIBUTO_MAX and xp >= xp_para_subir(valor):
		xp -= xp_para_subir(valor)
		valor += 1
		subiu += 1
	if valor >= ATRIBUTO_MAX:
		xp = 0.0
	set(atributo, valor)
	set("xp_" + atributo, xp)
	return subiu


## 0..1: quanto da barra de XP do atributo já encheu.
func progresso_xp(atributo: String) -> float:
	var valor: int = get(atributo)
	if valor >= ATRIBUTO_MAX:
		return 1.0
	return clampf(float(get("xp_" + atributo)) / xp_para_subir(valor), 0.0, 1.0)


func get_mult_vida() -> float:
	return 1.0 + 0.04 * (forca - 1)


func get_mult_velocidade() -> float:
	return 1.0 + 0.03 * (agilidade - 1)


func get_mult_magia() -> float:
	return 1.0 + 0.04 * (magia - 1)


## Idade em minutos de jogo.
func get_idade_em_minutos() -> int:
	return TimeManager.get_minuto_absoluto() - minuto_nascimento


## Idade em texto, ex.: "1d 05h"
@warning_ignore("integer_division")
func get_idade_texto() -> String:
	var m := get_idade_em_minutos()
	@warning_ignore("integer_division")
	return "%dd %02dh" % [m / TimeManager.MINUTOS_POR_DIA, (m % TimeManager.MINUTOS_POR_DIA) / 60]


func get_nome_fase() -> String:
	match fase:
		Fase.INFANTIL: return "Infantil"
		Fase.ADOLESCENTE: return "Adolescente"
	return "Adulto"


func eh_adulto() -> bool:
	return fase == Fase.ADULTO


func esta_gravida() -> bool:
	return gravidez_inicio >= 0


## 0 a 100: quanto da gestação (1 dia de jogo) já passou.
func get_progresso_gravidez() -> float:
	if not esta_gravida():
		return 0.0
	var passados := TimeManager.get_minuto_absoluto() - gravidez_inicio
	return clampf(passados * 100.0 / TimeManager.MINUTOS_POR_DIA, 0.0, 100.0)


func get_nome_dom() -> String:
	return Catalogo.DONS[dom_id]["nome"]


## O que o dom faz AGORA (muda quando o filhote cresce).
func get_efeito_dom() -> String:
	var chave := "infantil" if fase == Fase.INFANTIL else "adolescente"
	var texto: String = Catalogo.DONS[dom_id][chave]
	if fase == Fase.ADULTO:
		texto += " (Domínio total: +25%)"
	return texto


# ---------------------------------------------------------------------
# Raridade do dom
# ---------------------------------------------------------------------

func get_info_raridade() -> Dictionary:
	return Catalogo.RARIDADES.get(dom_raridade, Catalogo.RARIDADES["comum"])


func get_nome_raridade() -> String:
	return get_info_raridade()["nome"]


func get_cor_raridade() -> Color:
	return get_info_raridade()["cor"]


## Multiplicador de força do dom (Comum 1.0 ... Mítico 3.0). Adultos ganham +25%.
func get_poder_dom() -> float:
	var poder: float = get_info_raridade()["poder"]
	if fase == Fase.ADULTO:
		poder *= 1.25
	return poder * get_mult_magia()   # Módulo 15: magia treinada fortalece o dom


func get_minions_extra() -> int:
	return get_info_raridade()["minions_extra"]


## Ex.: "[Épico] Fogo de Raposa"
func get_nome_dom_completo() -> String:
	if eh_sem_dom():
		return "[Sem Dom] %s" % get_nome_dom()
	return "[%s] %s" % [get_nome_raridade(), get_nome_dom()]


## Módulo 14: nasceu sem dom mágico (Trabalhador Nato / Força Física).
func eh_sem_dom() -> bool:
	return dom_id == "sem_dom"


# ---------------------------------------------------------------------
# Save / Load (Módulo 7): transforma a ficha em dicionário e vice-versa
# ---------------------------------------------------------------------

func para_dicionario() -> Dictionary:
	return {
		"nome": nome,
		"sexo": sexo,
		"variacao": variacao,
		"cor_pelo": cor_pelo.to_html(),
		"modelo": modelo,
		"dom_id": dom_id,
		"dom_raridade": dom_raridade,
		"dom_desperto": dom_desperto,
		"fase": int(fase),
		"minuto_nascimento": minuto_nascimento,
		"forca": forca,
		"agilidade": agilidade,
		"magia": magia,
		"xp_forca": xp_forca,
		"xp_agilidade": xp_agilidade,
		"xp_magia": xp_magia,
		"energia": energia,
		"fome": fome,
		"personalidade": personalidade,
		"geracao": geracao,
		"mae_nome": mae_nome,
		"pai_nome": pai_nome,
		"parceiro": parceiro,
		"de_fora": de_fora,
		"gravidez_inicio": gravidez_inicio,
	}


static func de_dicionario(d: Dictionary) -> DadosFilhote:
	var f := DadosFilhote.new()
	f.nome = d.get("nome", "Filhote")
	f.sexo = d.get("sexo", "fêmea")
	f.variacao = d.get("variacao", "Vermelha")
	f.cor_pelo = Color.html(d.get("cor_pelo", "ffffffff"))
	f.modelo = d.get("modelo", "")   # saves antigos: o filhote sorteia ao aparecer
	f.dom_id = d.get("dom_id", "farejar")
	f.dom_raridade = d.get("dom_raridade", "comum")   # saves antigos não tinham raridade
	f.dom_desperto = bool(d.get("dom_desperto", false))
	f.fase = int(d.get("fase", 0)) as Fase
	f.minuto_nascimento = int(d.get("minuto_nascimento", 0))
	f.forca = int(d.get("forca", 1))
	f.agilidade = int(d.get("agilidade", 1))
	f.magia = int(d.get("magia", 1))
	f.xp_forca = float(d.get("xp_forca", 0.0))   # saves antigos: começa do zero
	f.xp_agilidade = float(d.get("xp_agilidade", 0.0))
	f.xp_magia = float(d.get("xp_magia", 0.0))
	f.energia = float(d.get("energia", 100.0))
	f.fome = float(d.get("fome", 0.0))
	f.personalidade = d.get("personalidade", PERSONALIDADES.pick_random())   # saves antigos: sorteia
	# Módulo 9 (saves antigos não tinham estes campos, por isso os valores padrão)
	f.geracao = int(d.get("geracao", 1))
	f.mae_nome = d.get("mae_nome", "")
	f.pai_nome = d.get("pai_nome", "")
	f.parceiro = d.get("parceiro", "")
	f.de_fora = bool(d.get("de_fora", false))
	f.gravidez_inicio = int(d.get("gravidez_inicio", -1))
	return f
