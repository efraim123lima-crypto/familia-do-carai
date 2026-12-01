# =====================================================================
# FamiliaManager.gd  —  Nascimento, genética, dons e crescimento
# ---------------------------------------------------------------------
# AUTOLOAD. Fica na lista DEPOIS de TimeManager e GravidezManager.
#
# Fluxo:
#   GravidezManager avisa "nascimento"
#     -> criamos 1 filhote (ou gêmeos), sorteando variação, dom e atributos
#     -> avisamos "filhote_nasceu" (o mundo cria o boneco 3D)
#   A cada minuto de jogo conferimos a idade de cada filhote:
#     -> com 12h de vida: o dom DESPERTA        -> aviso "dom_despertou"
#     -> com 3 dias de vida: vira ADOLESCENTE   -> aviso "filhote_cresceu"
#     -> com 6 dias de vida: vira ADULTO        -> aviso "filhote_cresceu"
#   Módulo 9: adultos formam casais (um par chega de outra toca) e têm
#   netos, que herdam a genética dos DOIS pais.
# =====================================================================
extends Node

signal filhote_nasceu(filhote: DadosFilhote)
signal dom_despertou(filhote: DadosFilhote)
signal filhote_cresceu(filhote: DadosFilhote)
## Avisado quando o estoque de recursos muda (Módulo 6).
signal estoque_mudou(estoque: Dictionary)

# ---------- CONFIGURAÇÕES ----------
## Variação da mãe (precisa existir em Catalogo.VARIACOES).
@export var variacao_mae: String = "Vermelha"
## Chance (0 a 1) de o filhote herdar a variação da mãe.
@export var chance_herdar_variacao: float = 0.6
## Chance (0 a 1) de nascerem gêmeos.
@export var chance_gemeos: float = 0.25
## Minutos de vida até o dom despertar (720 = 12 horas de jogo).
@export var minutos_para_despertar_dom: int = 720
## Dias de vida até virar adolescente.
@export var dias_para_adolescente: int = 3
## Chance (0 a 1) de o dom subir um nível de raridade quando o filhote cresce.
@export var chance_evoluir_raridade: float = 0.25
## Módulo 9 — ciclo de vida
## Dias de vida até virar adulto (precisa ser maior que dias_para_adolescente).
@export var dias_para_adulto: int = 6
## Netos: chance de herdar o MESMO dom de um dos pais.
@export var chance_herdar_dom: float = 0.35
## Netos: chance de herdar direto a raridade do melhor dos pais.
@export var chance_herdar_raridade: float = 0.15
## Módulo 14: chance (0 a 1) de nascer [Sem Dom] — Trabalhador Nato.
@export var chance_sem_dom: float = 0.35
## Máximo de membros (filhos + pares + netos) para o jogo não pesar.
@export var limite_familia: int = 20

# ---------- ESTADO ----------
var filhotes: Array[DadosFilhote] = []


## Construções feitas (Módulo 8): lista de {"id", "tipo", "nivel", "x", "z", "giro"}.
## Fica aqui (e não só na cena) para o Save conseguir guardar.
var construcoes: Array = []

## Módulo 16 — necessidades da mãe (os filhotes guardam as suas na ficha)
var mae_energia: float = 100.0
var mae_fome: float = 0.0
var mae_personalidade: String = "Protetora"
signal construcao_adicionada(dados: Dictionary)


func contar_construcoes(tipo: String) -> int:
	return construcoes.filter(func(c): return c["tipo"] == tipo).size()


## true se o estoque tem tudo o que o custo pede. Ex.: {"graveto": 3, "pedra": 2}
func pode_pagar(custo: Dictionary) -> bool:
	for id in custo:
		if estoque.get(id, 0) < custo[id]:
			return false
	return true


## Gasta tudo do custo (só se puder pagar tudo).
func pagar(custo: Dictionary) -> bool:
	if not pode_pagar(custo):
		return false
	for id in custo:
		estoque[id] -= custo[id]
	estoque_mudou.emit(estoque)
	return true


