# =====================================================================
# RelampagoCeu.gd  —  Relâmpago que cai do céu (dom "Raio Celeste")
# ---------------------------------------------------------------------
# Cena: res://cenas/efeitos/relampago_ceu.tscn (um Node3D com este script).
# Use:  RelampagoCeu.cair(get_tree(), ponto, dano, raio_area, alvo)
#
# O que acontece:
#   1) Malha em DUAS CAMADAS (núcleo branco HDR + aura azul-violeta aditiva)
#      do céu (+30 m) até o chão, afinando, com 4-5 ramificações que somem
#      antes de chegar ao chão. As faixas ficam viradas para a câmera.
#   2) Pisca 3 vezes em 0,22 s (descarga de verdade) e some.
#   3) Liga o brilho (glow) do WorldEnvironment enquanto dura, acende uma
#      OmniLight forte no impacto e um clarão azul no mundo inteiro (0,08 s).
#   4) Marca queimada no chão (Decal, some em 10 s), faíscas que quicam no
#      chão e fumaça subindo.
#   5) Dano: cheio no alvo e metade em quem estiver na área (Area3D), e
#      tremor da câmera.
# =====================================================================
class_name RelampagoCeu
extends Node3D

const CENA := "res://cenas/efeitos/relampago_ceu.tscn"

## Altura de onde o raio sai.
const ALTURA_CEU := 30.0
## Momentos (s) em que o raio está aceso: 3 pulsos em 0,22 s.
const PULSOS := [[0.0, 0.045], [0.075, 0.12], [0.15, 0.22]]
const COR_NUCLEO := Color(4.0, 4.5, 6.0)
const COR_AURA := Color(0.3, 0.6, 2.5, 0.5)

var dano: float = 15.0
var raio_area: float = 3.0
var alvo: Node3D = null
var ponto_impacto := Vector3.INF   # onde o raio cai (definido por cair())

var _tempo := 0.0
var _nucleo: MeshInstance3D
var _aura: MeshInstance3D
var _luz: OmniLight3D
var _clarao: DirectionalLight3D
var _brilho_ligado := false

# Quantos relâmpagos estão ligando o glow agora (para desligar só no fim).
static var _glow_usos := 0
static var _glow_antes := false


## Faz cair um relâmpago em "ponto". "alvo" leva o dano cheio.
static func cair(arvore: SceneTree, ponto: Vector3, dano_: float, raio_area_: float, alvo_: Node3D = null) -> RelampagoCeu:
	var cena := load(CENA) as PackedScene
	var r: RelampagoCeu = cena.instantiate() if cena else RelampagoCeu.new()
	r.dano = dano_
	r.raio_area = raio_area_
	r.alvo = alvo_
	# a posição vem ANTES de entrar na cena: o _ready() monta o raio nela
	r.ponto_impacto = ponto
	r.position = ponto
	var onde: Node = arvore.current_scene if arvore.current_scene else arvore.root
	onde.add_child(r)
	r.global_position = ponto
	return r


func _ready() -> void:
	# o ponto de impacto fica no chão embaixo do alvo
	if ponto_impacto != Vector3.INF:
		global_position = ponto_impacto
	if is_instance_valid(alvo):   # mira onde a criatura está agora
		global_position = Vector3(alvo.global_position.x, global_position.y, alvo.global_position.z)
	global_position.y = _altura_do_chao(global_position)
	_montar_raio()
	_montar_luzes()
	_ligar_glow()
	_marca_no_chao()
	_faiscas()
	_fumaca()
	_dar_dano()
	_tremer_camera()
	# limpa tudo quando a fumaça e a marca acabam
	get_tree().create_timer(10.5).timeout.connect(queue_free)


func _process(delta: float) -> void:
	_tempo += delta
	var aceso := false
	for p in PULSOS:
		if _tempo >= p[0] and _tempo < p[1]:
			aceso = true
	if _nucleo:
		_nucleo.visible = aceso
		_aura.visible = aceso
	# luz do impacto: acompanha os pulsos e depois apaga devagar
	if _luz:
		if _tempo < 0.22:
			_luz.light_energy = 12.0 if aceso else 3.0
		else:
			_luz.light_energy = maxf(0.0, 3.0 - (_tempo - 0.22) * 8.0)
			if _luz.light_energy <= 0.0:
				_luz.queue_free()
				_luz = null
	if _clarao and _tempo >= 0.08:
		_clarao.queue_free()
		_clarao = null
	if _brilho_ligado and _tempo > 0.5:
		_desligar_glow()
	if _tempo > 0.3 and _nucleo:
		_nucleo.queue_free()
		_aura.queue_free()
		_nucleo = null
	if _tempo > 0.6:
		set_process(false)


