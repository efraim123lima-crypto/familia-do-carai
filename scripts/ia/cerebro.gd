# =====================================================================
# Cerebro.gd  —  A cabeça da mãe e dos filhotes (Módulo 16)
# ---------------------------------------------------------------------
# Utility AI + máquina de estados:
#   1) a cada meio segundo, cada AÇÃO possível ganha uma nota (de 0 a ~100)
#      conforme a situação: perigo, fome, sono, irmãos por perto, o dom
#      que tem, a fase (criança/jovem) e a PERSONALIDADE.
#   2) o ESTADO atual só troca quando outra ação fica claramente melhor
#      (assim ninguém fica "piscando" entre duas ideias); perigo, cura e
#      o chamado do pai trocam na hora.
#   3) o personagem (filhote.gd / mae.gd) só pergunta ao cérebro: para
#      onde andar (proximo_ponto), com que velocidade (mult_vel), se fica
#      parado e para onde olhar. O caminho vem do NavigationAgent3D.
#
# Estados: passear, explorar, seguir_lider, seguir_pai, brincar, treinar,
#          comer, dormir, descansar, coletar, curar, recuar, lutar,
#          olhar_pai, atender (chamado do pai com a tecla Q)
#
# Criado por código: o filhote.gd e o mae.gd fazem  Cerebro.criar(self, ...)
# =====================================================================
class_name Cerebro
extends Node

const INTERVALO_DECISAO := 0.5

var corpo: Node3D
var eh_mae := false
var dados: DadosFilhote = null       # null na mãe
var agente: NavigationAgent3D
var percepcao: Area3D
var balao: BalaoFala

# --- saída para o corpo ---
var estado := "passear"
var alvo := Vector3.ZERO
var parado := false
var mult_vel := 1.0
var olhar := Vector3.INF             # ponto para encarar quando parado (INF = nenhum)

# --- interno ---
var _forma_percepcao: SphereShape3D
var _relogio := 0.0
var _tempo_estado := 0.0
var _chegou_em := -1.0               # segundos desde que chegou ao alvo (-1 = ainda não)
var _inimigo: Node3D = null
var _parceiro: Node3D = null         # irmão de brincadeira
var _ferido: Node3D = null           # quem precisa de cura
var _fonte: Node3D = null            # fonte de recurso para coletar
var _carregando := ""                # Módulo 14: recurso que está levando para o estoque
var _carga := 0                      # quantos está levando (Sem Dom leva o dobro)
var _fonte_colher: Node3D = null      # fonte do bosque que vai colher
var _recarga_ataque := 0.0
var _sem_comida_ate := 0             # ms: não tenta comer de novo até lá (estoque vazio)
var _ultima_fala_pai := -100000
var _ultimo_chamado_filhos := -100000
var _estava_longe_da_mae := false
var _atender_ate := 0                # ms


## Cria o cérebro (com agente de navegação, percepção e balão) dentro do personagem.
static func criar(personagem: Node3D, ficha: DadosFilhote, altura_balao: float) -> Cerebro:
	var c := Cerebro.new()
	c.name = "Cerebro"
	c.corpo = personagem
	c.dados = ficha
	c.eh_mae = ficha == null
	personagem.add_child(c)

	c.agente = NavigationAgent3D.new()
	c.agente.name = "Agente"
	c.agente.path_desired_distance = 0.8
	c.agente.target_desired_distance = 0.8
	c.agente.radius = 0.35
	personagem.add_child(c.agente)

	c.percepcao = Area3D.new()
	c.percepcao.name = "Percepcao"
	c.percepcao.monitorable = false
	c.percepcao.collision_layer = 0
	c.percepcao.collision_mask = 1
	c._forma_percepcao = SphereShape3D.new()
	var forma := CollisionShape3D.new()
	forma.shape = c._forma_percepcao
	c.percepcao.add_child(forma)
	personagem.add_child(c.percepcao)

	c.balao = BalaoFala.new()
	c.balao.name = "Balao"
	c.balao.position.y = altura_balao
	personagem.add_child(c.balao)

	c.alvo = personagem.global_position
	return c