## Registra uma construção nova; o nó "Construcoes" do mundo cria o objeto 3D.
func construir(tipo: String, posicao: Vector3, giro: float) -> void:
	var dados := {"id": _novo_id_construcao(), "tipo": tipo, "nivel": 1, "x": posicao.x, "z": posicao.z, "giro": giro}
	construcoes.append(dados)
	print("[Construção] %s construído(a)!" % Catalogo.CONSTRUCOES[tipo]["nome"])
	construcao_adicionada.emit(dados)


# ---------------------------------------------------------------------
# Níveis, mover e demolir (Módulo 14)
# ---------------------------------------------------------------------
signal construcao_mudou(dados: Dictionary)      # subiu de nível ou mudou de lugar
signal construcao_removida(dados: Dictionary)   # demolida


func _novo_id_construcao() -> int:
	var maior := 0
	for c in construcoes:
		maior = maxi(maior, int(c.get("id", 0)))
	return maior + 1


## Saves antigos não tinham "id" nem "nivel": completa (o SaveManager chama ao carregar).
func normalizar_construcoes() -> void:
	for c in construcoes:
		if not c.has("nivel"):
			c["nivel"] = 1
		c["nivel"] = int(c["nivel"])
	for c in construcoes:
		if not c.has("id") or int(c["id"]) <= 0:
			c["id"] = _novo_id_construcao()
		c["id"] = int(c["id"])


func get_construcao(id: int) -> Dictionary:
	for c in construcoes:
		if int(c["id"]) == id:
			return c
	return {}


## Os valores do nível atual (ex.: {"titulo": "Cama Dupla", "cura": 5.0, ...}).
func info_nivel(dados: Dictionary) -> Dictionary:
	var niveis: Array = Catalogo.NIVEIS_CONSTRUCAO.get(dados["tipo"], [])
	if niveis.is_empty():
		return {}
	return niveis[clampi(int(dados.get("nivel", 1)), 1, niveis.size()) - 1]


func nivel_maximo(tipo: String) -> int:
	return (Catalogo.NIVEIS_CONSTRUCAO.get(tipo, []) as Array).size()


## Custo para subir ao próximo nível ({} se já está no máximo).
func custo_melhoria(dados: Dictionary) -> Dictionary:
	var nivel := int(dados.get("nivel", 1))
	if nivel >= nivel_maximo(dados["tipo"]):
		return {}
	return Catalogo.NIVEIS_CONSTRUCAO[dados["tipo"]][nivel]["custo"]


## Sobe um nível (gastando os recursos). Devolve a mensagem para o jogador.
func melhorar_construcao(id: int) -> String:
	var dados := get_construcao(id)
	if dados.is_empty():
		return ""
	var custo := custo_melhoria(dados)
	if custo.is_empty():
		return "%s já está no nível máximo." % info_nivel(dados)["titulo"]
	if not pagar(custo):
		return "Faltam recursos para melhorar."
	dados["nivel"] = int(dados["nivel"]) + 1
	construcao_mudou.emit(dados)
	return "Melhorou para %s (nível %d)!" % [info_nivel(dados)["titulo"], dados["nivel"]]


func mover_construcao(id: int, posicao: Vector3, giro: float) -> void:
	var dados := get_construcao(id)
	if dados.is_empty():
		return
	dados["x"] = posicao.x
	dados["z"] = posicao.z
	dados["giro"] = giro
	construcao_mudou.emit(dados)