func _exit_tree() -> void:
	if _brilho_ligado:
		_desligar_glow()


# ---------------------------------------------------------------------
# 1) Malha do raio
# ---------------------------------------------------------------------

func _montar_raio() -> void:
	var camera := get_viewport().get_camera_3d()
	var olho := camera.global_position if camera else global_position + Vector3(0, 2, 8)
	var topo := global_position + Vector3(randf_range(-2.5, 2.5), ALTURA_CEU, randf_range(-2.5, 2.5))
	var caminho := _caminho_zigue_zague(topo, global_position, 7, 0.09)

	var faixas := []   # [pontos, largura no começo, largura no fim, alfa no fim]
	faixas.append([caminho, 0.2, 0.08, 1.0])
	# ramificações: saem do caminho e somem antes do chão
	var quantas := randi_range(4, 5)
	for i in quantas:
		var t := randf_range(0.12, 0.65)
		var k := int(t * (caminho.size() - 1))
		var inicio: Vector3 = caminho[k]
		var altura := inicio.y - global_position.y
		var comprimento := randf_range(0.25, 0.45) * altura
		var dir := Vector3(randf_range(-1.0, 1.0), -randf_range(0.8, 1.6), randf_range(-1.0, 1.0)).normalized()
		var fim := inicio + dir * comprimento
		fim.y = maxf(fim.y, global_position.y + 2.0)   # não chega no chão
		faixas.append([_caminho_zigue_zague(inicio, fim, 5, 0.14), 0.09, 0.0, 0.0])

	var malha_nucleo := ImmediateMesh.new()
	var malha_aura := ImmediateMesh.new()
	for faixa in faixas:
		_fita(malha_nucleo, faixa[0], faixa[1], faixa[2], faixa[3], olho)
		_fita(malha_aura, faixa[0], faixa[1] * 3.2, faixa[2] * 3.2 + 0.04, faixa[3], olho)

	_nucleo = MeshInstance3D.new()
	_nucleo.mesh = malha_nucleo
	_nucleo.material_override = _material(COR_NUCLEO, 1.0)
	_nucleo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aura = MeshInstance3D.new()
	_aura.mesh = malha_aura
	_aura.material_override = _material(Color(COR_AURA.r, COR_AURA.g, COR_AURA.b), COR_AURA.a)
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m in [_aura, _nucleo]:
		add_child(m)
		m.top_level = true            # a malha já está em coordenadas do mundo
		m.global_transform = Transform3D.IDENTITY
		# a caixa de visibilidade precisa cobrir o céu todo
		m.custom_aabb = AABB(global_position - Vector3(40, 5, 40), Vector3(80, ALTURA_CEU + 10.0, 80))


## Caminho em zigue-zague (deslocamento do ponto do meio, recursivo).
func _caminho_zigue_zague(a: Vector3, b: Vector3, niveis: int, forca: float) -> Array:
	var pts := [a, b]
	var desvio := a.distance_to(b) * forca
	for _n in niveis:
		var novos := [pts[0]]
		for i in pts.size() - 1:
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[i + 1]
			var meio := (p + q) * 0.5 + Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)) * desvio
			novos.append(meio)
			novos.append(q)
		pts = novos
		desvio *= 0.68
	return pts


