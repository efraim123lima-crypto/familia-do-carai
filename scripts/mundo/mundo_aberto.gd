# =====================================================================
# MundoAberto.gd  —  Mapa sandbox em 3 zonas (Módulo 14)
# ---------------------------------------------------------------------
# Vai num Node3D da cena do mundo. Monta, por código, ao começar:
#
#   CLAREIRA DA TOCA (centro, Área Segura): fogueira, ESTOQUE (onde a
#     família e os minions entregam o que colhem) e a área de descanso.
#     Inimigos não entram (é a ZonaSegura).
#   BOSQUE DE COLETA (anel em volta da clareira): árvores, arbustos de
#     frutinhas, pilhas de madeira e pedras. Tudo renasce a cada novo dia.
#   FLORESTA DENSA (a oeste, Terreno.CENTRO_FLORESTA): pinheiros, abetos e
#     carvalhos bem juntos, samambaias, pedras com musgo e troncos caídos.
#     Tem madeira e pedra para colher. (O Deserto, a Tundra, as praias e as
#     plantas de enfeite ficam em Biomas.gd.)
#   TERRAS SOMBRIAS (nas ILHAS SOMBRIAS, no mar ao norte): névoa roxa densa, chão escuro,
#     armadilhas de espinhos, cristais, ninhos de Sombras (ZonaPerigosa)
#     e o ALTAR DA SOMBRA ANCIÃ (onde ela desperta na Lua Cheia).
#
# As árvores e o altar entram no grupo "navegacao": a malha de navegação
# desvia deles. Marcos (grupos) para a bússola: "marco_toca",
# "marco_sombrio", "marco_pinheiral" e as fontes de recurso ("fonte_recurso").
# =====================================================================
class_name MundoAberto
extends Node3D

const CENA_FONTE := preload("res://cenas/mundo/fonte_recurso.tscn")
## Pacote de carvalhos (um nó por árvore, base no chão, em metros).
const CARVALHOS := "res://assets/modelos/natureza/carvalhos.glb"
## [nome do nó, escala mínima, escala máxima, chance] — Bosque
const ARVORES_BOSQUE := [
	["carvalho_medio_1", 0.55, 0.8, 3.0],
	["carvalho_medio_2", 0.55, 0.8, 3.0],
	["carvalho_medio_3", 0.5, 0.7, 2.0],
	["carvalho_pequeno_1", 0.8, 1.1, 2.0],
	["carvalho_pequeno_2", 0.8, 1.1, 2.0],
	["carvalho_outono", 0.26, 0.34, 0.6],
]
## Pinheiros, abetos e plantas do chão (um nó por modelo, base no chão).
const PINHEIROS := "res://assets/modelos/natureza/pinheiros.glb"
## [nome do nó, escala mínima, escala máxima, chance] — Floresta de Pinheiros
const ARVORES_PINHEIRAL := [
	["pinheiro_1", 0.5, 0.65, 2.0],
	["pinheiro_2", 0.5, 0.65, 2.0],
	["pinheiro_3", 0.5, 0.65, 2.0],
	["abeto_1", 0.5, 0.65, 2.0],
	["abeto_2", 0.5, 0.65, 2.0],
	["abeto_3", 0.5, 0.65, 2.0],
	["pinheiro_jovem_1", 0.55, 0.75, 1.5],
	["pinheiro_jovem_2", 0.55, 0.75, 1.5],
	["abeto_jovem_1", 0.55, 0.75, 1.5],
	# árvores frondosas no meio (Floresta Densa = mista)
	["carvalho_medio_1", 0.6, 0.85, 2.0],
	["carvalho_medio_2", 0.6, 0.85, 2.0],
	["carvalho_medio_3", 0.55, 0.75, 1.5],
]
const TEX_TOCA := preload("res://assets/texturas/biomas/chao_toca.png")
const TEX_TOCA_N := preload("res://assets/texturas/biomas/chao_toca_normal.png")

@export_group("Clareira da Toca")
@export var centro_toca := Vector3(0, 0, 3)
@export var raio_clareira := 11.0

@export_group("Bosque de Coleta")
@export var raio_bosque_min := 13.0
@export var raio_bosque_max := 34.0
@export var arvores := 46
@export var arbustos_fruta := 12
@export var pilhas_madeira := 9
@export var pedras := 6