## Remove a construção e devolve METADE de tudo que foi gasto nela.
## Devolve a mensagem para o jogador.
func demolir_construcao(id: int) -> String:
	var dados := get_construcao(id)
	if dados.is_empty():
		return ""
	var gasto := valor_gasto(dados)
	var devolvido: Array[String] = []
	for recurso in gasto:
		var volta := int(gasto[recurso] / 2)
		if volta > 0:
			estoque[recurso] = estoque.get(recurso, 0) + volta
			devolvido.append("%d %s" % [volta, Catalogo.RECURSOS[recurso]["nome"]])
	estoque_mudou.emit(estoque)
	construcoes.erase(dados)
	construcao_removida.emit(dados)
	var nome: String = info_nivel(dados).get("titulo", Catalogo.CONSTRUCOES[dados["tipo"]]["nome"])
	if devolvido.is_empty():
		return "%s demolido(a)." % nome
	return "%s demolido(a). Voltou: %s." % [nome, ", ".join(devolvido)]


## Tudo o que já foi gasto numa construção (ela + as melhorias feitas).
func valor_gasto(dados: Dictionary) -> Dictionary:
	var total: Dictionary = (Catalogo.CONSTRUCOES[dados["tipo"]]["custo"] as Dictionary).duplicate()
	var niveis: Array = Catalogo.NIVEIS_CONSTRUCAO.get(dados["tipo"], [])
	for n in range(1, mini(int(dados.get("nivel", 1)), niveis.size())):
		var custo: Dictionary = niveis[n]["custo"]
		for recurso in custo:
			total[recurso] = total.get(recurso, 0) + custo[recurso]
	return total


## Metros a mais de Área Segura somando todos os totens (cada um pelo seu nível).
func bonus_area_segura() -> float:
	var soma := 0.0
	for c in construcoes:
		if c["tipo"] == "totem":
			soma += float(info_nivel(c).get("bonus_area", 2.0))
	return soma


## Quantos casais as camas comportam (Cama Dupla vale por 2).
func capacidade_casais() -> int:
	var soma := 0
	for c in construcoes:
		if c["tipo"] == "cama":
			soma += int(info_nivel(c).get("casais", 1))
	return soma


## Sorteios de sorte do Altar (o de nível mais alto vale).
func sorte_altar() -> int:
	var melhor := 0
	for c in construcoes:
		if c["tipo"] == "altar":
			melhor = maxi(melhor, int(info_nivel(c).get("sorte", 1)))
	return melhor


## Toca Melhorada: quanto mais rápido a família recupera energia e vida (1 = normal).
func mult_descanso() -> float:
	var melhor := 1.0
	for c in construcoes:
		if c["tipo"] == "toca":
			melhor = maxf(melhor, float(info_nivel(c).get("descanso", 2.0)))
	return melhor


## Totem Espiritual: multiplica o dano mágico (Fogo de Raposa e Relâmpagos).
func mult_dano_magico() -> float:
	var melhor := 1.0
	for c in construcoes:
		if c["tipo"] == "totem_espiritual":
			melhor = maxf(melhor, float(info_nivel(c).get("magia", 1.25)))
	return melhor


## Quantas frutinhas cabem no estoque (Celeiro aumenta).
func limite_comida() -> int:
	var extra := 0
	for c in construcoes:
		if c["tipo"] == "celeiro":
			extra += int(info_nivel(c).get("comida", 20))
	return Catalogo.LIMITE_COMIDA_BASE + extra


## true se ainda cabe "id" no estoque (só a comida tem limite).
func cabe_no_estoque(id: String) -> bool:
	return id != "fruta" or int(estoque.get("fruta", 0)) < limite_comida()


## Estoque da família: {id_do_item: quantidade}. Módulo 14: além dos recursos,
## guarda os itens fabricados (machado, blocos...). A MOCHILA/HOTBAR do pai
## (autoload Inventario) mostra este mesmo estoque, arrumado em slots.
var estoque: Dictionary = {"fruta": 0, "graveto": 0, "pedra": 0, "cristal": 0, "areia": 0}