## Fita virada para a câmera ao longo dos pontos, afinando do início ao fim.
func _fita(malha: ImmediateMesh, pts: Array, largura_ini: float, largura_fim: float, alfa_fim: float, olho: Vector3) -> void:
	if pts.size() < 2:
		return
	malha.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var lados := []
	for i in pts.size():
		var p: Vector3 = pts[i]
		var antes: Vector3 = pts[maxi(i - 1, 0)]
		var depois: Vector3 = pts[mini(i + 1, pts.size() - 1)]
		var dir := (depois - antes).normalized()
		var lado := dir.cross(olho - p).normalized()
		var t := float(i) / (pts.size() - 1)
		lados.append(lado * lerpf(largura_ini, largura_fim, t) * 0.5)
	for i in pts.size() - 1:
		var t0 := float(i) / (pts.size() - 1)
		var t1 := float(i + 1) / (pts.size() - 1)
		var c0 := Color(1, 1, 1, lerpf(1.0, alfa_fim, t0))
		var c1 := Color(1, 1, 1, lerpf(1.0, alfa_fim, t1))
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var la: Vector3 = lados[i]
		var lb: Vector3 = lados[i + 1]
		for v in [[a - la, c0], [a + la, c0], [b + lb, c1], [a - la, c0], [b + lb, c1], [b - lb, c1]]:
			malha.surface_set_color(v[1])
			malha.surface_add_vertex(v[0])
	malha.surface_end()


func _material(cor: Color, alfa: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(cor.r, cor.g, cor.b, alfa)   # valores acima de 1 = HDR (brilha)
	m.no_depth_test = false
	return m


# ---------------------------------------------------------------------
# 3) Luzes e brilho
# ---------------------------------------------------------------------

func _montar_luzes() -> void:
	_luz = OmniLight3D.new()
	_luz.light_color = Color(0.75, 0.85, 1.0)
	_luz.light_energy = 12.0
	_luz.omni_range = 20.0
	_luz.shadow_enabled = true
	_luz.position = Vector3(0, 1.5, 0)
	add_child(_luz)
	# clarão azulado no mundo inteiro (sombra de tudo, por um instante)
	_clarao = DirectionalLight3D.new()
	_clarao.light_color = Color(0.6, 0.75, 1.0)
	_clarao.light_energy = 2.5
	_clarao.shadow_enabled = true
	add_child(_clarao)
	_clarao.top_level = true
	_clarao.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-75.0), randf() * TAU, 0.0)), global_position)


func _ambiente() -> Environment:
	var cena := get_tree().current_scene
	var lista := cena.find_children("*", "WorldEnvironment", true, false) if cena else []
	if not lista.is_empty():
		return (lista[0] as WorldEnvironment).environment
	var cam := get_viewport().get_camera_3d()
	return cam.environment if cam else null


func _ligar_glow() -> void:
	var amb := _ambiente()
	if amb == null:
		return
	if RelampagoCeu._glow_usos == 0:
		RelampagoCeu._glow_antes = amb.glow_enabled
		if not amb.glow_enabled:
			amb.glow_enabled = true
			amb.glow_intensity = 0.6
			amb.glow_bloom = 0.05
			amb.glow_hdr_threshold = 1.3
			amb.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	RelampagoCeu._glow_usos += 1
	_brilho_ligado = true


func _desligar_glow() -> void:
	_brilho_ligado = false
	RelampagoCeu._glow_usos = maxi(RelampagoCeu._glow_usos - 1, 0)
	if RelampagoCeu._glow_usos == 0:
		var amb := _ambiente()
		if amb:
			amb.glow_enabled = RelampagoCeu._glow_antes


# ---------------------------------------------------------------------
# 4) Marca no chão, faíscas e fumaça
# ---------------------------------------------------------------------

