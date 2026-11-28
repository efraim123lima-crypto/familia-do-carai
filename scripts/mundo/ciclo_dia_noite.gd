# =====================================================================
# CicloDiaNoite.gd  —  Faz o sol, a lua e o céu seguirem o TimeManager
# ---------------------------------------------------------------------
# Vai no nó "CicloDiaNoite" (Node3D) da cena do mundo.
# Ele precisa de 3 filhos com estes nomes EXATOS:
#   Sol      (DirectionalLight3D)
#   Lua      (DirectionalLight3D)
#   Ambiente (WorldEnvironment)
# =====================================================================
extends Node3D

## Brilho máximo do sol ao meio-dia.
@export var energia_max_sol: float = 1.2
## Brilho máximo da lua à meia-noite.
@export var energia_max_lua: float = 0.25
## Cor do sol perto do horizonte (nascer/pôr do sol).
@export var cor_sol_horizonte: Color = Color(1.0, 0.55, 0.3)
## Cor do sol alto no céu.
@export var cor_sol_meio_dia: Color = Color(1.0, 0.97, 0.9)
## Luz ambiente de dia e de noite (deixa as sombras mais claras ou escuras).
@export var ambiente_dia: float = 1.0
@export var ambiente_noite: float = 0.15

# "$Nome" pega o nó filho com aquele nome. @onready = pega quando a cena carregar.
@onready var sol: DirectionalLight3D = $Sol
@onready var lua: DirectionalLight3D = $Lua
@onready var ambiente: WorldEnvironment = $Ambiente


func _process(_delta: float) -> void:
	var p := TimeManager.get_progresso_do_dia()   # 0 = 00:00, 0.25 = 06:00, 0.5 = 12:00, 0.75 = 18:00

	# --- Rotação ---
	# 06:00 -> sol no horizonte (0°)   |  12:00 -> apontando para baixo (-90°)
	# 18:00 -> horizonte do outro lado |  00:00 -> embaixo do chão
	sol.rotation_degrees.x = 90.0 - p * 360.0
	lua.rotation_degrees.x = sol.rotation_degrees.x + 180.0   # a lua fica sempre do lado oposto

	# --- Altura do sol: 1 = no topo, 0 = horizonte, negativo = abaixo do chão ---
	var altura := sin((p - 0.25) * TAU)

	# --- Brilho e cor do sol ---
	var forca_sol := clampf(altura, 0.0, 1.0)
	sol.light_energy = forca_sol * energia_max_sol
	sol.light_color = cor_sol_horizonte.lerp(cor_sol_meio_dia, clampf(altura * 2.0, 0.0, 1.0))
	sol.visible = altura > -0.05       # desliga o sol de noite (economiza desempenho)

	# --- Brilho da lua (Módulo 11: na lua cheia brilha mais e fica prateada) ---
	var forca_lua := clampf(-altura, 0.0, 1.0)
	var lua_cheia := TimeManager.eh_noite_de_lua_cheia()
	lua.light_energy = forca_lua * energia_max_lua * (2.5 if lua_cheia else 1.0)
	lua.light_color = Color(0.85, 0.9, 1.0) if lua_cheia else Color(0.6, 0.7, 1.0)
	lua.visible = altura < 0.05

	# --- Luz ambiente ---
	if ambiente.environment:
		ambiente.environment.ambient_light_energy = lerpf(ambiente_noite, ambiente_dia, clampf(altura + 0.2, 0.0, 1.0))