func adicionar_recurso(id: String, quantidade: int = 1) -> void:
	estoque[id] = estoque.get(id, 0) + quantidade
	if id == "fruta" and estoque[id] > limite_comida():   # o resto estraga: construa um Celeiro!
		estoque[id] = limite_comida()
	print("[Coleta] +%d %s (total: %d)" % [quantidade, Catalogo.nome_item(id), estoque[id]])
	estoque_mudou.emit(estoque)


# ---------------------------------------------------------------------
# Blocos da construção em grade (Módulo 14): {"x", "y", "z", "tipo", "giro"}
# (x, y, z = célula inteira de 1 m; giro = 0..3, em passos de 90°)
# ---------------------------------------------------------------------
signal blocos_mudaram()
var blocos: Array = []


func achar_bloco(celula: Vector3i) -> int:
	for i in blocos.size():
		var b: Dictionary = blocos[i]
		if int(b["x"]) == celula.x and int(b["y"]) == celula.y and int(b["z"]) == celula.z:
			return i
	return -1


## Coloca um bloco gastando 1 item. Devolve false se não tiver o item ou a célula estiver ocupada.
func colocar_bloco(tipo: String, celula: Vector3i, giro: int) -> bool:
	if achar_bloco(celula) >= 0 or not gastar_recurso(tipo, 1):
		return false
	blocos.append({"x": celula.x, "y": celula.y, "z": celula.z, "tipo": tipo, "giro": giro})
	blocos_mudaram.emit()
	return true


## Tira o bloco da célula e devolve o item para a mochila.
func quebrar_bloco(celula: Vector3i) -> String:
	var i := achar_bloco(celula)
	if i < 0:
		return ""
	var tipo: String = blocos[i]["tipo"]
	blocos.remove_at(i)
	adicionar_recurso(tipo, 1)
	blocos_mudaram.emit()
	return tipo


## Fabrica um item da mochila (Catalogo.ITENS). Devolve a mensagem para o jogador.
func fabricar(id: String) -> String:
	var info := Catalogo.info_item(id)
	if info.is_empty():
		return ""
	if not pagar(info["receita"]):
		return "Faltam recursos para fazer %s." % info["nome"]
	adicionar_recurso(id, int(info.get("faz", 1)))
	return "Fabricou %d %s!" % [int(info.get("faz", 1)), info["nome"]]


## Tenta gastar. Devolve false (e não gasta nada) se não tiver o suficiente.
func gastar_recurso(id: String, quantidade: int = 1) -> bool:
	if estoque.get(id, 0) < quantidade:
		return false
	estoque[id] -= quantidade
	estoque_mudou.emit(estoque)
	return true


## Ex.: "Frutinha 5 | Madeira 2 | Pedra 0 | Cristal Lunar 1 | Areia 0"
func get_texto_estoque() -> String:
	var partes: Array[String] = []
	for id in Catalogo.RECURSOS:
		if id == "fruta":
			partes.append("%s %d/%d" % [Catalogo.RECURSOS[id]["nome"], estoque.get(id, 0), limite_comida()])
		else:
			partes.append("%s %d" % [Catalogo.RECURSOS[id]["nome"], estoque.get(id, 0)])
	return " | ".join(partes)


func _ready() -> void:
	GravidezManager.nascimento.connect(_on_nascimento)
	TimeManager.minuto_passou.connect(_on_minuto_passou)


func _on_nascimento() -> void:
	# Filhos da mãe principal (geração 1)
	_nascer_ninhada([])


## Cria 1 filhote (ou gêmeos). "pais" = [] para a mãe principal, ou
## [mae, pai] (fichas DadosFilhote) para os netos de um casal.
func _nascer_ninhada(pais: Array) -> void:
	var quantidade := 2 if randf() < chance_gemeos else 1
	if quantidade == 2:
		print("[Família] São gêmeos!")
	for i in quantidade:
		if filhotes.size() >= limite_familia:
			print("[Família] A toca está cheia (limite de %d)!" % limite_familia)
			return
		_criar_filhote(pais)


