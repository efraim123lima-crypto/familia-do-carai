# =====================================================================
# Blocos.gd  —  Construção em grade estilo Minecraft (Módulo 14)
# ---------------------------------------------------------------------
# Vai num Node3D "Blocos" do mundo. Com um BLOCO ou CONSTRUÇÃO na mão
# (hotbar), aparece uma PRÉVIA transparente (verde = pode, vermelha = não)
# presa numa grade de 1 m x 1 m:
#   - mirando no chão: o bloco fica em cima do chão
#   - mirando num bloco: encaixa na face que você mira (ao lado/em cima)
# [Clique esquerdo] coloca (gasta 1 item)   [Botão direito] quebra o bloco
# mirado e devolve o item. [Rodinha] continua trocando o item da hotbar.
#
# Formas (Catalogo.ITENS[...]["forma"]):
#   cubo   -> 1 x 1 x 1 m
#   piso   -> 1 x 0,2 x 1 m no fundo da célula (em cima da água = PONTE)
#   parede -> 1 m x 2 m x 0,2 m, virada para onde o pai olha (ocupa 2 células)
# Fogueira e Cama viram as construções do Módulo 8 (com luz, cura etc.).
#
# Os blocos ficam em FamiliaManager.blocos (vão no save) e entram no grupo
# "navegacao": a malha de navegação é refeita e a família anda por cima
# (pontes!) e desvia das paredes.
# =====================================================================
class_name Blocos
extends Node3D

const ALCANCE := 7.0
const COR_OK := Color(0.35, 1.0, 0.45, 0.5)
const COR_NAO := Color(1.0, 0.25, 0.2, 0.5)

var _corpos := {}            # "x,y,z" -> StaticBody3D
var _fantasma: MeshInstance3D
var _mat_fantasma: StandardMaterial3D
var _alvo := {}              # {"celula": Vector3i, "ok": bool, "motivo": String}
var _malhas := {}            # tipo -> Mesh
var _materiais := {}         # tipo -> Material
var _aviso := ""
var _aviso_ate := 0


func _ready() -> void:
	add_to_group("blocos_mundo")
	_mat_fantasma = StandardMaterial3D.new()
	_mat_fantasma.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_fantasma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_fantasma.no_depth_test = false
	_mat_fantasma.emission_enabled = true          # brilha um pouco: dá para ver na grama
	_mat_fantasma.emission_energy_multiplier = 0.6
	_fantasma = MeshInstance3D.new()
	_fantasma.material_override = _mat_fantasma
	_fantasma.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fantasma.visible = false
	add_child(_fantasma)
	FamiliaManager.blocos_mudaram.connect(_reconstruir)
	_reconstruir()


static func chave(c: Vector3i) -> String:
	return "%d,%d,%d" % [c.x, c.y, c.z]


static func forma_de(tipo: String) -> String:
	return Catalogo.info_item(tipo).get("forma", "cubo")


## O item da mão é algo que se coloca na grade?
static func eh_colocavel(id: String) -> bool:
	return Catalogo.info_item(id).get("tipo", "") in ["bloco", "construcao"]


# ---------------------------------------------------------------------
# Prévia (todo quadro)
# ---------------------------------------------------------------------
func _process(_delta: float) -> void:
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	var item := Inventario.item_selecionado()
	if pai == null or not eh_colocavel(item) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_fantasma.visible = false
		_alvo = {}
		return
	_alvo = _calcular_alvo(pai, item)
	if _alvo.is_empty():
		_fantasma.visible = false
		return
	_fantasma.visible = true
	_fantasma.mesh = _malha(item)
	_fantasma.global_transform = _transform_bloco(item, _alvo["celula"], _alvo["giro"])
	_mat_fantasma.albedo_color = COR_OK if _alvo["ok"] else COR_NAO
	_mat_fantasma.emission = _mat_fantasma.albedo_color


func get_aviso() -> String:
	if Time.get_ticks_msec() < _aviso_ate:
		return _aviso
	if not _alvo.is_empty() and not _alvo["ok"]:
		return "Não dá para colocar aqui: " + str(_alvo["motivo"])
	return ""


