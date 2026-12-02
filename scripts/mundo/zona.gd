# =====================================================================
# Zona.gd  —  Área segura ou área perigosa (círculo no chão)
# ---------------------------------------------------------------------
# Vai num nó Node3D. Escolha o "tipo" no Inspetor:
#   "segura"   -> criaturas hostis NUNCA entram. É a toca da família.
#   "perigosa" -> criaturas nascem aqui (mais delas à noite!).
# O círculo colorido e a placa são criados por código.
# =====================================================================
extends Node3D

const CENA_CRIATURA := preload("res://cenas/inimigos/sombra.tscn")
const CENA_FONTE := preload("res://cenas/mundo/fonte_recurso.tscn")

## Módulo 6: quantas fontes de recurso espalhar nesta área ao começar.
## (Área Segura: frutinhas e gravetos. Área Perigosa: pedras e cristais.)
@export var fontes_comuns: int = 4
@export var fontes_raras: int = 2

@export_enum("segura", "perigosa") var tipo: String = "segura"
@export var raio: float = 8.0
## Só para zonas perigosas: quantas criaturas de dia e de noite.
## (Módulo 14: inimigos só de noite — de dia 0)
@export var max_criaturas_dia: int = 0
@export var max_criaturas_noite: int = 4
## Segundos entre uma criatura nova e outra.
@export var intervalo_nascimento: float = 8.0

var _criaturas: Array = []
var _relogio := 0.0
var _disco: MeshInstance3D   # o círculo do chão (cresce com os Totens)


func _ready() -> void:
	add_to_group("zona_" + tipo)   # "zona_segura" ou "zona_perigosa"
	if tipo == "segura":
		add_to_group("protecao")   # as Sombras não entram em nada do grupo "protecao"
	_desenhar()
	_espalhar_fontes.call_deferred()   # "deferred" = espera a cena terminar de carregar
	if tipo == "perigosa":
		_relogio = intervalo_nascimento - 1.0   # a primeira nasce logo


## Raio de verdade: a Área Segura cresce com os Totens (2 / 3,5 / 5 m por totem, conforme o nível).
func get_raio() -> float:
	if tipo == "segura":
		return raio + FamiliaManager.bonus_area_segura()
	return raio


## true se o ponto está dentro do círculo (ignorando a altura).
func contem(ponto: Vector3) -> bool:
	return Vector2(ponto.x - global_position.x, ponto.z - global_position.z).length() < get_raio()


func _process(delta: float) -> void:
	if tipo != "perigosa":
		# Área Segura: o círculo do chão acompanha o tamanho (cresce com os Totens)
		var proporcao := get_raio() / raio
		_disco.scale = Vector3(proporcao, 1.0, proporcao)
		return
	_relogio += delta
	if not TimeManager.eh_noite():
		return   # Módulo 14: de dia ninguém nasce
	if _relogio < intervalo_nascimento:
		return
	_relogio = 0.0

	# Limpa da lista as que já morreram
	_criaturas = _criaturas.filter(func(c): return is_instance_valid(c))
	var limite := max_criaturas_noite if TimeManager.eh_noite() else max_criaturas_dia
	if _criaturas.size() < limite:
		_criar_criatura()


func _criar_criatura() -> void:
	var c = CENA_CRIATURA.instantiate()   # sem ":=" para poder mexer em global_position
	var angulo := randf() * TAU
	var distancia := randf() * raio * 0.7
	# Coloca no mundo (e não dentro da zona) para a criatura andar livre
	get_tree().current_scene.add_child(c)
	c.global_position = global_position + Vector3(cos(angulo) * distancia, 0.5, sin(angulo) * distancia)
	c.set("_origem", c.global_position)   # vaga em volta do ninho (não da origem do mundo)
	c.set("_ponto_vagar", c.global_position)
	_criaturas.append(c)


func _espalhar_fontes() -> void:
	var comum := "fruta" if tipo == "segura" else "pedra"
	var rara := "graveto" if tipo == "segura" else "cristal"
	var lista: Array[String] = []
	for i in fontes_comuns:
		lista.append(comum)
	for i in fontes_raras:
		lista.append(rara)

	var usados: Array[Vector3] = [Vector3.ZERO]   # o (0,0,0) do mundo é a caixa laranja
	for membro in get_tree().get_nodes_in_group("familia"):   # não nascer em cima do pai/mãe
		usados.append((membro as Node3D).global_position)
	for id in lista:
		# Tenta até 20 lugares: longe do centro (toca) e longe das outras fontes
		for tentativa in 20:
			var angulo := randf() * TAU
			var distancia := randf_range(2.5, raio * 0.9)
			var ponto := global_position + Vector3(cos(angulo) * distancia, 0, sin(angulo) * distancia)
			var livre := true
			for outro in usados:
				if ponto.distance_to(outro) < 2.0:
					livre = false
					break
			if livre:
				var fonte = CENA_FONTE.instantiate()   # sem ":=" para poder mudar "tipo"
				fonte.tipo = id
				get_tree().current_scene.add_child(fonte)
				fonte.global_position = ponto
				usados.append(ponto)
				break


func _desenhar() -> void:
	# Disco fino e semitransparente no chão
	var disco := CylinderMesh.new()
	disco.top_radius = raio
	disco.bottom_radius = raio
	disco.height = 0.02
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.3, 1.0, 0.4, 0.07) if tipo == "segura" else Color(0.7, 0.1, 0.5, 0.12)   # leve: o chão texturizado aparece
	var malha := MeshInstance3D.new()
	malha.mesh = disco
	_disco = malha
	malha.material_override = mat
	malha.position.y = 0.02
	malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(malha)

	# Placa flutuante com o nome da área
	var placa := Label3D.new()
	placa.text = "Clareira da Toca" if tipo == "segura" else ("Terras Sombrias" if is_in_group("zona_perigosa") and get_tree().get_first_node_in_group("zona_perigosa") == self else "Ninho Sombrio")
	placa.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	placa.font_size = 64
	placa.outline_size = 12
	placa.modulate = Color(0.6, 1.0, 0.6) if tipo == "segura" else Color(1.0, 0.5, 0.8)
	placa.position = Vector3(0, 3.5, 0)
	add_child(placa)