func _criar_filhote(pais: Array = []) -> DadosFilhote:
	var f := DadosFilhote.new()
	f.nome = _sortear_nome()
	f.sexo = ["fêmea", "macho"].pick_random()
	f.personalidade = DadosFilhote.PERSONALIDADES.pick_random()   # Módulo 16
	# Sem guarda-roupa e sem sorteio de modelos: 1 modelo fixo para os filhos,
	# 1 para as filhas (filhote.gd) — ao crescer só muda a escala.
	f.modelo = ""
	f.minuto_nascimento = TimeManager.get_minuto_absoluto()
	var tem_pais := pais.size() == 2

	# --- Genética: variação ---
	if tem_pais:
		# Netos: 45% puxa a mãe, 45% puxa o pai, 10% "salto genético" (variação sorteada)
		var sorte := randf()
		if sorte < 0.45:
			f.variacao = pais[0].variacao
		elif sorte < 0.9:
			f.variacao = pais[1].variacao
		else:
			f.variacao = _sortear_variacao_livre()
		f.mae_nome = pais[0].nome
		f.pai_nome = pais[1].nome
		f.geracao = maxi(pais[0].geracao, pais[1].geracao) + 1
	else:
		f.variacao = _sortear_variacao()
	var info: Dictionary = Catalogo.VARIACOES[f.variacao]

	# Cor do pelo: netos misturam a cor dos dois pais; filhos usam a cor da variação
	var cor_base: Color = info["cor"]
	if tem_pais:
		var cor_mae: Color = pais[0].cor_pelo
		var cor_pai: Color = pais[1].cor_pelo
		cor_base = cor_mae.lerp(cor_pai, randf())
	if randf() < 0.5:
		f.cor_pelo = cor_base.lightened(randf_range(0.0, 0.12))
	else:
		f.cor_pelo = cor_base.darkened(randf_range(0.0, 0.12))

	# --- Dom ---
	if tem_pais and randf() < chance_herdar_dom:
		# Herda o MESMO dom de um dos pais (inclusive "sem dom")
		f.dom_id = pais.pick_random().dom_id
	else:
		f.dom_id = _sortear_dom(info["afinidade"])

	# --- Raridade do dom: Comum, Raro, Épico, Lendário ou Mítico ---
	f.dom_raridade = _sortear_raridade()
	# Variações raras (Prateada e Lunar) têm "sorte": sorteiam 2 vezes e ficam com a melhor.
	if f.variacao in ["Prateada", "Lunar"]:
		f.dom_raridade = _melhor_raridade(f.dom_raridade, _sortear_raridade())
	# Altar Lunar construído (Módulo 8)? Sorteios de sorte: 1, 2 ou 3 conforme o nível (Módulo 14).
	for _i in sorte_altar():
		f.dom_raridade = _melhor_raridade(f.dom_raridade, _sortear_raridade())
	if tem_pais:
		var melhor_dos_pais := _melhor_raridade(pais[0].dom_raridade, pais[1].dom_raridade)
		# Linhagem forte: se um dos pais é Épico ou melhor, mais um sorteio de sorte
		if Catalogo.RARIDADES.keys().find(melhor_dos_pais) >= 2:
			f.dom_raridade = _melhor_raridade(f.dom_raridade, _sortear_raridade())
		# Às vezes herda direto a raridade do melhor dos pais
		if randf() < chance_herdar_raridade:
			f.dom_raridade = _melhor_raridade(f.dom_raridade, melhor_dos_pais)

	# --- Atributos iniciais (netos ganham +1 de bônus de cada pai forte) ---
	f.forca = randi_range(1, 4)
	f.agilidade = randi_range(1, 4)
	f.magia = randi_range(1, 4)
	if tem_pais:
		f.forca += int((pais[0].forca + pais[1].forca) / 12.0)
		f.agilidade += int((pais[0].agilidade + pais[1].agilidade) / 12.0)
		f.magia += int((pais[0].magia + pais[1].magia) / 12.0)

	filhotes.append(f)
	if tem_pais:
		print("[Família] Nasceu %s, filho(a) de %s e %s (geração %d)! %s, dom: %s" % [f.nome, f.mae_nome, f.pai_nome, f.geracao, f.variacao, f.get_nome_dom_completo()])
	else:
		print("[Família] Nasceu %s (%s, %s)! Dom adormecido: %s" % [f.nome, f.sexo, f.variacao, f.get_nome_dom_completo()])
	filhote_nasceu.emit(f)
	return f