# =====================================================================
# Laço principal
# =====================================================================
func _process(delta: float) -> void:
	if corpo == null:
		return
	_tempo_estado += delta
	if _chegou_em >= 0.0:
		_chegou_em += delta
	_necessidades(delta)
	# Balão e percepção não encolhem junto com o filhote
	var esc := maxf(corpo.scale.x, 0.01)
	balao.scale = Vector3.ONE / esc
	_forma_percepcao.radius = _raio_percepcao() / esc

	_relogio += delta
	if _relogio >= INTERVALO_DECISAO:
		_relogio = 0.0
		_decidir()
	_executar(delta)


## Para onde andar agora (o próximo ponto do caminho da navegação).
func proximo_ponto() -> Vector3:
	# só pede caminho novo quando o destino muda de verdade
	if agente.target_position.distance_to(alvo) > 0.25:
		agente.target_position = alvo
	var mapa := agente.get_navigation_map()
	if mapa.is_valid() and NavigationServer3D.map_get_iteration_id(mapa) > 0:
		var pos := corpo.global_position
		var p := agente.get_next_path_position()
		# a malha fica um pouco acima do chão: compara só no plano (x, z)
		var caminho := agente.get_current_navigation_path()
		var i := agente.get_current_navigation_path_index()
		while _plano(p - pos) < 0.3 and i + 1 < caminho.size():
			i += 1
			p = caminho[i]
		if _plano(p - pos) > 0.05:
			return p
	return alvo   # malha ainda não pronta (ou sem caminho): vai reto


func papel() -> String:
	if eh_mae:
		return "mae"
	return "crianca" if dados.fase == DadosFilhote.Fase.INFANTIL else "jovem"


func personalidade() -> String:
	return FamiliaManager.mae_personalidade if eh_mae else dados.personalidade


func falar(situacao: String, urgente := false) -> void:
	balao.falar(Falas.escolher(papel(), situacao), 2.6, urgente)


## O pai apertou Q perto: responde com carinho, olha para ele e acena/pula.
func atender_chamado(pai: Node3D) -> void:
	_atender_ate = Time.get_ticks_msec() + 1800
	olhar = pai.global_position
	_trocar_estado("atender")
	falar("chamado_pai", true)


## O corpo ficou preso (ex.: empurrando algo): escolhe outro destino.
func travou() -> void:
	_novo_alvo()


# =====================================================================
# Necessidades
# =====================================================================
func _fome() -> float:
	return FamiliaManager.mae_fome if eh_mae else dados.fome


func _energia() -> float:
	return FamiliaManager.mae_energia if eh_mae else dados.energia


func _mudar_fome(v: float) -> void:
	if eh_mae:
		FamiliaManager.mae_fome = clampf(v, 0.0, 100.0)
	else:
		dados.fome = clampf(v, 0.0, 100.0)


func _mudar_energia(v: float) -> void:
	if eh_mae:
		FamiliaManager.mae_energia = clampf(v, 0.0, 100.0)
	else:
		dados.energia = clampf(v, 0.0, 100.0)


func _necessidades(delta: float) -> void:
	if TimeManager.pausado:
		return
	# no ritmo do relógio do jogo (1 dia = 10 min reais na velocidade normal)
	var t := delta * maxf(TimeManager.velocidade, 1.0)
	_mudar_fome(_fome() + 0.18 * t)
	match estado:
		"dormir", "descansar":
			if parado:
				_mudar_energia(_energia() + 2.0 * t * FamiliaManager.mult_descanso())   # Toca Melhorada: 2x
		"brincar", "lutar", "recuar":
			_mudar_energia(_energia() - 0.35 * t)
		_:
			_mudar_energia(_energia() - 0.08 * t)