@export_group("Floresta de Pinheiros")
## Centro da Floresta de Pinheiros (a oeste = -X).
@export var centro_pinheiral := Vector3(Terreno.CENTRO_FLORESTA.x, 0, Terreno.CENTRO_FLORESTA.y)
@export var raio_pinheiral := 52.0
@export var pinheiros := 150
@export var samambaias := 90

@export_group("Terras Sombrias")
## Centro das Terras Sombrias (fica longe, ao norte = -Z).
@export var centro_sombrio := Vector3(Terreno.CENTRO_ILHA.x, 0, Terreno.CENTRO_ILHA.y)
@export var raio_sombrio := 22.0
@export var armadilhas := 10
@export var cristais_extra := 5
@export var semente := 1407

var _rng := RandomNumberGenerator.new()
var _modelos_arvore := {}   # nome -> Node3D (molde, duplicado em cada árvore)
var _ocupados: Array = []   # [posição, raio] já usados (não empilhar coisas)


func _ready() -> void:
	add_to_group("mundo_aberto")
	_rng.seed = semente
	_carregar_pacote(CARVALHOS)
	_carregar_pacote(PINHEIROS)
	_ocupados.append([Vector3.ZERO, 2.0])         # caixa laranja
	_ocupados.append([centro_toca, raio_clareira])   # a clareira fica livre
	_montar_clareira()
	_montar_bosque.call_deferred()
	_montar_terras_sombrias.call_deferred()
	_montar_pinheiral.call_deferred()


# =====================================================================
# Clareira
# =====================================================================
func _montar_clareira() -> void:
	var marco := Marker3D.new()
	marco.name = "MarcoToca"
	marco.add_to_group("marco_toca")
	add_child(marco)
	marco.global_position = centro_toca
	# Chão de terra batida da clareira (some aos poucos na grama do Bosque)
	_chao_zona(centro_toca, raio_clareira + 2.5, raio_clareira - 2.5, TEX_TOCA, TEX_TOCA_N, 4.0)
	# Fogueira central (decoração com luz)
	var fogo := Node3D.new()
	fogo.name = "FogueiraDaClareira"
	add_child(fogo)
	fogo.global_position = centro_toca + Vector3(-3.0, 0, 2.0)
	for i in 8:
		var a := i * TAU / 8.0
		_forma(fogo, _esfera(0.16), Vector3(cos(a) * 0.5, 0.08, sin(a) * 0.5), _mat(Color(0.45, 0.45, 0.48)))
	for i in 3:
		var a := i * TAU / 3.0
		_forma(fogo, _cilindro(0.06, 0.08, 0.8), Vector3(cos(a) * 0.15, 0.2, sin(a) * 0.15), _mat(Color(0.35, 0.22, 0.12)),
				Vector3(sin(a) * 1.2, 0, -cos(a) * 1.2))
	_forma(fogo, _cilindro(0.0, 0.25, 0.6), Vector3(0, 0.4, 0), _mat_brilho(Color(1.0, 0.5, 0.12)))
	_forma(fogo, _cilindro(0.0, 0.15, 0.45), Vector3(0.08, 0.35, 0.05), _mat_brilho(Color(1.0, 0.85, 0.3)))
	var luz := LuzTremulante.new()
	luz.light_color = Color(1.0, 0.6, 0.25)
	luz.energia_min = 1.8
	luz.energia_max = 2.8
	luz.alcance = 9.0
	luz.position.y = 1.0
	fogo.add_child(luz)
	# Estoque (para onde vão as coisas colhidas)
	var estoque := EstoqueToca.new()
	estoque.name = "EstoqueDaToca"
	add_child(estoque)
	estoque.global_position = centro_toca + Vector3(3.0, 0, 1.5)
	_ocupados.append([fogo.global_position, 1.5])


# =====================================================================
# Bosque de Coleta
# =====================================================================
func _ponto_bosque(margem: float) -> Vector3:
	for _t in 60:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(raio_bosque_min, raio_bosque_max)
		var p := centro_toca + Vector3(cos(ang) * r, 0, sin(ang) * r)
		# não invade o caminho das Terras Sombrias (ao norte)
		if p.z < centro_sombrio.z + raio_sombrio + 4.0:
			continue
		if _livre(p, margem):
			return p
	return Vector3.INF


