# =====================================================================
# Navegacao.gd  —  Malha de navegação do mundo (Módulo 16)
# ---------------------------------------------------------------------
# Vai no nó "Navegacao" (NavigationRegion3D) da cena do mundo.
# Monta ("assa") a malha por onde a mãe e os filhotes andam, a partir do
# que está no grupo "navegacao" (o chão, a caixa e as construções).
# O NavigationAgent3D de cada personagem pede caminhos nessa malha e
# assim eles contornam obstáculos em vez de andar em linha reta.
# Quando algo é construído, movido ou demolido, a malha é refeita.
# =====================================================================
extends NavigationRegion3D

var _refazer_em := -1.0


func _ready() -> void:
	var malha := NavigationMesh.new()
	malha.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	malha.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	malha.geometry_source_group_name = "navegacao"
	# Módulo 14: mundo de 420 m — células de 0,5 m (o mapa de navegação usa o
	# mesmo valor: project.godot > navigation/3d/default_cell_size)
	malha.cell_size = 0.5
	malha.cell_height = 0.25
	malha.agent_radius = 0.5
	malha.agent_height = 1.5
	malha.agent_max_climb = 0.25
	# Módulo 14: só assa o vale (as montanhas da borda não precisam de caminho)
	malha.agent_max_slope = 40.0
	# todo o continente e as ilhas; o fundo do mar fica de fora (só a parte
	# rasa entra: margens, riachos e o banco de areia até as Ilhas Sombrias)
	malha.filter_baking_aabb = AABB(Vector3(-210, Terreno.NIVEL_MAR - 1.6, -210), Vector3(420, 60, 420))
	navigation_mesh = malha
	FamiliaManager.construcao_adicionada.connect(_pedir_refazer)
	FamiliaManager.construcao_mudou.connect(_pedir_refazer)
	FamiliaManager.construcao_removida.connect(_pedir_refazer)
	FamiliaManager.blocos_mudaram.connect(_pedir_refazer)   # pontes e paredes
	_refazer.call_deferred()   # espera o mundo (e as construções) aparecerem


func _pedir_refazer(_dados = null) -> void:
	_refazer_em = 0.6   # junta várias mudanças seguidas num só "assar"


func _process(delta: float) -> void:
	if _refazer_em > 0.0:
		_refazer_em -= delta
		if _refazer_em <= 0.0:
			_refazer()


func _refazer() -> void:
	if not is_baking():
		bake_navigation_mesh(true)   # true = numa thread: o jogo não trava