# =====================================================================
# Decisão (Utility AI)
# =====================================================================
func _decidir() -> void:
	var notas := _notas()
	var melhor := "passear"
	var nota_melhor := -INF
	for acao in notas:
		if notas[acao] > nota_melhor:
			nota_melhor = notas[acao]
			melhor = acao
	var nota_atual: float = notas.get(estado, -INF)
	var urgente: bool = melhor in ["recuar", "lutar", "curar", "seguir_pai", "atender"]
	# Fica no que está fazendo se ainda vale quase tanto quanto a melhor ideia
	if melhor != estado and (urgente or nota_atual < nota_melhor - 12.0 or _estado_acabou()):
		_trocar_estado(melhor)
	elif melhor == estado and _estado_acabou():
		_trocar_estado(estado)   # mesma ideia de novo, com outro destino (ex.: passear)


func _notas() -> Dictionary:
	var n := {}
	var p := papel()
	var jeito := personalidade()
	var noite := TimeManager.eh_noite()
	_inimigo = _hostil_mais_perto()

	if Time.get_ticks_msec() < _atender_ate:
		n["atender"] = 300.0
	if not eh_mae and corpo.get("seguindo_pai"):
		n["seguir_pai"] = 200.0 if _inimigo == null else 95.0

	# --- 4) Perigo ---
	if _inimigo:
		var vida_baixa := _fracao_vida() < 0.25
		if p == "crianca" or vida_baixa:
			n["recuar"] = 100.0 - (15.0 if jeito == "Corajoso" else 0.0)
		else:
			n["lutar"] = 90.0 + (10.0 if jeito in ["Corajoso", "Protetor", "Protetora"] else 0.0)

	# --- 3) Dons ---
	if not eh_mae and dados.dom_desperto:
		if dados.dom_id == "cura":
			_ferido = _ferido_mais_urgente()
			if _ferido:
				n["curar"] = 80.0 + (10.0 if jeito == "Protetor" else 0.0)
		if dados.dom_id in ["coletores", "fartura"] and not noite and FamiliaManager.estoque.get("fruta", 0) < 4:
			_fonte = _fonte_mais_perto()
			if _fonte:
				n["coletar"] = 60.0 + (5.0 if jeito == "Curioso" else 0.0)

	# --- Sandbox (Módulo 14): colher no Bosque e levar ao estoque da toca ---
	if not eh_mae:
		if _carregando != "":
			n["entregar"] = 66.0
		elif not noite and _inimigo == null and _energia() > 30.0:
			_fonte_colher = _fonte_para_colher()
			if _fonte_colher:
				n["colher"] = 50.0 + (8.0 if jeito in ["Curioso", "Protetor"] else 0.0) + (6.0 if p != "crianca" else 0.0)

	# --- 2) Rotina e necessidades ---
	if noite:
		n["dormir"] = 70.0 + (100.0 - _energia()) * 0.2
	if _fome() > 55.0 and Time.get_ticks_msec() > _sem_comida_ate:
		n["comer"] = 40.0 + (_fome() - 55.0) * 1.2
	if _energia() < 20.0 and not noite:
		n["descansar"] = 65.0

	if eh_mae:
		n["passear"] = 30.0
		var pai := _pai()
		if pai and pai.global_position.distance_to(corpo.global_position) < 3.0 and _inimigo == null:
			n["olhar_pai"] = 55.0
	else:
		var lider: Node3D = corpo.call("_get_lider")
		var longe := lider != null and lider.global_position.distance_to(corpo.global_position) > float(corpo.get("raio_passeio")) * 1.5
		n["seguir_lider"] = 60.0 if longe else 25.0 + (15.0 if jeito == "Protetor" else 0.0)
		if not noite:
			n["explorar"] = 18.0 + (22.0 if jeito == "Curioso" else 0.0)
			if _energia() > 35.0:
				_parceiro = _irmao_perto(10.0)
				if _parceiro and (p == "crianca" or jeito == "Brincalhão"):
					n["brincar"] = 28.0 + (22.0 if jeito == "Brincalhão" else 0.0)
			var boneco := _boneco_perto()
			if boneco:
				n["treinar"] = 24.0 + (14.0 if jeito == "Corajoso" else 0.0)
	return n