## O ponto na altura do chão (o mundo tem relevo).
func _no_chao(p: Vector3) -> Vector3:
	var t := get_tree().get_first_node_in_group("terreno")
	if t:
		p.y = t.call("altura_em", p.x, p.z)
	return p


## Dá para pôr algo aqui? (nem na água, nem no riacho, nem em encosta forte)
func _terra_firme(p: Vector3) -> bool:
	var t := get_tree().get_first_node_in_group("terreno")
	if t == null:
		return true
	return float(t.call("altura_em", p.x, p.z)) > Terreno.NIVEL_MAR + 0.4 and not t.call("eh_riacho", p.x, p.z) 			and float(t.call("inclinacao_em", p.x, p.z)) < 0.3


func _livre(p: Vector3, margem: float) -> bool:
	if not _terra_firme(p):
		return false
	for o in _ocupados:
		if Vector2(p.x - o[0].x, p.z - o[0].z).length() < margem + o[1]:
			return false
	return true


func _montar_bosque() -> void:
	for i in arvores:
		var p := _ponto_bosque(1.6)
		if p != Vector3.INF:
			_arvore(p, _rng.randf_range(0.8, 1.35))
			_ocupados.append([p, 1.2])
	for par in [["fruta", arbustos_fruta], ["graveto", pilhas_madeira], ["pedra", pedras]]:
		for i in par[1]:
			var p := _ponto_bosque(2.0)
			if p != Vector3.INF:
				_fonte(par[0], p)
				_ocupados.append([p, 1.5])


## Carrega um pacote .glb de árvores/plantas: cada nó filho vira um "molde".
func _carregar_pacote(caminho: String) -> void:
	var cena: PackedScene = load(caminho) if ResourceLoader.exists(caminho) else null
	if cena == null:
		return
	var molde := cena.instantiate()
	# Folhas: recorte (alpha scissor) em vez de mistura — mais leve e sem
	# erros de ordem; as duas faces visíveis e um pouco de luz "por trás".
	for mi in molde.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				var novo := mat.duplicate() as StandardMaterial3D
				novo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				novo.alpha_scissor_threshold = 0.45
				novo.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				novo.cull_mode = BaseMaterial3D.CULL_DISABLED
				novo.backlight_enabled = true
				novo.backlight = Color(0.25, 0.3, 0.12)
				m.set_surface_override_material(i, novo)
	for filho in molde.get_children():
		_modelos_arvore[String(filho.name)] = filho
	molde.set_meta("guardado", true)
	add_child(molde)            # fica escondido, só para duplicar
	(molde as Node3D).visible = false


## Uma árvore de um pacote (duplicada do molde), com tronco que bloqueia a passagem.
func _carvalho(nome: String, p: Vector3, escala: float, raio_tronco: float) -> bool:
	var molde: Node3D = _modelos_arvore.get(nome)
	if molde == null:
		return false
	var corpo := StaticBody3D.new()
	corpo.add_to_group("navegacao")
	add_child(corpo)
	corpo.global_position = _no_chao(p)
	corpo.rotation.y = _rng.randf() * TAU
	var arvore := molde.duplicate() as Node3D
	arvore.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * escala), Vector3.ZERO)
	corpo.add_child(arvore)
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = raio_tronco
	forma.height = 3.0
	col.shape = forma
	col.position.y = 1.5
	corpo.add_child(col)
	return true


## Árvore do Bosque: um carvalho sorteado (ou a árvore simples, sem o pacote).
func _arvore(p: Vector3, tam: float) -> void:
	if not _modelos_arvore.is_empty():
		var total := 0.0
		for a in ARVORES_BOSQUE:
			total += float(a[3])
		var sorteio := _rng.randf() * total
		for a in ARVORES_BOSQUE:
			sorteio -= float(a[3])
			if sorteio <= 0.0:
				if _carvalho(a[0], p, _rng.randf_range(a[1], a[2]), 0.3):
					return
				break
	var corpo := StaticBody3D.new()
	corpo.add_to_group("navegacao")
	add_child(corpo)
	corpo.global_position = _no_chao(p)
	corpo.rotation.y = _rng.randf() * TAU
	var tronco := _mat(Color(0.36, 0.24, 0.14))
	_forma(corpo, _cilindro(0.14 * tam, 0.22 * tam, 2.4 * tam), Vector3(0, 1.2 * tam, 0), tronco)
	var verde := _mat(Color(0.18 + _rng.randf() * 0.08, 0.42 + _rng.randf() * 0.12, 0.18))
	_forma(corpo, _esfera(1.15 * tam), Vector3(0, 2.7 * tam, 0), verde, Vector3(1, 0.85, 1))
	_forma(corpo, _esfera(0.8 * tam), Vector3(0.45 * tam, 3.2 * tam, 0.2 * tam), verde)
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = 0.25 * tam
	forma.height = 2.4 * tam
	col.shape = forma
	col.position.y = 1.2 * tam
	corpo.add_child(col)


