# =====================================================================
# EstoqueToca.gd  —  O estoque da família, na Clareira da Toca
# ---------------------------------------------------------------------
# Criado pelo MundoAberto. É para cá que os filhotes e os minions
# coletores levam o que colhem (grupo "estoque"). Mostra o que tem
# guardado numa plaquinha (frutinhas com o limite do Celeiro).
# =====================================================================
class_name EstoqueToca
extends StaticBody3D

var _placa: Label3D


func _ready() -> void:
	add_to_group("estoque")
	add_to_group("navegacao")
	var madeira := StandardMaterial3D.new()
	madeira.albedo_color = Color(0.55, 0.36, 0.2)
	for i in 3:   # caixotes empilhados
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.7, 0.55, 0.7)
		m.mesh = b
		m.material_override = madeira
		m.position = [Vector3(-0.4, 0.28, 0), Vector3(0.4, 0.28, 0), Vector3(0, 0.83, 0)][i]
		add_child(m)
	var cesto := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.32
	c.bottom_radius = 0.26
	c.height = 0.35
	cesto.mesh = c
	var mc := StandardMaterial3D.new()
	mc.albedo_color = Color(0.65, 0.5, 0.28)
	cesto.material_override = mc
	cesto.position = Vector3(1.0, 0.18, 0.3)
	add_child(cesto)
	var col := CollisionShape3D.new()
	var forma := BoxShape3D.new()
	forma.size = Vector3(1.5, 1.1, 0.8)
	col.shape = forma
	col.position.y = 0.55
	add_child(col)
	_placa = Label3D.new()
	_placa.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_placa.font_size = 40
	_placa.outline_size = 10
	_placa.position.y = 1.7
	_placa.modulate = Color(1.0, 0.95, 0.75)
	add_child(_placa)
	FamiliaManager.estoque_mudou.connect(func(_e): _atualizar())
	_atualizar()


func _atualizar() -> void:
	var e := FamiliaManager.estoque
	_placa.text = "Estoque\nFrutinha %d/%d  Madeira %d\nPedra %d  Cristal %d  Areia %d" % [
		int(e.get("fruta", 0)), FamiliaManager.limite_comida(), int(e.get("graveto", 0)),
		int(e.get("pedra", 0)), int(e.get("cristal", 0)), int(e.get("areia", 0))]


func get_texto_interacao() -> String:
	return "Estoque da família: " + FamiliaManager.get_texto_estoque()


## Ponto de entrega mais perto (ou null).
static func mais_perto(arvore: SceneTree, de: Vector3) -> Node3D:
	var melhor: Node3D = null
	var menor := INF
	for no in arvore.get_nodes_in_group("estoque"):
		var d := (no as Node3D).global_position.distance_to(de)
		if d < menor:
			menor = d
			melhor = no
	return melhor