## Ações com duração própria: terminou? (aí deixa a próxima ideia entrar)
func _estado_acabou() -> bool:
	match estado:
		"explorar", "passear", "seguir_lider":
			return _chegou_em > 2.5
		"brincar":
			return _tempo_estado > 10.0 or _parceiro == null
		"treinar":
			return _tempo_estado > 14.0
		"comer":
			return _chegou_em > 1.5
		"descansar":
			return _energia() > 60.0
		"dormir":
			return not TimeManager.eh_noite() and _energia() > 70.0
		"coletar":
			return _tempo_estado > 25.0
		"colher":
			return _carregando != "" or _tempo_estado > 40.0 or not is_instance_valid(_fonte_colher)
		"entregar":
			return _carregando == "" or _tempo_estado > 60.0
		"atender":
			return Time.get_ticks_msec() > _atender_ate
	return false


func _trocar_estado(novo: String) -> void:
	var antigo := estado
	estado = novo
	_tempo_estado = 0.0
	_chegou_em = -1.0
	parado = false
	olhar = Vector3.INF
	_ao_entrar(novo, antigo)


func _ao_entrar(novo: String, antigo: String) -> void:
	match novo:
		"recuar":
			falar("medo", true)
		"lutar":
			falar("lutar", true)
		"curar":
			falar("curar", true)
		"coletar", "colher":
			falar("coletar")
		"comer":
			falar("fome")
		"dormir":
			falar("sono")
		"brincar":
			falar("brincar")
		"treinar":
			falar("treinar")
		"explorar", "passear":
			if randf() < 0.25:
				falar("ambiente")
	if antigo == "dormir" and novo != "dormir":
		falar("acordar")
	_novo_alvo()


# =====================================================================
# Execução do estado (para onde ir, o que fazer ao chegar)
# =====================================================================
func _novo_alvo() -> void:
	var pos := corpo.global_position
	mult_vel = 1.0
	match estado:
		"passear":
			alvo = _toca() + _ponto_aleatorio(float(corpo.get("raio_passeio")) if corpo.get("raio_passeio") != null else 6.0)
		"explorar":
			var raio := _raio_toca() * (1.3 if personalidade() == "Curioso" else 0.9)
			alvo = _toca() + _ponto_aleatorio(raio)
		"seguir_lider":
			var lider: Node3D = corpo.call("_get_lider")
			var centro := lider.global_position if lider else _toca()
			alvo = centro + _ponto_aleatorio(float(corpo.get("raio_passeio")))
		"comer":
			alvo = _toca() + _ponto_aleatorio(1.5)
		"dormir":
			var cama := _cama_perto()
			alvo = (cama.global_position if cama else _toca()) + _ponto_aleatorio(1.2)
		"descansar", "atender", "olhar_pai":
			alvo = pos
			parado = true
		"treinar":
			var b := _boneco_perto()
			if b:
				var r: float = b.call("get_treino")["raio"] * 0.6
				alvo = b.global_position + _ponto_aleatorio(r, 0.8)
		"coletar":
			if _fonte:
				alvo = _fonte.global_position + (pos - _fonte.global_position).normalized() * 2.5
		"colher":
			if _fonte_colher:
				alvo = _fonte_colher.global_position + (pos - _fonte_colher.global_position).normalized() * 1.1
			if _sem_dom():
				mult_vel = 1.5   # Trabalhador Nato: trabalha 50% mais rápido
		"entregar":
			var estoque := EstoqueToca.mais_perto(corpo.get_tree(), pos)
			alvo = (estoque.global_position + (pos - estoque.global_position).normalized() * 1.3) if estoque else _toca()
			if _sem_dom():
				mult_vel = 1.5
		_:
			alvo = pos


