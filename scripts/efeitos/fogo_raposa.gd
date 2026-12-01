# =====================================================================
# FogoRaposa.gd  —  Fogo de Raposa (Kitsune-bi): poder mágico da família
# ---------------------------------------------------------------------
# Cena: res://cenas/efeitos/fogo_raposa.tscn (um Node3D com este script).
#
# Visual em 3 camadas + luz:
#   1) Núcleo: QuadMesh com o shader fogo_raposa.gdshader (billboard,
#      blend_add, línguas de fogo com FastNoiseLite subindo em Y, núcleo
#      branco HDR e bordas na cor_fogo).
#   2) Fagulhas: GPUParticles3D com turbulência; no espaço do mundo, então
#      deixam um rastro no ar quando a chama se move.
#   3) Fumaça: GPUParticles3D sutil, dá volume.
#   +  LuzTremulante (OmniLight3D, energia 2,5–4,0, alcance 8 m).
#
# Modos:
#   ORBITA   — flutua em volta da raposa (FogoRaposa.manter_orbita)
#   ATAQUE   — voa em curva até um inimigo (atirar), causa dano pela
#              Area3D, explode em faíscas e deixa o inimigo QUEIMANDO
#   QUEIMAR  — chama pequena presa no inimigo, dano por segundo (some sozinha)
# =====================================================================
class_name FogoRaposa
extends Node3D

const CENA := "res://cenas/efeitos/fogo_raposa.tscn"
const SHADER := preload("res://shaders/fogo_raposa.gdshader")

## Cores prontas para variar o fogo.
const AZUL_ESPECTRAL := Color(0.25, 0.65, 1.0)
const ROXO_SOMBRIO := Color(0.6, 0.25, 1.0)
const DOURADO := Color(1.0, 0.68, 0.2)

enum Modo { ORBITA, ATAQUE, QUEIMAR }

@export var cor_fogo: Color = AZUL_ESPECTRAL:
	set(c):
		cor_fogo = c
		_aplicar_cor()
## Tamanho da chama (m).
@export var tamanho: float = 0.35

var modo: Modo = Modo.ORBITA
# --- órbita ---
var dono: Node3D = null
var indice := 0
var total := 1
var raio_orbita := 0.55
var altura_orbita := 0.9
# --- ataque ---
var alvo: Node3D = null
var dano := 8.0
var velocidade_max := 9.0
var _vel := Vector3.ZERO
var _vida_util := 5.0
var _acertou := false
# --- queimar ---
var dano_por_segundo := 2.0
var _tick := 0.0

var _t := 0.0
var _intensidade := 1.0
var _nucleo: MeshInstance3D
var _mat: ShaderMaterial
var _fagulhas: GPUParticles3D
var _fumaca: GPUParticles3D
var _luz: LuzTremulante
var _area: Area3D


## Cria um fogo na cena atual (ainda sem modo: chame orbitar/atirar).
static func criar(arvore: SceneTree, cor: Color = AZUL_ESPECTRAL, tamanho_: float = 0.35) -> FogoRaposa:
	var cena := load(CENA) as PackedScene
	var f: FogoRaposa = cena.instantiate() if cena else FogoRaposa.new()
	f.tamanho = tamanho_
	f.cor_fogo = cor
	var onde: Node = arvore.current_scene if arvore.current_scene else arvore.root
	onde.add_child(f)
	return f


## Mantém "quantidade" chamas girando em volta de "dono". "lista" guarda as
## chamas dele (passe sempre a mesma Array). Chamas que viraram ataque saem.
static func manter_orbita(dono_: Node3D, lista: Array, quantidade: int, cor: Color,
		raio: float, altura: float, tamanho_: float = 0.3) -> void:
	for i in range(lista.size() - 1, -1, -1):
		var f = lista[i]
		if not is_instance_valid(f) or f.modo != Modo.ORBITA:
			lista.remove_at(i)
	while lista.size() < quantidade:
		var novo := FogoRaposa.criar(dono_.get_tree(), cor, tamanho_)
		novo.global_position = dono_.global_position + Vector3(0, altura, 0)
		novo.intensidade_inicial(0.0)   # nasce apagado e acende
		lista.append(novo)
	for i in lista.size():
		lista[i].orbitar(dono_, i, lista.size(), raio, altura)


## Põe um inimigo para queimar por alguns segundos (chama presa nele).
static func queimar(inimigo: Node3D, dps: float, segundos: float, cor: Color) -> void:
	if not is_instance_valid(inimigo):
		return
	for filho in inimigo.get_children():   # já queimando: só renova
		if filho is FogoRaposa and filho.modo == Modo.QUEIMAR:
			filho._vida_util = maxf(filho._vida_util, segundos)
			return
	var cena := load(CENA) as PackedScene
	var f: FogoRaposa = cena.instantiate() if cena else FogoRaposa.new()
	f.tamanho = 0.55
	f.cor_fogo = cor
	f.modo = Modo.QUEIMAR
	f.alvo = inimigo
	f.dano_por_segundo = dps
	f._vida_util = segundos
	inimigo.add_child(f)
	f.position = Vector3(0, 0.45, 0)


