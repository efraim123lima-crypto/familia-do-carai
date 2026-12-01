# =====================================================================
# ChefeEfeitos.gd  —  Efeitos e golpes da Sombra Anciã (duas fases)
# ---------------------------------------------------------------------
# Funções "static": o chefe_sombra.gd chama, por exemplo,
#   ChefeEfeitos.arco_cortante(cena, onde, frente)
#   ChefeEfeitos.erupcao(cena, ponto, dano, chefe)     (aviso + espinhos)
#   ChefeEfeitos.orbe(cena, de, alvo, dano, chefe)      (persegue e explode)
#   ChefeEfeitos.portal(cena, onde)                     (círculo roxo no chão)
#   ChefeEfeitos.pilar(cena, onde)                      (luz violeta subindo)
#   ChefeEfeitos.onda_choque(cena, onde, raio)          (anel que se expande)
#   ChefeEfeitos.empurrar(membro, direcao, metros)
#   ChefeEfeitos.tremer_camera(no, forca)
# Cores: violeta HDR (valores acima de 1 brilham com o glow).
# =====================================================================
class_name ChefeEfeitos
extends RefCounted

const VIOLETA := Color(0.75, 0.25, 1.0)
const VIOLETA_HDR := Color(2.4, 0.8, 3.6)


# ---------------------------------------------------------------------
# Peças de material / partículas
# ---------------------------------------------------------------------