func _on_minuto_passou(_dia: int, _hora: int, _minuto: int) -> void:
	var minutos_adolescente := dias_para_adolescente * TimeManager.MINUTOS_POR_DIA
	var minutos_adulto := dias_para_adulto * TimeManager.MINUTOS_POR_DIA
	# .duplicate(): podem nascer netos durante o laço, e não se mexe numa lista enquanto se percorre ela
	# "f: DadosFilhote" = diz ao Godot o tipo de cada item (o duplicate() perde essa informação)
	for f: DadosFilhote in filhotes.duplicate():
		var idade: int = f.get_idade_em_minutos()

		if not f.dom_desperto and idade >= minutos_para_despertar_dom:
			f.dom_desperto = true
			print("[Família] O dom de %s despertou: %s — %s" % [f.nome, f.get_nome_dom_completo(), f.get_efeito_dom()])
			dom_despertou.emit(f)

		if f.fase == DadosFilhote.Fase.INFANTIL and idade >= minutos_adolescente:
			f.fase = DadosFilhote.Fase.ADOLESCENTE
			_fortalecer(f, chance_evoluir_raridade)
			print("[Família] %s virou adolescente! Dom agora: %s" % [f.nome, f.get_efeito_dom()])
			filhote_cresceu.emit(f)

		elif f.fase == DadosFilhote.Fase.ADOLESCENTE and idade >= minutos_adulto:
			f.fase = DadosFilhote.Fase.ADULTO
			_fortalecer(f, chance_evoluir_raridade * 0.6)
			print("[Família] %s virou ADULTO(A)! Já pode formar um casal (mire e aperte H)." % f.nome)
			filhote_cresceu.emit(f)

		# Gestação dos casais: 1 dia de jogo, igual à mãe principal
		if f.esta_gravida() and TimeManager.get_minuto_absoluto() - f.gravidez_inicio >= TimeManager.MINUTOS_POR_DIA:
			f.gravidez_inicio = -1
			var par := get_por_nome(f.parceiro)
			if par:
				print("[Família] %s deu à luz!" % f.nome)
				_nascer_ninhada([f, par])


## Sobe a raridade do dom em 1 nível (usado pela Bênção da Lua, Módulo 11).
## Devolve false se já era Mítico.
func evoluir_raridade(f: DadosFilhote) -> bool:
	var antes := f.dom_raridade
	f.dom_raridade = _raridade_seguinte(f.dom_raridade)
	return f.dom_raridade != antes


## Ao crescer: atributos ~50% mais fortes (+1) e chance de o dom subir de raridade.
func _fortalecer(f: DadosFilhote, chance_evoluir: float) -> void:
	f.forca = int(f.forca * 1.5) + 1
	f.agilidade = int(f.agilidade * 1.5) + 1
	f.magia = int(f.magia * 1.5) + 1
	if randf() < chance_evoluir:
		var antes := f.get_nome_raridade()
		f.dom_raridade = _raridade_seguinte(f.dom_raridade)
		if f.get_nome_raridade() != antes:
			print("[Família] O dom de %s evoluiu: %s -> %s!" % [f.nome, antes, f.get_nome_raridade()])


# ---------------------------------------------------------------------
# Casais e netos (Módulo 9)
# ---------------------------------------------------------------------

