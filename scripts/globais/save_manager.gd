# =====================================================================
# SaveManager.gd  —  Salvar e carregar o jogo (Módulo 7)
# ---------------------------------------------------------------------
# AUTOLOAD. Fica por ÚLTIMO na lista (depois de TimeManager,
# GravidezManager e FamiliaManager), porque usa todos eles.
#
# O que é salvo (num arquivo JSON, que dá para abrir no Bloco de Notas):
#   - relógio (dia e hora)
#   - gravidez (se está grávida e desde quando)
#   - cada filhote: nome, genética, dom + raridade, fase, idade, atributos
#   - variação da mãe e o estoque de recursos
#   - construções (tipo, posição e giro) — Módulo 8
#   - posição, direção e vida do pai
# O que NÃO é salvo (é recriado ao carregar): Sombras e fontes de recurso.
#
# Teclas:  O = salvar   L = carregar
# Salva sozinho: toda meia-noite e ao fechar a janela do jogo.
#
# Onde fica o arquivo: "user://" é uma pasta do Godot no seu Windows:
#   %APPDATA%\Godot\app_userdata\Familia-do-carai\save_familia.json
# =====================================================================
extends Node

signal jogo_salvo()
signal jogo_carregado()

const CAMINHO := "user://save_familia.json"
const VERSAO := 1
const CENA_MUNDO := "res://cenas/mundo/mundo_teste.tscn"
const CENA_MENU := "res://cenas/ui/menu_principal.tscn"

var _mensagem := ""
var _tempo_mensagem := 0.0


func _ready() -> void:
	# Autosave à meia-noite
	TimeManager.dia_passou.connect(func(_dia): salvar("automático"))


func _process(delta: float) -> void:
	_tempo_mensagem -= delta


func _unhandled_input(event: InputEvent) -> void:
	# O e L só funcionam dentro do mundo (no menu inicial use os botões)
	if not _esta_no_mundo():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_O:
			salvar("manual")
		elif event.keycode == KEY_L:
			carregar()


func _esta_no_mundo() -> bool:
	return get_tree().get_first_node_in_group("pai") != null


# ---------------------------------------------------------------------
# Módulo 13: novo jogo, voltar ao menu, resumo do save
# ---------------------------------------------------------------------

## Começa do zero. apagar_save = true apaga o arquivo de save antigo.
func novo_jogo(apagar_save: bool) -> void:
	if apagar_save and tem_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CAMINHO))
	TimeManager.carregar_minutos(TimeManager.hora_inicial * 60.0)
	TimeManager.velocidade = 1.0
	TimeManager.pausado = false
	GravidezManager.gravida = false
	FamiliaManager.reiniciar()
	Inventario.reiniciar()
	get_tree().paused = false
	get_tree().change_scene_to_file(CENA_MUNDO)


## Salva e volta para o menu inicial.
func voltar_ao_menu() -> void:
	salvar("ao voltar ao menu")
	get_tree().paused = false
	TimeManager.pausado = true
	get_tree().change_scene_to_file(CENA_MENU)


## Ex.: "Dia 5 · 4 membro(s) na família" (para o botão Continuar). "" se não houver save.
func get_resumo_save() -> String:
	if not tem_save():
		return ""
	var dados = JSON.parse_string(FileAccess.get_file_as_string(CAMINHO))
	if typeof(dados) != TYPE_DICTIONARY:
		return "save ilegível"
	var minutos: float = dados["tempo"]["minutos_totais"]
	var dia := int(minutos / TimeManager.MINUTOS_POR_DIA) + 1
	var familia: Dictionary = dados.get("familia", {})
	var membros: Array = familia.get("filhotes", [])
	return "Dia %d · %d membro(s) na família" % [dia, membros.size()]


func _notification(what: int) -> void:
	# Fechou a janela do jogo? Salva antes.
	# (Atenção: parar pelo botão ■ do editor NÃO passa por aqui.)
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _esta_no_mundo():
		salvar("ao fechar")


## Texto curto para o HUD ("Jogo salvo!"), some depois de 3 segundos.
func get_mensagem() -> String:
	return _mensagem if _tempo_mensagem > 0.0 else ""


func tem_save() -> bool:
	return FileAccess.file_exists(CAMINHO)