func orbitar(dono_: Node3D, indice_: int, total_: int, raio: float, altura: float) -> void:
	modo = Modo.ORBITA
	dono = dono_
	indice = indice_
	total = maxi(total_, 1)
	raio_orbita = raio
	altura_orbita = altura
	if _luz:
		_luz.forca = 0.6


## Dispara em curva até o inimigo.
func atirar(inimigo: Node3D, dano_: float) -> void:
	modo = Modo.ATAQUE
	alvo = inimigo
	dano = dano_
	_vida_util = 5.0
	dono = null
	if _luz:
		_luz.forca = 1.0
	# sai para cima e para o lado: a curva fica bonita
	var para_alvo := (inimigo.global_position - global_position).normalized()
	var lado := para_alvo.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
	_vel = Vector3.UP * 3.5 + lado * 2.5 + para_alvo * 2.0
	_fagulhas.amount_ratio = 1.0
	if _area:
		_area.monitoring = true


func intensidade_inicial(v: float) -> void:
	_intensidade = v
	if _mat:
		_mat.set_shader_parameter("intensidade", v)


func _ready() -> void:
	_montar_nucleo()
	_montar_fagulhas()
	_montar_fumaca()
	_luz = LuzTremulante.new()
	_luz.light_color = cor_fogo
	_luz.forca = 0.6 if modo == Modo.ORBITA else 1.0
	if modo == Modo.QUEIMAR:
		_luz.forca = 0.4
		_luz.alcance = 4.0
	add_child(_luz)
	_montar_area()
	_t = randf() * 10.0


func _process(delta: float) -> void:
	_t += delta
	# acende devagar
	if _intensidade < 1.0 and modo != Modo.QUEIMAR:
		_intensidade = minf(1.0, _intensidade + delta * 2.5)
		_mat.set_shader_parameter("intensidade", _intensidade)
	match modo:
		Modo.ORBITA:
			_processar_orbita(delta)
		Modo.ATAQUE:
			_processar_ataque(delta)
		Modo.QUEIMAR:
			_processar_queimar(delta)


func _processar_orbita(delta: float) -> void:
	if not is_instance_valid(dono):
		queue_free()
		return
	var ang := _t * 1.6 + indice * TAU / total
	var alvo_pos := dono.global_position + Vector3(cos(ang) * raio_orbita,
			altura_orbita + sin(_t * 2.3 + indice) * 0.08, sin(ang) * raio_orbita)
	global_position = global_position.lerp(alvo_pos, 1.0 - exp(-8.0 * delta))


func _processar_ataque(delta: float) -> void:
	_vida_util -= delta
	if _acertou:
		return
	if _vida_util <= 0.0 or not is_instance_valid(alvo):
		_explodir()
		return
	var centro := alvo.global_position + Vector3(0, 0.45, 0)
	var desejado := (centro - global_position).normalized() * velocidade_max
	_vel = _vel.move_toward(desejado, 16.0 * delta)          # curva suave até o alvo
	global_position += _vel * delta
	if global_position.distance_to(centro) < 0.45:   # garantia, além da Area3D
		_acertar(alvo)


func _processar_queimar(delta: float) -> void:
	_vida_util -= delta
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.5
		if is_instance_valid(alvo) and alvo.has_method("receber_ataque"):
			# dano sem empurrão: a origem é o próprio inimigo
			alvo.call("receber_ataque", dano_por_segundo * 0.5, alvo.global_position)
	if _vida_util <= 0.6:
		_mat.set_shader_parameter("intensidade", maxf(0.0, _vida_util / 0.6))
		_fagulhas.emitting = false
	if _vida_util <= 0.0:
		queue_free()


func _acertar(quem: Node3D) -> void:
	if _acertou or not is_instance_valid(quem):
		return
	_acertou = true
	quem.call("receber_ataque", dano, global_position)
	FogoRaposa.queimar(quem, dano * 0.4, 3.0, cor_fogo)
	var som := get_node_or_null("/root/SomManager")   # autoload de som
	if som:
		som.tocar_em("magia", global_position, -4.0)
	_explodir()


## Explosão de faíscas e some (o rastro de fagulhas termina de cair).
func _explodir() -> void:
	modo = Modo.ATAQUE
	_acertou = true
	var burst := GPUParticles3D.new()
	burst.amount = 40
	burst.lifetime = 0.7
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.local_coords = false
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.1
	m.direction = Vector3.UP
	m.spread = 180.0
	m.initial_velocity_min = 2.5
	m.initial_velocity_max = 5.5
	m.gravity = Vector3(0, -5.0, 0)
	m.damping_min = 1.0
	m.damping_max = 2.0
	m.color_ramp = _rampa_fagulhas()
	burst.process_material = m
	burst.draw_pass_1 = _quad_brilho(0.06)
	var onde: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	onde.add_child(burst)
	burst.global_position = global_position
	burst.emitting = true
	get_tree().create_timer(1.2).timeout.connect(burst.queue_free)
	# a chama apaga; fagulhas e fumaça param e o nó some depois
	_nucleo.visible = false
	_fagulhas.emitting = false
	_fumaca.emitting = false
	if _area:
		_area.set_deferred("monitoring", false)
	var tw := create_tween()
	tw.tween_property(_luz, "forca", 0.0, 0.3)
	get_tree().create_timer(1.6).timeout.connect(queue_free)