## Novo Jogo (Módulo 13): esvazia a família, o estoque e as construções.
func reiniciar() -> void:
	filhotes.clear()
	construcoes.clear()
	blocos.clear()
	mae_energia = 100.0
	mae_fome = 0.0
	variacao_mae = "Vermelha"
	estoque = {"fruta": 0, "graveto": 0, "pedra": 0, "cristal": 0, "areia": 0}


## Mensagem curta para o HUD (some depois de 4 segundos).
var _aviso := ""
var _aviso_ate_ms := 0


# ---------------------------------------------------------------------
# Treino (Módulo 15)
# ---------------------------------------------------------------------
signal atributo_subiu(f: DadosFilhote, atributo: String, valor: int)
## Uma Sombra (ou o chefe) foi derrotada nesta posição: filhotes perto ganham Força.
@warning_ignore("unused_signal")
signal inimigo_derrotado(posicao: Vector3)


## Dá XP a um filhote; se o atributo subir, avisa (HUD + quem estiver ouvindo).
func treinar(f: DadosFilhote, atributo: String, quantidade: float) -> void:
	var subiu := f.ganhar_xp(atributo, quantidade)
	if subiu > 0:
		var valor: int = f.get(atributo)
		avisar("%s ficou mais %s! (%s %d)" % [f.nome, {"forca": "forte", "agilidade": "ágil", "magia": "mágico(a)"}[atributo], DadosFilhote.NOME_ATRIBUTO[atributo], valor])
		atributo_subiu.emit(f, atributo, valor)


func avisar(texto: String) -> void:
	_aviso = texto
	_aviso_ate_ms = Time.get_ticks_msec() + 4000


func get_aviso() -> String:
	return _aviso if Time.get_ticks_msec() < _aviso_ate_ms else ""


func get_por_nome(nome: String) -> DadosFilhote:
	for f in filhotes:
		if f.nome == nome:
			return f
	return null


## Quantos casais existem (cada casal conta uma vez).
func contar_casais() -> int:
	return filhotes.filter(func(f): return f.parceiro != "" and not f.de_fora).size()


## A fêmea do casal (é ela quem fica grávida). null se não houver.
func get_femea_do_casal(f: DadosFilhote) -> DadosFilhote:
	if f.sexo == "fêmea":
		return f
	var par := get_por_nome(f.parceiro)
	if par and par.sexo == "fêmea":
		return par
	return null


## Um adulto solteiro chama um par de outra toca. Devolve a mensagem para mostrar.
func chamar_parceiro(f: DadosFilhote) -> String:
	if not f.eh_adulto():
		return "%s ainda é jovem demais." % f.nome
	if f.parceiro != "":
		return "%s já tem um par: %s." % [f.nome, f.parceiro]
	if capacidade_casais() <= contar_casais():
		return "Cada casal precisa de lugar numa cama. Construa outra (B) ou melhore uma para Cama Dupla (R)!"
	if filhotes.size() >= limite_familia:
		return "A toca está cheia (limite de %d)." % limite_familia

	var p := DadosFilhote.new()
	p.nome = _sortear_nome()
	p.sexo = "macho" if f.sexo == "fêmea" else "fêmea"
	p.personalidade = DadosFilhote.PERSONALIDADES.pick_random()
	p.modelo = ""
	p.variacao = _sortear_variacao_livre()
	var info: Dictionary = Catalogo.VARIACOES[p.variacao]
	var cor_par: Color = info["cor"]
	p.cor_pelo = cor_par.darkened(randf_range(0.0, 0.1))
	p.dom_id = _sortear_dom("")
	p.dom_raridade = _sortear_raridade()
	p.dom_desperto = true
	p.fase = DadosFilhote.Fase.ADULTO
	# "Nasceu" há tempo suficiente para já ser adulto
	p.minuto_nascimento = TimeManager.get_minuto_absoluto() - dias_para_adulto * TimeManager.MINUTOS_POR_DIA
	p.forca = randi_range(4, 8)
	p.agilidade = randi_range(4, 8)
	p.magia = randi_range(4, 8)
	p.de_fora = true
	p.geracao = f.geracao
	p.parceiro = f.nome
	f.parceiro = p.nome

	filhotes.append(p)
	filhote_nasceu.emit(p)   # o mundo cria o boneco 3D do par
	var msg := "%s (%s, %s) chegou de outra toca e formou um casal com %s!" % [p.nome, p.variacao, p.get_nome_dom_completo(), f.nome]
	print("[Família] ", msg)
	return msg