static func mat_brilho(cor: Color, alfa := 1.0, somar := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if somar:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(cor.r, cor.g, cor.b, alfa)
	return m


static func textura_redonda(centro: Color, borda: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([centro, borda])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


static func quad_particula(lado: float, somar := true) -> QuadMesh:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if somar:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = textura_redonda(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	var q := QuadMesh.new()
	q.size = Vector2(lado, lado)
	q.material = m
	return q


static func rampa(cores: Array, pontos: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(pontos)
	g.colors = PackedColorArray(cores)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## Explosão de partículas de uma vez só (faíscas, estilhaços, fumaça...).
static func rajada(pai: Node, onde: Vector3, quantidade: int, cores: Array, vel_min: float, vel_max: float,
		gravidade: float, tamanho: float, vida: float, somar := true, espalhar := 180.0) -> void:
	var p := GPUParticles3D.new()
	p.amount = quantidade
	p.lifetime = vida
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.2
	m.direction = Vector3.UP
	m.spread = espalhar
	m.initial_velocity_min = vel_min
	m.initial_velocity_max = vel_max
	m.gravity = Vector3(0, gravidade, 0)
	m.damping_min = 0.5
	m.damping_max = 1.5
	m.scale_min = 0.6
	m.scale_max = 1.4
	var pts := []
	for i in cores.size():
		pts.append(float(i) / maxf(cores.size() - 1, 1))
	m.color_ramp = rampa(cores, pts)
	p.process_material = m
	p.draw_pass_1 = quad_particula(tamanho, somar)
	pai.add_child(p)
	p.global_position = onde
	p.emitting = true
	p.get_tree().create_timer(vida + 0.5).timeout.connect(p.queue_free)


static func luz_rapida(pai: Node, onde: Vector3, cor: Color, energia: float, alcance: float, dura: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = cor
	l.light_energy = energia
	l.omni_range = alcance
	pai.add_child(l)
	l.global_position = onde
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, dura)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------------
# Corte Abissal: arco cortante translúcido + faíscas
# ---------------------------------------------------------------------

static func arco_cortante(pai: Node, onde: Vector3, frente: Vector3, raio := 2.2) -> void:
	frente = Vector3(frente.x, 0, frente.z).normalized()
	if frente == Vector3.ZERO:
		frente = Vector3.FORWARD
	var malha := ImmediateMesh.new()
	malha.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var lado := frente.cross(Vector3.UP).normalized()
	var passos := 18
	for camada in 2:   # dois arcos: um violeta largo, um negro por dentro
		var r_ext := raio * (1.0 if camada == 0 else 0.85)
		var r_int := raio * (0.55 if camada == 0 else 0.7)
		var cor := Color(2.2, 0.7, 3.4, 0.85) if camada == 0 else Color(0.05, 0.0, 0.1, 0.9)
		for i in passos:
			var a0 := lerpf(-1.2, 1.2, float(i) / passos)
			var a1 := lerpf(-1.2, 1.2, float(i + 1) / passos)
			var fade0 := sin(PI * float(i) / passos)
			var fade1 := sin(PI * float(i + 1) / passos)
			var d0 := frente.rotated(Vector3.UP, a0)
			var d1 := frente.rotated(Vector3.UP, a1)
			var y0 := 1.2 + 0.6 * sin(a0)                    # o golpe é inclinado
			var y1 := 1.2 + 0.6 * sin(a1)
			var p := [onde + d0 * r_int + Vector3(0, y0, 0), onde + d0 * r_ext + Vector3(0, y0, 0),
					onde + d1 * r_ext + Vector3(0, y1, 0), onde + d1 * r_int + Vector3(0, y1, 0)]
			var c0 := Color(cor.r, cor.g, cor.b, cor.a * fade0)
			var c1 := Color(cor.r, cor.g, cor.b, cor.a * fade1)
			for k in [[0, c0], [1, c0], [2, c1], [0, c0], [2, c1], [3, c1]]:
				malha.surface_set_color(k[1])
				malha.surface_add_vertex(p[k[0]])
	malha.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = malha
	var mat := mat_brilho(Color(1, 1, 1), 1.0, true)
	mat.vertex_color_use_as_albedo = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(mi.queue_free)
	rajada(pai, onde + frente * raio * 0.8 + Vector3(0, 1.1, 0), 40,
			[Color(3.0, 1.6, 4.0, 1.0), Color(1.6, 0.3, 2.6, 1.0), Color(0.6, 0.0, 1.0, 0.0)],
			3.0, 7.0, -6.0, 0.06, 0.6)
	luz_rapida(pai, onde + frente * 1.2 + Vector3(0, 1.2, 0), VIOLETA, 6.0, 6.0, 0.3)


# ---------------------------------------------------------------------
# Erupção: círculo de aviso no chão -> espinhos + fumaça + terra
# ---------------------------------------------------------------------

## Mostra um aviso por "aviso" segundos e depois faz os espinhos subirem.
## "atingir" é chamado com (ponto, raio) quando os espinhos sobem.
static func erupcao(pai: Node, ponto: Vector3, raio: float, aviso: float, atingir: Callable) -> void:
	var disco := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(raio * 2.0, raio * 2.0)
	disco.mesh = plano
	var mat := mat_brilho(Color(1.6, 0.4, 2.6), 0.0, true)
	mat.albedo_texture = textura_redonda(Color(1, 1, 1, 0.25), Color(1, 1, 1, 1))
	mat.no_depth_test = false
	disco.material_override = mat
	disco.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(disco)
	disco.global_position = ponto + Vector3(0, 0.04, 0)
	disco.scale = Vector3(0.3, 1, 0.3)
	var tw := disco.create_tween()
	tw.tween_property(disco, "scale", Vector3.ONE, aviso * 0.6)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.9, aviso * 0.6)
	tw.tween_property(mat, "albedo_color:a", 0.5, aviso * 0.2)
	tw.tween_property(mat, "albedo_color:a", 1.0, aviso * 0.2)
	tw.tween_callback(func():
		disco.queue_free()
		ChefeEfeitos.espinhos(pai, ponto, raio)
		atingir.call(ponto, raio))


static func espinhos(pai: Node, ponto: Vector3, raio: float) -> void:
	var grupo := Node3D.new()
	pai.add_child(grupo)
	grupo.global_position = ponto
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.06, 0.02, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.15, 1.0)
	mat.emission_energy_multiplier = 1.5
	mat.roughness = 0.4
	var qtd := 7
	for i in qtd:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = randf_range(0.12, 0.22) * raio
		cone.height = randf_range(1.0, 1.9) * raio
		cone.radial_segments = 6
		var e := MeshInstance3D.new()
		e.mesh = cone
		e.material_override = mat
		var ang := randf() * TAU
		var dist := 0.0 if i == 0 else randf_range(0.2, 0.75) * raio
		e.position = Vector3(cos(ang) * dist, -cone.height * 0.6, sin(ang) * dist)
		e.rotation = Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35))
		grupo.add_child(e)
		var tw := e.create_tween()
		tw.tween_property(e, "position:y", cone.height * 0.35, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.9)
		tw.tween_property(e, "position:y", -cone.height * 0.7, 0.4)
	grupo.get_tree().create_timer(1.6).timeout.connect(grupo.queue_free)
	# estilhaços de terra (caem) + fumaça densa + brilho
	rajada(pai, ponto + Vector3(0, 0.2, 0), 30, [Color(0.35, 0.25, 0.18, 1.0), Color(0.2, 0.14, 0.1, 0.0)],
			3.0, 6.5, -12.0, 0.12, 1.0, false, 50.0)
	rajada(pai, ponto + Vector3(0, 0.4, 0), 18, [Color(0.1, 0.06, 0.12, 0.0), Color(0.12, 0.08, 0.15, 0.7), Color(0.2, 0.18, 0.22, 0.0)],
			0.6, 1.8, 0.6, 1.3, 1.8, false, 40.0)
	luz_rapida(pai, ponto + Vector3(0, 0.8, 0), VIOLETA, 5.0, 5.0, 0.5)


# ---------------------------------------------------------------------
# Orbe Lunar: núcleo preto, aura violeta, rastro, luz; persegue e explode
# ---------------------------------------------------------------------

