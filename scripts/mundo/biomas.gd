# =====================================================================
# Biomas.gd  —  Povoa os biomas com os modelos do Poly Haven (Módulo 14)
# ---------------------------------------------------------------------
# Vai num Node3D "Biomas" do mundo (depois do Chao). Usa o Terreno para
# saber a altura e o bioma de cada ponto. Dois tipos de coisa:
#
#   DECORAÇÃO (MultiMeshInstance3D): plantinhas, flores, suculentas,
#     arbustos baixos. Muitas cópias desenhadas de uma vez só (leve!),
#     sem colisão. O mundo é dividido em quadrados de 60 m; cada um só é
#     desenhado até ALCANCE_DECORACAO de distância.
#   OBSTÁCULOS (StaticBody3D com colisão simples): aloés, tocos, rochas,
#     penhascos. Entram no grupo "navegacao" (a família desvia).
#   COLETÁVEIS (fonte_recurso.tscn): madeira, pedra, areia, frutinha e
#     cristal — renascem com o tempo (a cada novo dia e algumas horas
#     depois de esvaziar).
#
# Modelos: res://assets/biomas/modelos/<id>/<id>_1k.gltf (baixados por
# ferramentas/baixar_polyhaven.py; importados com Generate LODs).
# =====================================================================
class_name Biomas
extends Node3D

const PASTA := "res://assets/biomas/modelos/%s/%s_1k.gltf"
const CENA_FONTE := preload("res://cenas/mundo/fonte_recurso.tscn")
const TAM_PEDACO := 60.0
const ALCANCE_DECORACAO := 95.0

# bioma -> [[modelo, quantidade, escala min, escala max], ...]
const DECORACAO := {
	"planicie": [["flower_empodium", 260, 1.0, 1.6], ["shrub_sorrel_01", 120, 1.0, 1.6]],
	"floresta": [["fern_02", 260, 1.4, 2.4], ["shrub_03", 70, 0.9, 1.4], ["shrub_sorrel_01", 90, 1.0, 1.6]],
	"deserto": [["wild_rooibos_bush", 110, 0.8, 1.4]],
	"tundra": [["shrub_sorrel_01", 40, 0.8, 1.2]],
	"praia": [["shrub_sorrel_01", 30, 0.8, 1.2]],
}
# bioma -> [[modelo, quantidade, escala min, escala max, raio da colisão], ...]
const OBSTACULOS := {
	"floresta": [["tree_stump_01", 18, 1.0, 1.5, 0.4], ["tree_stump_02", 14, 1.0, 1.4, 0.4], ["rock_07", 10, 0.8, 1.3, 0.6]],
	"deserto": [["quiver_tree_02", 22, 2.2, 3.2, 0.25], ["dead_quiver_trunk", 12, 1.6, 2.4, 0.25],
		["namaqualand_boulder_04", 16, 0.8, 1.4, 0.9], ["rock_09", 10, 0.8, 1.4, 0.6]],
	"tundra": [["rock_face_01", 12, 1.5, 2.5, 1.6], ["rock_face_02", 12, 1.5, 2.5, 1.6], ["rock_07", 18, 1.0, 1.8, 0.7], ["rock_09", 14, 1.0, 1.8, 0.7]],
	"praia": [["rock_09", 18, 0.7, 1.3, 0.6]],
	"planicie": [["rock_07", 6, 0.6, 1.0, 0.5]],
	"sombrio": [["moon_rock_01", 16, 1.2, 2.2, 0.7], ["moon_rock_02", 14, 1.2, 2.4, 0.7]],
}
# bioma -> [[recurso, quantidade], ...]  (a Planície e a Floresta já têm os do MundoAberto)
const COLETAVEIS := {
	"deserto": [["areia", 12], ["pedra", 8], ["fruta", 3]],
	"praia": [["areia", 14], ["pedra", 4]],
	"tundra": [["pedra", 12], ["cristal", 3], ["graveto", 4]],
	"floresta": [["graveto", 6]],
}

@export var semente := 77

var _rng := RandomNumberGenerator.new()
var _terreno: Node
var _cenas := {}
var _malhas := {}            # modelo -> [[Mesh, Transform3D], ...] (as peças do modelo)
var _pontos := {}            # bioma -> pontos de terra firme daquele bioma (sorteados)


func _ready() -> void:
	add_to_group("biomas")
	_rng.seed = semente
	_povoar.call_deferred()


func _povoar() -> void:
	_terreno = get_tree().get_first_node_in_group("terreno")
	if _terreno == null:
		return
	var t0 := Time.get_ticks_msec()
	_juntar_pontos()
	for bioma in DECORACAO:
		for d in DECORACAO[bioma]:
			_decorar(bioma, d[0], d[1], d[2], d[3])
	for bioma in OBSTACULOS:
		for o in OBSTACULOS[bioma]:
			for i in o[1]:
				var p := _ponto(bioma, 2.5)
				if p != Vector3.INF:
					_obstaculo(o[0], p, _rng.randf_range(o[2], o[3]), o[4])
	for bioma in COLETAVEIS:
		for c in COLETAVEIS[bioma]:
			for i in c[1]:
				var p := _ponto(bioma, 3.0)
				if p != Vector3.INF:
					_coletavel(c[0], p)
	_marcos()
	print("[Biomas] Biomas povoados em %d ms" % (Time.get_ticks_msec() - t0))