func _executar(delta: float) -> void:
	var pos := corpo.global_position
	var chegou := Vector2(alvo.x - pos.x, alvo.z - pos.z).length() < 0.6
	if chegou and _chegou_em < 0.0:
		_chegou_em = 0.0
		_ao_chegar()

	# Quase chegando há muito tempo (alguém no caminho)? Conta como chegou.
	if _chegou_em < 0.0 and _tempo_estado > 8.0 and estado in ["comer", "dormir"] and Vector2(alvo.x - pos.x, alvo.z - pos.z).length() < 2.5:
		_chegou_em = 0.0
		_ao_chegar()

	match estado:
		"seguir_pai":
			var pai := _pai()
			if pai:
				var dist := pai.global_position.distance_to(pos)
				alvo = pai.global_position + (pos - pai.global_position).normalized() * 1.5
				mult_vel = 3.0 if dist > 4.0 else 1.0
		"seguir_lider":
			var lider: Node3D = corpo.call("_get_lider")
			if lider and lider.global_position.distance_to(pos) > float(corpo.get("raio_passeio")) * 1.5:
				alvo = lider.global_position + (pos - lider.global_position).normalized() * 1.5
				mult_vel = 3.0
				_estava_longe_da_mae = true
			elif _estava_longe_da_mae and lider and lider.is_in_group("mae") and lider.global_position.distance_to(pos) < 2.5:
				_estava_longe_da_mae = false
				falar("mae")
		"brincar":
			if _parceiro and is_instance_valid(_parceiro):
				if _relogio == 0.0:   # a cada decisão: corre em volta do irmão
					alvo = _parceiro.global_position + _ponto_aleatorio(1.6, 0.8)
				mult_vel = 1.8
		"recuar":
			if _inimigo and is_instance_valid(_inimigo):
				var mae := _mae()
				var abrigo := mae.global_position if mae and mae != corpo else _toca()
				var longe_do_inimigo := (abrigo - _inimigo.global_position)
				longe_do_inimigo.y = 0.0
				alvo = abrigo + longe_do_inimigo.normalized() * 1.6
				mult_vel = 3.0
		"lutar":
			_lutar(delta)
		"curar":
			if _ferido and is_instance_valid(_ferido):
				var d := _ferido.global_position.distance_to(pos)
				alvo = _ferido.global_position + (pos - _ferido.global_position).normalized() * 1.8
				mult_vel = 2.5 if d > 4.0 else 1.0
				if d < 2.5:
					parado = true
					olhar = _ferido.global_position
				else:
					parado = false
		"olhar_pai":
			var pai := _pai()
			if pai:
				olhar = pai.global_position
		"atender":
			var pai := _pai()
			if pai:
				olhar = pai.global_position
	# Mãe: chama os pequenos que se afastaram
	if eh_mae and estado == "passear" and Time.get_ticks_msec() - _ultimo_chamado_filhos > 20000:
		for no in corpo.get_tree().get_nodes_in_group("filhote_boneco"):
			var ficha = no.get("dados")
			if ficha and ficha.fase == DadosFilhote.Fase.INFANTIL and (no as Node3D).global_position.distance_to(pos) > 12.0:
				_ultimo_chamado_filhos = Time.get_ticks_msec()
				falar("chamar", true)
				break
	# Fala ao ver o pai chegando
	var pai_perto := _pai()
	if pai_perto and pai_perto.global_position.distance_to(pos) < 3.5 and Time.get_ticks_msec() - _ultima_fala_pai > 30000 and _inimigo == null:
		_ultima_fala_pai = Time.get_ticks_msec()
		falar("pai")


func _ao_chegar() -> void:
	match estado:
		"comer":
			parado = true
			if FamiliaManager.gastar_recurso("fruta", 1):
				_mudar_fome(_fome() - 60.0)
				falar("comer", true)
			else:
				falar("fome", true)
				_sem_comida_ate = Time.get_ticks_msec() + 30000   # despensa vazia: tenta depois
		"dormir":
			parado = true
		"colher":
			parado = true
			if _fonte_colher and is_instance_valid(_fonte_colher):
				var tipo := str(_fonte_colher.get("tipo"))
				var quanto := _capacidade(tipo)
				var tirado: int = _fonte_colher.call("colher", quanto)
				if tirado > 0:
					_carregando = tipo
					_carga = tirado
					falar("coletar")
		"entregar":
			parado = true
			if _carregando != "":
				FamiliaManager.adicionar_recurso(_carregando, maxi(_carga, 1))
				_carregando = ""
				_carga = 0
		"treinar", "coletar":
			parado = true
			olhar = (_boneco_perto().global_position if estado == "treinar" and _boneco_perto() else (_fonte.global_position if _fonte else Vector3.INF))
		"passear", "explorar", "seguir_lider":
			parado = true   # dá uma paradinha antes da próxima ideia