func _textura_redonda(centro: Color, borda: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([centro, borda])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


func _marca_no_chao() -> void:
	var d := Decal.new()
	d.size = Vector3(3.2, 0.8, 3.2)   # baixinho: só pinta o chão, não paredes
	d.texture_albedo = _textura_redonda(Color(0.03, 0.02, 0.02, 0.95), Color(0.05, 0.04, 0.03, 0.0))
	d.texture_emission = _textura_redonda(Color(1.0, 0.45, 0.1, 1.0), Color(0.0, 0.0, 0.0, 1.0))   # brilho ignora o alfa: borda preta
	d.emission_energy = 3.0
	d.rotation.y = randf() * TAU
	add_child(d)
	var tw := create_tween()
	tw.tween_property(d, "emission_energy", 0.0, 2.5)          # brasa apagando
	tw.parallel().tween_property(d, "modulate:a", 1.0, 0.01)
	tw.tween_interval(5.0)
	tw.tween_property(d, "modulate:a", 0.0, 2.5)               # some suave até 10 s


func _faiscas() -> void:
	var p := GPUParticles3D.new()
	p.amount = 70
	p.lifetime = 1.4
	p.one_shot = true
	p.explosiveness = 0.95
	p.collision_base_size = 0.02
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3(0, 1, 0)
	m.spread = 75.0
	m.initial_velocity_min = 3.0
	m.initial_velocity_max = 7.5
	m.gravity = Vector3(0, -9.8, 0)
	m.scale_min = 0.6
	m.scale_max = 1.2
	m.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	m.collision_bounce = 0.45
	m.collision_friction = 0.25
	var rampa := Gradient.new()
	rampa.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	rampa.colors = PackedColorArray([Color(2.2, 1.5, 0.6, 1.0), Color(1.8, 0.6, 0.12, 1.0), Color(0.9, 0.18, 0.03, 0.0)])
	var tex_rampa := GradientTexture1D.new()
	tex_rampa.gradient = rampa
	m.color_ramp = tex_rampa
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _textura_redonda(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = Vector3(0, 0.15, 0)
	add_child(p)
	# chão para as faíscas quicarem
	var chao := GPUParticlesCollisionBox3D.new()
	chao.size = Vector3(14, 1, 14)
	chao.position = Vector3(0, -0.5, 0)
	add_child(chao)
	p.emitting = true


func _fumaca() -> void:
	var p := GPUParticles3D.new()
	p.amount = 36
	p.lifetime = 4.0
	p.one_shot = true
	p.explosiveness = 0.35
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.5
	m.direction = Vector3(0, 1, 0)
	m.spread = 25.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 1.5
	m.gravity = Vector3(0, 0.25, 0)
	m.damping_min = 0.3
	m.damping_max = 0.6
	m.scale_min = 1.0
	m.scale_max = 1.6
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.5))
	curva.add_point(Vector2(1, 2.6))
	var tex_curva := CurveTexture.new()
	tex_curva.curve = curva
	m.scale_curve = tex_curva
	var rampa := Gradient.new()
	rampa.offsets = PackedFloat32Array([0.0, 0.12, 1.0])
	rampa.colors = PackedColorArray([Color(0.12, 0.11, 0.1, 0.0), Color(0.15, 0.14, 0.13, 0.75), Color(0.35, 0.35, 0.37, 0.0)])
	var tex_rampa := GradientTexture1D.new()
	tex_rampa.gradient = rampa
	m.color_ramp = tex_rampa
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _textura_redonda(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = mat
	p.draw_pass_1 = quad
	p.position = Vector3(0, 0.3, 0)
	add_child(p)
	p.emitting = true


# ---------------------------------------------------------------------
# 5) Dano em área e tremor
# ---------------------------------------------------------------------

func _dar_dano() -> void:
	if is_instance_valid(alvo):
		alvo.call("receber_ataque", dano, global_position + Vector3(0, ALTURA_CEU, 0))
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 1
	var forma := CollisionShape3D.new()
	var esfera := SphereShape3D.new()
	esfera.radius = raio_area
	forma.shape = esfera
	area.add_child(forma)
	area.position = Vector3(0, 0.5, 0)
	add_child(area)
	# a Area3D só sabe quem está dentro depois de um quadro de física
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_instance_valid(area):
		return
	for corpo in area.get_overlapping_bodies():
		if corpo != alvo and corpo.is_in_group("hostil") and corpo.has_method("receber_ataque"):
			corpo.call("receber_ataque", dano * 0.5, global_position)
	area.queue_free()


func _tremer_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var distancia := cam.global_position.distance_to(global_position)
	var forca := 0.22 * clampf(1.0 - distancia / 35.0, 0.15, 1.0)
	var tw := cam.create_tween()
	for i in 9:
		var f := forca * (1.0 - i / 9.0)
		tw.tween_property(cam, "h_offset", randf_range(-f, f), 0.035)
		tw.parallel().tween_property(cam, "v_offset", randf_range(-f, f), 0.035)
	tw.tween_property(cam, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.05)


func _altura_do_chao(p: Vector3) -> float:
	var espaco := get_world_3d().direct_space_state
	var consulta := PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.0, 0), p + Vector3(0, -5.0, 0), 1)
	var ignorar: Array[RID] = []
	for h in get_tree().get_nodes_in_group("hostil"):
		if h is CollisionObject3D:
			ignorar.append((h as CollisionObject3D).get_rid())
	consulta.exclude = ignorar
	var hit := espaco.intersect_ray(consulta)
	return hit.position.y if hit else 0.0
