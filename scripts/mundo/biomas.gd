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

# Os modelos do Poly Haven vêm em tamanhos MUITO diferentes (rock_09 tem 7 cm,
# rock_face_01 tem 5 m). Por isso as tabelas dão o TAMANHO FINAL em metros:
# cada modelo é medido e escalado até ele.
# bioma -> [[modelo, quantidade, altura min (m), altura max (m)], ...]
const DECORACAO := {
	"planicie": [["flower_empodium", 320, 0.3, 0.5], ["shrub_03", 90, 0.5, 0.9], ["shrub_sorrel_01", 140, 0.25, 0.4]],
	"floresta": [["fern_02", 300, 0.5, 0.9], ["shrub_03", 110, 0.6, 1.1], ["shrub_sorrel_01", 120, 0.25, 0.4]],
	"deserto": [["wild_rooibos_bush", 130, 0.6, 1.1], ["rock_09", 90, 0.15, 0.35]],
	"tundra": [["rock_09", 120, 0.2, 0.5], ["rock_07", 60, 0.2, 0.45]],
	"praia": [["rock_09", 70, 0.15, 0.4]],
	"sombrio": [["moon_rock_02", 90, 0.15, 0.45]],
}
# bioma -> [[modelo, quantidade, tamanho min (m), tamanho max (m), quanto enterra (0-1)], ...]
#   tamanho = a MAIOR medida do modelo (largura ou altura)
const OBSTACULOS := {
	"floresta": [["tree_stump_01", 18, 1.0, 1.6, 0.1], ["tree_stump_02", 14, 1.0, 1.5, 0.1], ["rock_07", 12, 0.9, 1.8, 0.2]],
	"deserto": [["quiver_tree_02", 24, 3.5, 5.0, 0.03], ["dead_quiver_trunk", 12, 2.8, 4.2, 0.05],
		["namaqualand_boulder_04", 16, 1.4, 2.8, 0.2], ["rock_09", 10, 0.9, 1.6, 0.25]],
	# (rock_face_01/02 são lascas de paredão: deitadas no chão pareciam lajes soltas)
	"tundra": [["namaqualand_boulder_04", 16, 2.0, 4.0, 0.3], ["rock_07", 22, 1.2, 2.8, 0.25], ["rock_09", 16, 1.0, 2.2, 0.25]],
	"praia": [["rock_09", 18, 0.8, 1.5, 0.25], ["rock_07", 10, 0.9, 1.6, 0.25]],
	"planicie": [["rock_07", 6, 0.8, 1.3, 0.2]],
	"sombrio": [["moon_rock_01", 16, 1.0, 2.0, 0.2], ["moon_rock_02", 14, 1.0, 2.2, 0.2]],
}
## Abaixo deste tamanho (m) o obstáculo não ganha colisão (é só enfeite, dá para passar).
const TAMANHO_COM_COLISAO := 0.9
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
		var base: Transform3D = pecas[peca][1]
		var caixa: AABB = base * (pecas[peca][0] as Mesh).get_aabb()
		var esc := _rng.randf_range(esc_min, esc_max) / maxf(caixa.size.y, 0.01)   # altura final em metros
		var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * esc) * base.basis
		# apoia a base da peça no chão (um pouquinho enterrada)
		var t := Transform3D(b, p - Vector3(0, caixa.position.y * esc + 0.02, 0))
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


## Medida do modelo inteiro (AABB de todas as peças, no espaço do modelo).
var _medidas := {}


func _medida(modelo: String) -> AABB:
	if _medidas.has(modelo):
		return _medidas[modelo]
	var caixa := AABB()
	var primeira := true
	var cena := _cena(modelo)
	if cena:
		var raiz := cena.instantiate() as Node3D
		for mi in raiz.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = _transform_relativo(raiz, mi as Node3D) * (mi as MeshInstance3D).get_aabb()
			caixa = a if primeira else caixa.merge(a)
			primeira = false
		raiz.free()
	_medidas[modelo] = caixa
	return caixa


## Obstáculo do tamanho pedido (m), apoiado no ponto MAIS BAIXO do chão embaixo
## dele (não flutua em encosta) e um pouco enterrado. Colisão = tamanho real.
func _obstaculo(modelo: String, p: Vector3, tamanho: float, enterrar: float) -> void:
	var cena := _cena(modelo)
	var caixa := _medida(modelo)
	if cena == null or caixa.size == Vector3.ZERO:
		return
	var esc := tamanho / maxf(caixa.size.x, maxf(caixa.size.y, caixa.size.z))
	var largura := maxf(caixa.size.x, caixa.size.z) * esc
	var altura := caixa.size.y * esc
	# chão mais baixo dentro da "pegada" do modelo
	var chao := p.y
	for k in 8:
		var a := k * TAU / 8.0
		var q := p + Vector3(cos(a), 0, sin(a)) * largura * 0.45
		chao = minf(chao, float(_terreno.call("altura_em", q.x, q.z)))
	var corpo := StaticBody3D.new()
	add_child(corpo)
	corpo.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(p.x, chao - altura * enterrar, p.z))
	var vis := cena.instantiate() as Node3D
	vis.scale = Vector3.ONE * esc
	# centraliza em x/z e põe a BASE do modelo no y = 0 do corpo
	var centro := caixa.get_center()
	vis.position = -Vector3(centro.x, caixa.position.y, centro.z) * esc
	corpo.add_child(vis)
	if tamanho < TAMANHO_COM_COLISAO:
		return   # pedrinha: só enfeite
	corpo.add_to_group("navegacao")
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = largura * 0.4
	forma.height = altura
	col.shape = forma
	col.position.y = altura / 2.0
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