# ---------------------------------------------------------------------
# Módulo 14: filhos SEM DOM — Força Física / Trabalhador Nato
# ---------------------------------------------------------------------
func _sem_dom() -> bool:
	return not eh_mae and dados != null and dados.eh_sem_dom()


## A ferramenta da mochila da família que serve para esse recurso ("" = nenhuma).
func _ferramenta_para(tipo: String) -> String:
	if not _sem_dom() or dados.fase == DadosFilhote.Fase.INFANTIL:
		return ""   # crianças não pegam ferramentas
	if tipo == "graveto" and int(FamiliaManager.estoque.get("machado", 0)) > 0:
		return "machado"
	if tipo in ["pedra", "cristal"] and int(FamiliaManager.estoque.get("picareta", 0)) > 0:
		return "picareta"
	return ""


## Quanto leva por viagem: 1 (normal), 2 (Sem Dom) e +1 com a ferramenta certa.
func _capacidade(tipo: String) -> int:
	if not _sem_dom():
		return 1
	return 2 + (1 if _ferramenta_para(tipo) != "" else 0)


## Arma de luta corpo a corpo do Sem Dom (adolescente/adulto): Machado > Picareta.
func _arma_corpo_a_corpo() -> String:
	if not _sem_dom() or dados.fase == DadosFilhote.Fase.INFANTIL:
		return ""
	for f in ["machado", "picareta"]:
		if int(FamiliaManager.estoque.get(f, 0)) > 0:
			return f
	return ""


func _lutar(delta: float) -> void:
	if _inimigo == null or not is_instance_valid(_inimigo):
		return
	var pos := corpo.global_position
	# Cerca o inimigo: cada um ocupa um "lado" diferente (pelo id), a 1,4 m
	var angulo := float(corpo.get_instance_id() % 6) * TAU / 6.0
	alvo = _inimigo.global_position + Vector3(cos(angulo), 0.0, sin(angulo)) * 1.4
	mult_vel = 2.6
	_recarga_ataque -= delta
	var dist := Vector2(_inimigo.global_position.x - pos.x, _inimigo.global_position.z - pos.z).length()
	if dist < 2.0:
		parado = true
		olhar = _inimigo.global_position
		if _recarga_ataque <= 0.0 and _inimigo.has_method("receber_ataque"):
			_recarga_ataque = 1.2
			var dano := 12.0 if eh_mae else 5.0 + 0.6 * dados.forca
			if _sem_dom():   # Força Física: bate 50% mais forte (e mais com ferramenta)
				dano *= 1.5
				dano += {"machado": 6.0, "picareta": 4.0}.get(_arma_corpo_a_corpo(), 0.0)
			_inimigo.call("receber_ataque", dano, pos)
			SomManager.tocar_em("golpe", pos, -6.0)
	else:
		parado = false


# =====================================================================
# Ajudantes
# =====================================================================
func _raio_percepcao() -> float:
	return 8.0 if papel() == "crianca" else 11.0


func _hostil_mais_perto() -> Node3D:
	var melhor: Node3D = null
	var menor := INF
	# Só conta como perigo o que ameaça a toca (ou está colado nele / no pai):
	# assim ninguém sai correndo atrás de Sombra dentro da Zona Perigosa.
	var toca := _toca()
	var limite := _raio_toca() + 3.0
	var com_pai: bool = not eh_mae and corpo.get("seguindo_pai")
	for corpo_visto in percepcao.get_overlapping_bodies():
		if corpo_visto.is_in_group("hostil"):
			var p := (corpo_visto as Node3D).global_position
			var d := p.distance_to(corpo.global_position)
			if _plano(p - toca) > limite and d > 5.0 and not com_pai:
				continue
			if d < menor:
				menor = d
				melhor = corpo_visto
	return melhor


func _fracao_vida() -> float:
	var v := corpo.get_node_or_null("Vida") as Vida
	return v.atual / maxf(v.maximo, 1.0) if v else 1.0