# ---------------------------------------------------------------------
# SALVAR
# ---------------------------------------------------------------------
func salvar(motivo: String = "manual") -> bool:
	if not _esta_no_mundo():
		return false   # no menu inicial não há jogo em andamento para salvar
	var dados := {
		"versao": VERSAO,
		"tempo": {"minutos_totais": TimeManager.minutos_totais},
		"gravidez": {
			"gravida": GravidezManager.gravida,
			"minuto_da_concepcao": GravidezManager.minuto_da_concepcao,
		},
		"familia": {
			"variacao_mae": FamiliaManager.variacao_mae,
			"estoque": FamiliaManager.estoque.duplicate(),
			"filhotes": FamiliaManager.filhotes.map(func(f): return f.para_dicionario()),
			"construcoes": FamiliaManager.construcoes.duplicate(true),   # Módulo 8
			"mae_energia": FamiliaManager.mae_energia,                    # Módulo 16
			"mae_fome": FamiliaManager.mae_fome,
			"blocos": FamiliaManager.blocos.duplicate(true),               # Módulo 14: construção em grade
		},
		"inventario": Inventario.para_dicionario(),                        # Módulo 14: hotbar e mochila
		"pai": _dados_do_pai(),
	}

	var arquivo := FileAccess.open(CAMINHO, FileAccess.WRITE)
	if arquivo == null:
		_avisar("Erro ao salvar: " + error_string(FileAccess.get_open_error()))
		return false
	arquivo.store_string(JSON.stringify(dados, "\t"))   # "\t" = arquivo bonito, com recuo
	arquivo.close()

	_avisar("Jogo salvo (%s) — %s" % [motivo, TimeManager.get_texto_relogio()])
	print("[Save] Arquivo: ", ProjectSettings.globalize_path(CAMINHO))
	jogo_salvo.emit()
	return true


func _dados_do_pai() -> Dictionary:
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	if pai == null:
		return {}
	var vida := pai.get_node_or_null("Vida") as Vida
	return {
		"x": pai.global_position.x,
		"y": pai.global_position.y,
		"z": pai.global_position.z,
		"giro": pai.rotation.y,
		"vida": vida.atual if vida else 100.0,
	}


# ---------------------------------------------------------------------
# CARREGAR
# ---------------------------------------------------------------------
func carregar() -> bool:
	if not tem_save():
		_avisar("Nenhum jogo salvo ainda (aperte O para salvar).")
		return false

	var dados = JSON.parse_string(FileAccess.get_file_as_string(CAMINHO))
	if typeof(dados) != TYPE_DICTIONARY:
		_avisar("O arquivo de save está estragado e não pôde ser lido.")
		return false

	# 1) Relógio
	TimeManager.carregar_minutos(float(dados["tempo"]["minutos_totais"]))

	# 2) Gravidez
	var grav: Dictionary = dados.get("gravidez", {})
	GravidezManager.gravida = bool(grav.get("gravida", false))
	GravidezManager.minuto_da_concepcao = int(grav.get("minuto_da_concepcao", 0))

	# 3) Família
	var fam: Dictionary = dados.get("familia", {})
	FamiliaManager.variacao_mae = fam.get("variacao_mae", "Vermelha")
	# Módulo 14: o estoque guarda também ferramentas e blocos (todas as chaves)
	FamiliaManager.estoque = {"fruta": 0, "graveto": 0, "pedra": 0, "cristal": 0, "areia": 0}
	var estoque_salvo: Dictionary = fam.get("estoque", {})
	for id in estoque_salvo:
		FamiliaManager.estoque[id] = int(estoque_salvo[id])
	FamiliaManager.blocos = (fam.get("blocos", []) as Array).duplicate(true)
	FamiliaManager.construcoes = (fam.get("construcoes", []) as Array).duplicate(true)
	FamiliaManager.normalizar_construcoes()   # saves antigos: id e nível 1
	FamiliaManager.mae_energia = float(fam.get("mae_energia", 100.0))
	FamiliaManager.mae_fome = float(fam.get("mae_fome", 0.0))
	FamiliaManager.filhotes.clear()
	for ficha in fam.get("filhotes", []):
		FamiliaManager.filhotes.append(DadosFilhote.de_dicionario(ficha))

	# 4) Recarrega a cena: o mundo é montado de novo a partir dos dados acima
	#    (o spawner recria os filhotes, a mãe e os filhotes reaparecem...)
	Inventario.carregar_dicionario(dados.get("inventario", {}))
	var pai_salvo: Dictionary = dados.get("pai", {})
	# Abre a cena do mundo (funciona vindo do menu inicial ou de dentro do próprio mundo)
	TimeManager.pausado = false
	get_tree().paused = false
	get_tree().change_scene_to_file(CENA_MUNDO)
	await get_tree().process_frame   # espera a cena nova ficar pronta
	await get_tree().process_frame

	# 5) Coloca o pai onde ele estava
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	if pai and not pai_salvo.is_empty():
		pai.global_position = Vector3(pai_salvo["x"], pai_salvo["y"], pai_salvo["z"])
		pai.rotation.y = pai_salvo.get("giro", 0.0)
		# Módulo 14: o mundo ganhou relevo — nunca deixa o pai enterrado
		var terreno := get_tree().get_first_node_in_group("terreno")
		if terreno:
			var chao: float = terreno.call("altura_em", pai.global_position.x, pai.global_position.z)
			if pai.global_position.y < chao + 0.1:
				pai.global_position.y = chao + 0.6
		var vida := pai.get_node_or_null("Vida") as Vida
		if vida:
			vida.atual = float(pai_salvo.get("vida", vida.maximo))

	_avisar("Jogo carregado — %s, %d filhote(s)" % [TimeManager.get_texto_relogio(), FamiliaManager.filhotes.size()])
	jogo_carregado.emit()
	return true


func _avisar(texto: String) -> void:
	_mensagem = texto
	_tempo_mensagem = 3.0
	print("[Save] ", texto)