func _avisar(t: String) -> void:
	_aviso = t
	_aviso_ate = Time.get_ticks_msec() + 2500


## Raio da câmera do pai: acha a célula onde o bloco iria.
func _calcular_alvo(pai: Node3D, item: String) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var origem := cam.global_position
	var fim := origem - cam.global_basis.z * ALCANCE
	var consulta := PhysicsRayQueryParameters3D.create(origem, fim)
	consulta.exclude = [(pai as CollisionObject3D).get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(consulta)
	if r.is_empty():
		return {}
	var ponto: Vector3 = r["position"]
	var normal: Vector3 = r["normal"]
	var celula: Vector3i
	var batido = r["collider"]
	if batido is Node and (batido as Node).has_meta("celula"):
		# encaixa na face do bloco mirado
		var c: Vector3i = (batido as Node).get_meta("celula")
		var n := Vector3i(roundi(normal.x), roundi(normal.y), roundi(normal.z))
		if absf(normal.y) > 0.7:
			n = Vector3i(0, signi(roundi(normal.y)), 0)
		celula = c + n
	else:
		# chão (terreno, pedra...): a célula fica em cima do ponto
		var p := ponto + normal * 0.05
		celula = Vector3i(floori(p.x), floori(ponto.y + 0.35), floori(p.z))
	# a parede vira para o lado que o pai olha (passos de 90°)
	var frente := -cam.global_basis.z
	var giro := 0 if absf(frente.z) >= absf(frente.x) else 1
	var motivo := _motivo_invalido(item, celula, pai)
	return {"celula": celula, "giro": giro, "ok": motivo == "", "motivo": motivo}


func _motivo_invalido(item: String, celula: Vector3i, pai: Node3D) -> String:
	if Inventario.quantidade(item) <= 0:
		return "acabou o item"
	if FamiliaManager.achar_bloco(celula) >= 0:
		return "já tem um bloco aqui"
	if forma_de(item) == "parede" and FamiliaManager.achar_bloco(celula + Vector3i(0, 1, 0)) >= 0:
		return "sem espaço para a parede"
	var info := Catalogo.info_item(item)
	if info.get("tipo", "") == "construcao":
		var tipo_c: String = info["construcao"]
		var lim := int(Catalogo.CONSTRUCOES[tipo_c].get("limite", 99))
		if FamiliaManager.contar_construcoes(tipo_c) >= lim:
			return "limite de %d %s" % [lim, Catalogo.CONSTRUCOES[tipo_c]["nome"]]
		return ""
	# não prender o pai dentro do bloco
	var centro := Vector3(celula) + Vector3(0.5, 0.5, 0.5)
	var pe := pai.global_position
	if forma_de(item) != "piso" and absf(centro.x - pe.x) < 0.85 and absf(centro.z - pe.z) < 0.85 \
			and centro.y > pe.y - 0.6 and centro.y < pe.y + 2.2:
		return "você está no caminho"
	return ""


# ---------------------------------------------------------------------
# Ações do pai
# ---------------------------------------------------------------------
## Clique esquerdo com bloco/construção na mão. true = usou o clique.
func colocar_da_mao() -> bool:
	var item := Inventario.item_selecionado()
	if not eh_colocavel(item):
		return false
	if _alvo.is_empty():
		return true
	if not _alvo["ok"]:
		_avisar("Não dá para colocar aqui: " + str(_alvo["motivo"]))
		return true
	var info := Catalogo.info_item(item)
	var celula: Vector3i = _alvo["celula"]
	if info.get("tipo", "") == "construcao":
		if FamiliaManager.gastar_recurso(item, 1):
			var pos := Vector3(celula) + Vector3(0.5, 0.0, 0.5)
			FamiliaManager.construir(info["construcao"], pos, _alvo["giro"] * PI / 2.0)
	elif FamiliaManager.colocar_bloco(item, celula, int(_alvo["giro"])):
		_tocar("construir")
	return true


## Botão direito: quebra o bloco mirado (devolve o item). true = quebrou.
func quebrar_mirado() -> bool:
	var cam := get_viewport().get_camera_3d()
	var pai := get_tree().get_first_node_in_group("pai") as CollisionObject3D
	if cam == null or pai == null:
		return false
	var consulta := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * ALCANCE)
	consulta.exclude = [pai.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(consulta)
	if r.is_empty() or not (r["collider"] is Node) or not (r["collider"] as Node).has_meta("celula"):
		return false
	var tipo := FamiliaManager.quebrar_bloco((r["collider"] as Node).get_meta("celula"))
	if tipo != "":
		_avisar("+1 %s" % Catalogo.nome_item(tipo))
		_tocar("coleta")
	return tipo != ""


func _tocar(som: String) -> void:
	var s := get_node_or_null("/root/SomManager")
	if s:
		s.call("tocar", som)


# ---------------------------------------------------------------------
# Blocos 3D
# ---------------------------------------------------------------------
func _reconstruir() -> void:
	var vistos := {}
	for b in FamiliaManager.blocos:
		var c := Vector3i(int(b["x"]), int(b["y"]), int(b["z"]))
		var k := chave(c)
		vistos[k] = true
		if not _corpos.has(k):
			_corpos[k] = _criar_corpo(str(b["tipo"]), c, int(b.get("giro", 0)))
	for k in _corpos.keys():
		if not vistos.has(k):
			(_corpos[k] as Node).queue_free()
			_corpos.erase(k)


func _criar_corpo(tipo: String, c: Vector3i, giro: int) -> StaticBody3D:
	var corpo := StaticBody3D.new()
	corpo.add_to_group("navegacao")
	corpo.add_to_group("bloco")
	corpo.set_meta("celula", c)
	corpo.set_meta("tipo", tipo)
	add_child(corpo)
	corpo.global_transform = _transform_bloco(tipo, c, giro)
	var mi := MeshInstance3D.new()
	mi.mesh = _malha(tipo)
	mi.material_override = _material(tipo)
	corpo.add_child(mi)
	var col := CollisionShape3D.new()
	var caixa := BoxShape3D.new()
	caixa.size = (_malha(tipo) as BoxMesh).size
	col.shape = caixa
	corpo.add_child(col)
	return corpo


## Onde o CENTRO da malha fica (a malha é uma caixa centrada).
func _transform_bloco(tipo: String, c: Vector3i, giro: int) -> Transform3D:
	var base := Vector3(c) + Vector3(0.5, 0.0, 0.5)
	var forma := forma_de(tipo)
	var altura := 1.0
	if forma == "piso":
		altura = 0.2
	elif forma == "parede":
		altura = 2.0
	var b := Basis(Vector3.UP, giro * PI / 2.0)
	if Catalogo.info_item(tipo).get("tipo", "") == "construcao":
		altura = 1.0
	return Transform3D(b, base + Vector3(0, altura / 2.0, 0))


func _malha(tipo: String) -> Mesh:
	if _malhas.has(tipo):
		return _malhas[tipo]
	var m := BoxMesh.new()
	match forma_de(tipo):
		"piso":
			m.size = Vector3(1.0, 0.2, 1.0)
		"parede":
			m.size = Vector3(1.0, 2.0, 0.2)
		_:
			m.size = Vector3.ONE
	if Catalogo.info_item(tipo).get("tipo", "") == "construcao":
		m.size = Vector3(1.0, 1.0, 1.0)
	_malhas[tipo] = m
	return m


func _material(tipo: String) -> Material:
	if _materiais.has(tipo):
		return _materiais[tipo]
	var info := Catalogo.info_item(tipo)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = info.get("cor", Color.WHITE) if not info.has("textura") else Color(1, 1, 1)
	var caminho: String = info.get("textura", "")
	if caminho != "" and ResourceLoader.exists(caminho):
		mat.albedo_texture = load(caminho)
		mat.uv1_triplanar = true          # textura em todas as faces, sem esticar
		mat.uv1_scale = Vector3.ONE * 0.5
		var normal := caminho.replace("_cor.", "_normal.")
		if ResourceLoader.exists(normal):
			mat.normal_enabled = true
			mat.normal_texture = load(normal)
	mat.roughness = 0.9
	_materiais[tipo] = mat
	return mat
