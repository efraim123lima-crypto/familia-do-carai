# =====================================================================
# MolaGelatina.gd  —  Balanço "de gelatina" para ossos curtos (seios da mãe)
# ---------------------------------------------------------------------
# Usado pela FisicaSecundaria SOMENTE em personagem "adulta".
# A mola de ossos do Godot (SpringBoneSimulator3D) amortece rápido demais:
# para de balançar em ~0,3 s. Aqui cada osso tem uma ponta invisível presa
# por uma mola de verdade (frequência + amortecimento): quando o corpo pula,
# para ou vira, a ponta atrasa, passa do ponto e vai e volta algumas vezes.
# O osso gira para apontar para essa ponta (com um limite de ângulo).
# =====================================================================
class_name MolaGelatina
extends SkeletonModifier3D

## Ossos que balançam (cada um aponta para o seu +Y local).
var ossos: PackedStringArray = []
## Balanços por segundo. Menor = mais mole e lento.
var frequencia: float = 2.6
## 0 = balança para sempre, 1 = não balança. ~0.1 parece gelatina.
var amortecimento: float = 0.1
## Comprimento da ponta invisível (metros no mundo).
var comprimento: float = 0.12
## Ângulo máximo que o osso pode girar (graus).
var angulo_maximo: float = 28.0
## Quanto o movimento do corpo empurra a ponta (1 = físico).
var inercia: float = 1.0

var _ids: PackedInt32Array = []
var _pos: Array[Vector3] = []
var _vel: Array[Vector3] = []
var _iniciado := false


func _ready() -> void:
	var esq := get_skeleton()
	for n in ossos:
		var i := esq.find_bone(n) if esq else -1
		if i >= 0:
			_ids.append(i)
			_pos.append(Vector3.ZERO)
			_vel.append(Vector3.ZERO)


## Põe as pontas paradas no lugar (início, teleporte).
func reiniciar() -> void:
	_iniciado = false


func _process_modification_with_delta(delta: float) -> void:
	var esq := get_skeleton()
	if esq == null or _ids.is_empty() or delta <= 0.0:
		return
	delta = minf(delta, 1.0 / 20.0)
	var mundo := esq.global_transform
	var w := TAU * frequencia
	var k := w * w
	var c := 2.0 * amortecimento * w
	for j in _ids.size():
		var b := _ids[j]
		var pose := esq.get_bone_global_pose(b)            # espaço do esqueleto
		var base := mundo * pose.origin
		var dir := (mundo.basis * pose.basis.y).normalized()
		var alvo := base + dir * comprimento
		if not _iniciado:
			_pos[j] = alvo
			_vel[j] = Vector3.ZERO
			continue
		# mola amortecida (integração semi-implícita, em passos pequenos)
		var passos := int(ceil(delta / (1.0 / 120.0)))
		var h := delta / passos
		for _p in passos:
			var acel := (alvo - _pos[j]) * k - _vel[j] * c
			_vel[j] += acel * h * inercia
			_pos[j] += _vel[j] * h
		# limita o ângulo
		var novo := (_pos[j] - base)
		if novo.length() < 1e-5:
			continue
		novo = novo.normalized()
		var ang := dir.angle_to(novo)
		var maximo := deg_to_rad(angulo_maximo)
		if ang > maximo:
			var eixo := dir.cross(novo).normalized()
			novo = dir.rotated(eixo, maximo)
			_pos[j] = base + novo * comprimento
		if ang < 1e-4:
			continue
		# gira o osso de "dir" para "novo" (no espaço do esqueleto)
		var inv := mundo.basis.inverse()
		var d_local := (inv * dir).normalized()
		var n_local := (inv * novo).normalized()
		var giro := Quaternion(d_local, n_local)
		var nova_global := Basis(giro) * pose.basis
		var pai := esq.get_bone_parent(b)
		var base_pai := esq.get_bone_global_pose(pai).basis if pai >= 0 else Basis()
		esq.set_bone_pose_rotation(b, (base_pai.inverse() * nova_global).get_rotation_quaternion())
	_iniciado = true