## Sorteia milhares de pontos de terra firme e separa por bioma.
func _juntar_pontos() -> void:
	var meio := Terreno.TAMANHO / 2.0 - 4.0
	for i in 26000:
		var x := _rng.randf_range(-meio, meio)
		var z := _rng.randf_range(-meio, meio)
		var b: String = _terreno.call("bioma_em", x, z)
		if b == "agua":
			continue
		var h: float = _terreno.call("altura_em", x, z)
		if h < Terreno.NIVEL_MAR + 0.15 or _terreno.call("eh_riacho", x, z):
			continue
		if not _pontos.has(b):
			_pontos[b] = []
		_pontos[b].append(Vector3(x, h, z))


var _usados: Array = []      # [ponto, raio] de obstáculos/coletáveis (não empilhar)


func _ponto(bioma: String, margem: float) -> Vector3:
	var lista: Array = _pontos.get(bioma, [])
	if lista.is_empty():
		return Vector3.INF
	for _t in 25:
		var p: Vector3 = lista[_rng.randi() % lista.size()]
		if float(_terreno.call("inclinacao_em", p.x, p.z)) > 0.35:
			continue
		# longe da Toca (a clareira fica livre) e dos outros
		if Vector2(p.x - Terreno.CENTRO_TOCA.x, p.z - Terreno.CENTRO_TOCA.y).length() < 16.0:
			continue
		var ok := true
		for u in _usados:
			if Vector2(p.x - u[0].x, p.z - u[0].z).length() < margem + u[1]:
				ok = false
				break
		if ok:
			_usados.append([p, margem])
			return p
	return Vector3.INF


# ---------------------------------------------------------------------
# Modelos
# ---------------------------------------------------------------------
func _cena(modelo: String) -> PackedScene:
	if not _cenas.has(modelo):
		var caminho := PASTA % [modelo, modelo]
		_cenas[modelo] = load(caminho) if ResourceLoader.exists(caminho) else null
	return _cenas[modelo]


## As malhas do modelo (cada variação/peça), com a posição de cada uma.
func _pecas(modelo: String) -> Array:
	if _malhas.has(modelo):
		return _malhas[modelo]
	var pecas: Array = []
	var cena := _cena(modelo)
	if cena:
		var raiz := cena.instantiate() as Node3D
		for mi in raiz.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			# cada peça fica na origem (as variações vêm lado a lado no arquivo)
			var t := _transform_relativo(raiz, m)
			t.origin = Vector3.ZERO
			pecas.append([m.mesh, t])
		raiz.free()
	_malhas[modelo] = pecas
	return pecas


func _transform_relativo(raiz: Node3D, no: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var atual: Node = no
	while atual != null and atual != raiz:
		if atual is Node3D:
			t = (atual as Node3D).transform * t
		atual = atual.get_parent()
	return t


## Decoração: cada peça do modelo vira MultiMeshes (um por quadrado de 60 m).
func _decorar(bioma: String, modelo: String, quantidade: int, esc_min: float, esc_max: float) -> void:
	var pecas := _pecas(modelo)
	var lista: Array = _pontos.get(bioma, [])
	if pecas.is_empty() or lista.is_empty():
		return
	var grupos := {}   # "peça|pedaço" -> [transforms]
	for i in quantidade:
		var p: Vector3 = lista[_rng.randi() % lista.size()]
		if Vector2(p.x - Terreno.CENTRO_TOCA.x, p.z - Terreno.CENTRO_TOCA.y).length() < 9.0:
			continue
		var peca := _rng.randi() % pecas.size()
		var esc := _rng.randf_range(esc_min, esc_max)
		var base: Transform3D = pecas[peca][1]
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * esc) * base.basis, p)
		var chave := "%d|%d|%d" % [peca, floori(p.x / TAM_PEDACO), floori(p.z / TAM_PEDACO)]
		if not grupos.has(chave):
			grupos[chave] = []
		grupos[chave].append(t)
	for chave in grupos:
		var peca := int(chave.split("|")[0])
		var transforms: Array = grupos[chave]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pecas[peca][0]
		mm.instance_count = transforms.size()
		for k in transforms.size():
			mm.set_instance_transform(k, transforms[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = ALCANCE_DECORACAO
		mmi.visibility_range_end_margin = 10.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		add_child(mmi)


## Obstáculo com colisão simples (cilindro) e na navegação.
func _obstaculo(modelo: String, p: Vector3, escala: float, raio: float) -> void:
	var cena := _cena(modelo)
	if cena == null:
		return
	var corpo := StaticBody3D.new()
	corpo.add_to_group("navegacao")
	add_child(corpo)
	corpo.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p - Vector3(0, 0.1, 0))
	var vis := cena.instantiate() as Node3D
	vis.scale = Vector3.ONE * escala
	corpo.add_child(vis)
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = raio * escala
	forma.height = 2.5 * escala
	col.shape = forma
	col.position.y = forma.height / 2.0
	corpo.add_child(col)


func _coletavel(tipo: String, p: Vector3) -> void:
	var f = CENA_FONTE.instantiate()
	f.tipo = tipo
	get_parent().add_child(f)
	f.global_position = p


## Marcos para a bússola.
func _marcos() -> void:
	for par in [["marco_deserto", Terreno.CENTRO_DESERTO], ["marco_tundra", Terreno.CENTRO_TUNDRA]]:
		var m := Marker3D.new()
		m.add_to_group(par[0])
		add_child(m)
		m.global_position = Vector3(par[1].x, float(_terreno.call("altura_em", par[1].x, par[1].y)), par[1].y)