static func orbe(pai: Node, de: Vector3, alvo: Node3D, dano: float, chefe: Node, vel_inicial: Vector3) -> Node3D:
	var o := OrbeLunar.new()
	o.alvo = alvo
	o.dano = dano
	o.chefe = chefe
	o.vel = vel_inicial
	pai.add_child(o)
	o.global_position = de
	return o


# ---------------------------------------------------------------------
# Portal, pilar de luz, onda de choque
# ---------------------------------------------------------------------

static func portal(pai: Node, onde: Vector3, dura := 2.5) -> void:
	var disco := MeshInstance3D.new()
	var plano := PlaneMesh.new()
	plano.size = Vector2(2.4, 2.4)
	disco.mesh = plano
	var mat := mat_brilho(Color(2.0, 0.5, 3.2), 0.0, true)
	mat.albedo_texture = textura_redonda(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	disco.material_override = mat
	pai.add_child(disco)
	disco.global_position = onde + Vector3(0, 0.05, 0)
	var tw := disco.create_tween()
	tw.tween_property(mat, "albedo_color:a", 1.0, 0.4)
	tw.parallel().tween_property(disco, "rotation:y", TAU, dura)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.tween_callback(disco.queue_free)
	rajada(pai, onde + Vector3(0, 0.2, 0), 30, [Color(2.4, 0.8, 3.6, 1.0), Color(0.6, 0.1, 1.0, 0.0)],
			1.0, 3.0, 1.5, 0.1, 1.2, true, 25.0)
	luz_rapida(pai, onde + Vector3(0, 1.0, 0), VIOLETA, 4.0, 6.0, dura)


static func pilar(pai: Node, onde: Vector3) -> void:
	var cil := CylinderMesh.new()
	cil.top_radius = 0.6
	cil.bottom_radius = 1.4
	cil.height = 40.0
	cil.cap_top = false
	cil.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cil
	var mat := mat_brilho(Color(2.6, 0.9, 4.0), 0.0, true)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(mi)
	mi.global_position = onde + Vector3(0, 20.0, 0)
	mi.scale = Vector3(0.2, 1, 0.2)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.85, 0.25)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE, 0.25)
	tw.tween_interval(0.9)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	tw.parallel().tween_property(mi, "scale", Vector3(0.1, 1, 0.1), 0.8)
	tw.tween_callback(mi.queue_free)
	luz_rapida(pai, onde + Vector3(0, 3, 0), VIOLETA, 14.0, 22.0, 2.0)


static func onda_choque(pai: Node, onde: Vector3, raio: float) -> void:
	var anel := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.85
	t.outer_radius = 1.0
	t.rings = 48
	anel.mesh = t
	var mat := mat_brilho(Color(2.2, 0.8, 3.4), 0.9, true)
	anel.material_override = mat
	anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pai.add_child(anel)
	anel.global_position = onde + Vector3(0, 0.4, 0)
	anel.scale = Vector3(0.5, 2.0, 0.5)
	var tw := anel.create_tween()
	tw.tween_property(anel, "scale", Vector3(raio, 6.0, raio), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(anel.queue_free)
	rajada(pai, onde + Vector3(0, 0.3, 0), 60, [Color(0.2, 0.12, 0.25, 0.8), Color(0.3, 0.25, 0.35, 0.0)],
			6.0, 10.0, 0.0, 1.0, 1.0, false, 90.0)


## Flash azul-violeta no mundo inteiro (uma DirectionalLight3D temporária).
static func flash_mundo(pai: Node, cor: Color, dura := 0.25) -> void:
	var l := DirectionalLight3D.new()
	l.light_color = cor
	l.light_energy = 3.0
	pai.add_child(l)
	l.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-70.0), 0.3, 0.0)), Vector3.ZERO)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, dura)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------------
# Empurrão e tremor
# ---------------------------------------------------------------------

## Empurra um membro da família "metros" na "direcao" (no chão), num arco curto.
static func empurrar(membro: Node3D, direcao: Vector3, metros: float) -> void:
	if not is_instance_valid(membro):
		return
	direcao.y = 0.0
	if direcao.length() < 0.01:
		return
	var destino := membro.global_position + direcao.normalized() * metros
	var tw := membro.create_tween()
	tw.tween_property(membro, "global_position", destino, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


static func tremer_camera(no: Node, forca: float) -> void:
	var cam := no.get_viewport().get_camera_3d()
	if cam == null:
		return
	var tw := cam.create_tween()
	for i in 12:
		var f := forca * (1.0 - i / 12.0)
		tw.tween_property(cam, "h_offset", randf_range(-f, f), 0.04)
		tw.parallel().tween_property(cam, "v_offset", randf_range(-f, f), 0.04)
	tw.tween_property(cam, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.05)