func _fonte(tipo: String, p: Vector3) -> Node3D:
	var f = CENA_FONTE.instantiate()
	f.tipo = tipo
	get_parent().add_child(f)
	f.global_position = _no_chao(p)
	return f


# =====================================================================
# Floresta de Pinheiros
# =====================================================================
func _ponto_pinheiral(r_min: float, r_max: float, margem: float) -> Vector3:
	for _t in 40:
		var ang := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(r_min * r_min, r_max * r_max))   # espalha por igual
		var p := centro_pinheiral + Vector3(cos(ang) * r, 0, sin(ang) * r)
		if _livre(p, margem):
			return p
	return Vector3.INF


func _sorteia(lista: Array) -> Array:
	var total := 0.0
	for a in lista:
		total += float(a[3])
	var sorteio := _rng.randf() * total
	for a in lista:
		sorteio -= float(a[3])
		if sorteio <= 0.0:
			return a
	return lista[0]


## Enfeite sem colisão (samambaia, tapete de agulhas): só a malha.
func _enfeite(nome: String, p: Vector3, escala: float) -> void:
	var molde: Node3D = _modelos_arvore.get(nome)
	if molde == null:
		return
	var e := molde.duplicate() as Node3D
	add_child(e)
	e.global_transform = Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * escala), _no_chao(p))
	for mi in e.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _montar_pinheiral() -> void:
	var marco := Marker3D.new()
	marco.name = "MarcoPinheiral"
	marco.add_to_group("marco_pinheiral")
	add_child(marco)
	marco.global_position = centro_pinheiral
	# (o chão de agulhas agora é pintado pelo shader do terreno)
	if not _modelos_arvore.has("pinheiro_1"):
		return   # sem o pacote: fica só o chão
	# árvores altas (bem juntas, floresta fechada; o miolo fica mais aberto)
	for i in pinheiros:
		var p := _ponto_pinheiral(3.0, raio_pinheiral + 3.0, 1.8)
		if p == Vector3.INF:
			continue
		var a := _sorteia(ARVORES_PINHEIRAL)
		if _carvalho(a[0], p, _rng.randf_range(a[1], a[2]), 0.32):
			_ocupados.append([p, 1.0])
	# troncos caídos e pedras com musgo (bloqueiam a passagem)
	for i in 18:
		var p := _ponto_pinheiral(2.0, raio_pinheiral, 2.2)
		if p != Vector3.INF:
			var nome: String = ["tronco_caido", "arvore_caida", "pedra_musgo_1", "pedra_musgo_2", "pedra_musgo_3"][i % 5]
			# (as peças do chão vêm pequenas no pacote: aqui ficam no tamanho certo)
			var esc := _rng.randf_range(4.0, 5.5) if nome.begins_with("pedra") else (4.0 if nome == "tronco_caido" else 1.5)
			if _carvalho(nome, p, esc, 0.45 if nome.begins_with("pedra") else 0.3):
				_ocupados.append([p, 1.3])
	# recursos: madeira (gravetos de pinheiro) e pedra
	for par in [["graveto", 12], ["pedra", 5], ["fruta", 6]]:
		for i in par[1]:
			var p := _ponto_pinheiral(2.0, raio_pinheiral - 2.0, 1.8)
			if p != Vector3.INF:
				_fonte(par[0], p)
				_ocupados.append([p, 1.4])
	# chão: samambaias (enfeite, sem colisão)
	for i in samambaias:
		var p := _ponto_pinheiral(0.0, raio_pinheiral + 5.0, 0.2)
		if p != Vector3.INF:
			_enfeite("samambaia_%d" % (1 + i % 4), p, _rng.randf_range(3.0, 4.5))