## Pede ao casal um filhote: a fêmea fica grávida por 1 dia de jogo.
func pedir_filhote(f: DadosFilhote) -> String:
	var femea := get_femea_do_casal(f)
	if f.parceiro == "" or femea == null:
		return "%s ainda não tem um par." % f.nome
	if femea.esta_gravida():
		return "%s já está esperando filhote (%d%%)." % [femea.nome, int(femea.get_progresso_gravidez())]
	if filhotes.size() >= limite_familia:
		return "A toca está cheia (limite de %d)." % limite_familia
	femea.gravidez_inicio = TimeManager.get_minuto_absoluto()
	var msg := "%s e %s vão ter um filhote! Nasce em 1 dia de jogo." % [f.nome, f.parceiro]
	print("[Família] ", msg)
	return msg


# ---------------------------------------------------------------------
# Sorteios
# ---------------------------------------------------------------------

## 35% (chance_sem_dom): [Sem Dom]. Senão sorteia um dom mágico — a
## afinidade da variação tem peso 3, os outros peso 1.
func _sortear_dom(afinidade: String) -> String:
	if randf() < chance_sem_dom:
		return "sem_dom"
	var pesos_dons := {}
	for id in Catalogo.DONS:
		if Catalogo.DONS[id].get("sem_magia", false):
			continue
		pesos_dons[id] = 3.0 if id == afinidade else 1.0
	return _sortear_com_peso(pesos_dons)


func _sortear_variacao() -> String:
	if Catalogo.VARIACOES.has(variacao_mae) and randf() < chance_herdar_variacao:
		return variacao_mae
	return _sortear_variacao_livre()


## Sorteio só pela raridade das variações (sem herança).
func _sortear_variacao_livre() -> String:
	var pesos := {}
	for v in Catalogo.VARIACOES:
		pesos[v] = float(Catalogo.VARIACOES[v]["peso"])
	return _sortear_com_peso(pesos)


func _sortear_raridade() -> String:
	var pesos := {}
	for r in Catalogo.RARIDADES:
		pesos[r] = float(Catalogo.RARIDADES[r]["peso"])
	return _sortear_com_peso(pesos)


## Das duas, devolve a mais forte (a que vem mais para baixo em Catalogo.RARIDADES).
func _melhor_raridade(a: String, b: String) -> String:
	var ordem: Array = Catalogo.RARIDADES.keys()
	return a if ordem.find(a) >= ordem.find(b) else b


## O próximo nível (Mítico continua Mítico).
func _raridade_seguinte(r: String) -> String:
	var ordem: Array = Catalogo.RARIDADES.keys()
	return ordem[mini(ordem.find(r) + 1, ordem.size() - 1)]


## Recebe {"opcao": peso, ...} e devolve uma opção. Peso maior = mais chance.
func _sortear_com_peso(pesos: Dictionary) -> String:
	var total := 0.0
	for chave in pesos:
		total += pesos[chave]
	var sorteio := randf() * total
	for chave in pesos:
		sorteio -= pesos[chave]
		if sorteio <= 0.0:
			return chave
	return pesos.keys()[0]


func _sortear_nome() -> String:
	var usados := filhotes.map(func(f): return f.nome)
	var livres := Catalogo.NOMES.filter(func(n): return not usados.has(n))
	if livres.is_empty():
		return "%s %d" % [Catalogo.NOMES.pick_random(), filhotes.size() + 1]
	return livres.pick_random()