# ---------------------------------------------------------------------
# Montagem das camadas
# ---------------------------------------------------------------------

func _aplicar_cor() -> void:
	if _mat:
		_mat.set_shader_parameter("cor_fogo", cor_fogo)
	if _luz:
		_luz.light_color = cor_fogo


func _montar_nucleo() -> void:
	var ruido := FastNoiseLite.new()
	ruido.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ruido.frequency = 0.035
	ruido.seed = 7
	var tex := NoiseTexture2D.new()
	tex.noise = ruido
	tex.seamless = true
	tex.width = 128
	tex.height = 128
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("ruido", tex)
	_mat.set_shader_parameter("cor_fogo", cor_fogo)
	_mat.set_shader_parameter("semente", randf() * 10.0)
	_mat.set_shader_parameter("velocidade", randf_range(1.2, 1.7))
	_mat.set_shader_parameter("intensidade", _intensidade)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 1.0) * tamanho / 0.35 * 0.5
	_nucleo = MeshInstance3D.new()
	_nucleo.mesh = quad
	_nucleo.material_override = _mat
	_nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nucleo.position.y = quad.size.y * 0.2
	add_child(_nucleo)


func _rampa_fagulhas() -> GradientTexture1D:
	var g := Gradient.new()
	var c := cor_fogo
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(3.0, 3.4, 4.0, 1.0), Color(c.r * 2.5, c.g * 2.5, c.b * 2.5, 1.0), Color(c.r, c.g, c.b, 0.0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _quad_brilho(lado: float) -> QuadMesh:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = t
	var q := QuadMesh.new()
	q.size = Vector2(lado, lado)
	q.material = mat
	return q


func _montar_fagulhas() -> void:
	_fagulhas = GPUParticles3D.new()
	_fagulhas.amount = 26
	_fagulhas.lifetime = 0.9
	_fagulhas.local_coords = false          # ficam no ar: rastro quando o fogo anda
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = tamanho * 0.25
	m.direction = Vector3.UP
	m.spread = 35.0
	m.initial_velocity_min = 0.3
	m.initial_velocity_max = 1.1
	m.gravity = Vector3(0, 0.8, 0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.4
	m.turbulence_noise_scale = 3.0
	m.turbulence_influence_min = 0.1
	m.turbulence_influence_max = 0.3
	m.scale_min = 0.5
	m.scale_max = 1.2
	m.color_ramp = _rampa_fagulhas()
	_fagulhas.process_material = m
	_fagulhas.draw_pass_1 = _quad_brilho(0.05 * tamanho / 0.35)
	_fagulhas.amount_ratio = 0.6 if modo == Modo.ORBITA else 1.0
	add_child(_fagulhas)


func _montar_fumaca() -> void:
	_fumaca = GPUParticles3D.new()
	_fumaca.amount = 10
	_fumaca.lifetime = 1.6
	_fumaca.local_coords = false
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = tamanho * 0.2
	m.direction = Vector3.UP
	m.spread = 15.0
	m.initial_velocity_min = 0.2
	m.initial_velocity_max = 0.5
	m.gravity = Vector3(0, 0.3, 0)
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.4))
	curva.add_point(Vector2(1, 1.6))
	var tc := CurveTexture.new()
	tc.curve = curva
	m.scale_curve = tc
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(0.3, 0.32, 0.4, 0.0), Color(0.3, 0.32, 0.4, 0.18), Color(0.4, 0.4, 0.45, 0.0)])
	var tg := GradientTexture1D.new()
	tg.gradient = g
	m.color_ramp = tg
	_fumaca.process_material = m
	var q := _quad_brilho(tamanho * 0.9)
	var mat := q.material as StandardMaterial3D
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX   # fumaça escurece, não soma luz
	_fumaca.draw_pass_1 = q
	add_child(_fumaca)


func _montar_area() -> void:
	_area = Area3D.new()
	_area.collision_layer = 0
	_area.collision_mask = 1
	_area.monitoring = modo == Modo.ATAQUE
	var forma := CollisionShape3D.new()
	var esfera := SphereShape3D.new()
	esfera.radius = 0.35
	forma.shape = esfera
	_area.add_child(forma)
	add_child(_area)
	_area.body_entered.connect(_corpo_entrou)


func _corpo_entrou(corpo: Node3D) -> void:
	if modo == Modo.ATAQUE and not _acertou and corpo.is_in_group("hostil") and corpo.has_method("receber_ataque"):
		_acertar(corpo)