# =====================================================================
# Terras Sombrias
# =====================================================================
func _montar_terras_sombrias() -> void:
	var marco := Marker3D.new()
	marco.name = "MarcoSombrio"
	marco.add_to_group("marco_sombrio")
	add_child(marco)
	marco.global_position = centro_sombrio
	# chão rochoso escuro com rachaduras roxas e névoa roxa densa (FogVolume)
	# (o chão escuro da ilha é pintado pelo shader do terreno)
	var nevoa := FogVolume.new()
	nevoa.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	nevoa.size = Vector3((raio_sombrio + 8.0) * 2.0, 9.0, (raio_sombrio + 8.0) * 2.0)
	var mat_nevoa := FogMaterial.new()
	mat_nevoa.density = 0.11
	mat_nevoa.albedo = Color(0.45, 0.35, 0.55)
	mat_nevoa.emission = Color(0.06, 0.02, 0.09)
	mat_nevoa.edge_fade = 0.4
	nevoa.material = mat_nevoa
	add_child(nevoa)
	nevoa.global_position = centro_sombrio + Vector3(0, 2.0, 0)
	_ligar_nevoa_volumetrica()
	# árvores mortas
	for i in 14:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(raio_sombrio * 0.45, raio_sombrio + 4.0)
		var p := centro_sombrio + Vector3(cos(ang) * r, 0, sin(ang) * r)
		if _livre(p, 1.5):
			_arvore_morta(p)
			_ocupados.append([p, 1.0])
	# cristais mágicos espalhados (além dos das zonas perigosas)
	for i in cristais_extra:
		for _t in 30:
			var ang := _rng.randf() * TAU
			var p := centro_sombrio + Vector3(cos(ang), 0, sin(ang)) * _rng.randf_range(6.0, raio_sombrio)
			if _livre(p, 2.0):
				_fonte("cristal", p)
				_ocupados.append([p, 1.2])
				break
	# armadilhas de espinhos
	for i in armadilhas:
		for _t in 30:
			var ang := _rng.randf() * TAU
			var p := centro_sombrio + Vector3(cos(ang), 0, sin(ang)) * _rng.randf_range(4.0, raio_sombrio + 3.0)
			if _livre(p, 1.2):
				var a := ArmadilhaEspinhos.new()
				add_child(a)
				a.global_position = _no_chao(p)
				_ocupados.append([p, 0.8])
				break
	_altar()


func _arvore_morta(p: Vector3) -> void:
	if _carvalho("carvalho_inverno", p, _rng.randf_range(0.24, 0.32), 0.3):
		return   # carvalho de inverno: só galhos secos
	var corpo := StaticBody3D.new()
	corpo.add_to_group("navegacao")
	add_child(corpo)
	corpo.global_position = _no_chao(p)
	corpo.rotation.y = _rng.randf() * TAU
	var m := _mat(Color(0.12, 0.1, 0.12))
	_forma(corpo, _cilindro(0.06, 0.2, 3.0), Vector3(0, 1.5, 0), m)
	for i in 4:
		var a := i * TAU / 4.0 + _rng.randf()
		_forma(corpo, _cilindro(0.02, 0.06, 1.1), Vector3(cos(a) * 0.35, 2.3 + i * 0.15, sin(a) * 0.35), m,
				Vector3(sin(a) * 0.9, 0, -cos(a) * 0.9))
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = 0.2
	forma.height = 3.0
	col.shape = forma
	col.position.y = 1.5
	corpo.add_child(col)