## Quem da família está mais machucado (a mãe tem prioridade), até 25 m.
func _ferido_mais_urgente() -> Node3D:
	var mae := _mae()
	if mae:
		var vm := mae.get_node_or_null("Vida") as Vida
		if vm and vm.atual < vm.maximo * 0.8 and mae.global_position.distance_to(corpo.global_position) < 25.0:
			return mae
	var melhor: Node3D = null
	var menor := 0.7
	for no in corpo.get_tree().get_nodes_in_group("familia"):
		var v := no.get_node_or_null("Vida") as Vida
		if v and no != corpo and (no as Node3D).global_position.distance_to(corpo.global_position) < 25.0:
			var f := v.atual / maxf(v.maximo, 1.0)
			if f < menor:
				menor = f
				melhor = no
	return melhor


## Fonte para colher no modo livre: frutinha (se cabe no estoque), madeira
## ou pedra; nunca nas Terras Sombrias e até 38 m da toca.
func _fonte_para_colher() -> Node3D:
	var toca := _toca()
	var melhor: Node3D = null
	var menor := INF
	var quer_fruta := FamiliaManager.cabe_no_estoque("fruta")
	for no in corpo.get_tree().get_nodes_in_group("fonte_recurso"):
		var f := no as Node3D
		var tipo := str(f.get("tipo"))
		if tipo == "cristal" or (tipo == "fruta" and not quer_fruta):
			continue
		if f.call("esta_vazia"):
			continue
		if f.global_position.distance_to(toca) > 38.0:
			continue
		var perigo := false
		for z in corpo.get_tree().get_nodes_in_group("zona_perigosa"):
			if (z as Node3D).global_position.distance_to(f.global_position) < float(z.get("raio")) + 6.0:
				perigo = true
				break
		if perigo:
			continue
		var d := f.global_position.distance_to(corpo.global_position)
		if tipo == "fruta":
			d *= 0.7   # comida vem primeiro
		if d < menor:
			menor = d
			melhor = f
	return melhor


func _fonte_mais_perto() -> Node3D:
	var melhor: Node3D = null
	var menor := 30.0
	for no in corpo.get_tree().get_nodes_in_group("fonte_recurso"):
		if no.has_method("esta_vazia") and no.call("esta_vazia"):
			continue
		var d := (no as Node3D).global_position.distance_to(corpo.global_position)
		if d < menor:
			menor = d
			melhor = no
	return melhor


func _irmao_perto(raio: float) -> Node3D:
	var candidatos: Array[Node3D] = []
	for no in corpo.get_tree().get_nodes_in_group("filhote_boneco"):
		if no != corpo and (no as Node3D).global_position.distance_to(corpo.global_position) < raio:
			candidatos.append(no)
	return candidatos.pick_random() if not candidatos.is_empty() else null


func _boneco_perto() -> Node3D:
	for no in corpo.get_tree().get_nodes_in_group("construcao"):
		if no.get("tipo") == "boneco" and (no as Node3D).global_position.distance_to(corpo.global_position) < 15.0:
			return no
	return null


func _cama_perto() -> Node3D:
	var melhor: Node3D = null
	var menor := INF
	for no in corpo.get_tree().get_nodes_in_group("construcao"):
		if no.get("tipo") == "cama":
			var d := (no as Node3D).global_position.distance_to(corpo.global_position)
			if d < menor:
				menor = d
				melhor = no
	return melhor


func _toca() -> Vector3:
	var zona := corpo.get_tree().get_first_node_in_group("zona_segura") as Node3D
	return zona.global_position if zona else corpo.global_position


func _raio_toca() -> float:
	var zona := corpo.get_tree().get_first_node_in_group("zona_segura")
	return float(zona.call("get_raio")) if zona else 6.0


func _pai() -> Node3D:
	return corpo.get_tree().get_first_node_in_group("pai") as Node3D


func _mae() -> Node3D:
	return corpo.get_tree().get_first_node_in_group("mae") as Node3D


func _plano(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _ponto_aleatorio(raio: float, minimo := 0.0) -> Vector3:
	var a := randf() * TAU
	return Vector3(cos(a), 0.0, sin(a)) * randf_range(minimo, maxf(raio, minimo + 0.01))