## Altar da Sombra Anciã: no centro da Área Perigosa principal (onde ela desperta).
func _altar() -> void:
	var zona := get_tree().get_first_node_in_group("zona_perigosa") as Node3D
	var c := zona.global_position if zona else centro_sombrio
	var altar := StaticBody3D.new()
	altar.name = "AltarDaSombraAncia"
	altar.add_to_group("navegacao")
	add_child(altar)
	altar.global_position = _no_chao(c + Vector3(0, 0, -6.0))   # atrás de onde ela nasce
	var pedra := _mat(Color(0.22, 0.2, 0.25))
	_forma(altar, _cilindro(1.6, 1.8, 0.4), Vector3(0, 0.2, 0), pedra)
	_forma(altar, _cilindro(1.0, 1.2, 0.5), Vector3(0, 0.65, 0), pedra)
	for i in 6:   # colunas quebradas em volta
		var a := i * TAU / 6.0
		_forma(altar, _cilindro(0.18, 0.22, 1.2 + (i % 3) * 0.5), Vector3(cos(a) * 2.6, 0.6 + (i % 3) * 0.25, sin(a) * 2.6), pedra)
	var cristal := _cilindro(0.0, 0.35, 1.6)
	cristal.radial_segments = 6
	_forma(altar, cristal, Vector3(0, 1.7, 0), _mat_brilho(Color(0.7, 0.25, 1.0)))
	var luz := OmniLight3D.new()
	luz.light_color = Color(0.65, 0.25, 1.0)
	luz.light_energy = 3.0
	luz.omni_range = 9.0
	luz.position.y = 2.0
	altar.add_child(luz)
	var placa := Label3D.new()
	placa.text = "Altar da Sombra Anciã"
	placa.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	placa.font_size = 56
	placa.outline_size = 12
	placa.modulate = Color(0.85, 0.6, 1.0)
	placa.position.y = 3.4
	altar.add_child(placa)
	var col := CollisionShape3D.new()
	var forma := CylinderShape3D.new()
	forma.radius = 1.7
	forma.height = 1.0
	col.shape = forma
	col.position.y = 0.5
	altar.add_child(col)


## A névoa (FogVolume) só aparece com a névoa volumétrica ligada no ambiente.
func _ligar_nevoa_volumetrica() -> void:
	var cena := get_tree().current_scene
	if cena == null:
		return
	for no in cena.find_children("*", "WorldEnvironment", true, false):
		var env := (no as WorldEnvironment).environment
		if env:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.0   # a névoa fica só dentro dos FogVolumes
			env.volumetric_fog_length = 80.0


## Chão de uma zona: disco com textura + normal map (StandardMaterial3D) que
## fica transparente entre "raio_cheio" e "raio" (some na grama do Bosque).
func _chao_zona(centro: Vector3, raio: float, raio_cheio: float, tex: Texture2D, tex_n: Texture2D, metros_tex: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var aneis := 14
	var lados := 64
	var pontos := []
	for r in aneis + 1:
		var raio_anel := raio * float(r) / aneis
		var alfa := 1.0 - smoothstep(raio_cheio, raio, raio_anel)
		var anel := []
		for k in lados:
			var a := TAU * k / lados
			var p := Vector3(cos(a) * raio_anel, 0.0, sin(a) * raio_anel)
			anel.append([p, alfa])
			if r == 0:
				break
		pontos.append(anel)
	var idx := 0
	var indice := []   # [anel][k] -> índice do vértice
	for r in pontos.size():
		var linha := []
		for v in pontos[r]:
			var p: Vector3 = v[0]
			st.set_color(Color(1, 1, 1, v[1]))
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(p.x + centro.x, p.z + centro.z) / metros_tex)
			st.add_vertex(p)
			linha.append(idx)
			idx += 1
		indice.append(linha)
	for k in lados:   # miolo
		st.add_index(indice[0][0]); st.add_index(indice[1][k]); st.add_index(indice[1][(k + 1) % lados])
	for r in range(1, aneis):
		for k in lados:
			var a: int = indice[r][k]
			var b: int = indice[r][(k + 1) % lados]
			var c: int = indice[r + 1][k]
			var d: int = indice[r + 1][(k + 1) % lados]
			st.add_index(a); st.add_index(c); st.add_index(b)   # virado para cima
			st.add_index(b); st.add_index(c); st.add_index(d)
	st.generate_tangents()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.normal_enabled = true
	mat.normal_texture = tex_n
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	mat.roughness = 0.95
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = centro + Vector3(0, 0.015, 0)


# ---------- ajudantes de forma ----------
func _forma(destino: Node3D, malha: Mesh, posicao: Vector3, mat: Material, escala := Vector3.ONE, rotacao := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = mat
	m.position = posicao
	m.scale = escala
	m.rotation = rotacao
	destino.add_child(m)
	return m


func _mat(cor: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = cor
	return m


func _mat_brilho(cor: Color) -> StandardMaterial3D:
	var m := _mat(cor)
	m.emission_enabled = true
	m.emission = cor
	m.emission_energy_multiplier = 2.5
	return m


func _esfera(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


func _cilindro(rt: float, rb: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	return c
