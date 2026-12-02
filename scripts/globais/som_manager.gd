# =====================================================================
# SomManager.gd  —  Efeitos sonoros e música (Módulo 12)
# ---------------------------------------------------------------------
# AUTOLOAD. Fica por ÚLTIMO na lista de Autoloads.
#
# Como o projeto ainda não tem arquivos de áudio, os sons são CRIADOS
# POR CÓDIGO (síntese: ondas, ruído e envelopes). Quando você tiver sons
# de verdade, é só colocar os arquivos com estes nomes:
#
#   res://assets/audio/sfx/<nome>.ogg      (ou .wav / .mp3)
#   res://assets/audio/musica/<nome>.ogg   (músicas: use .ogg, que faz loop fácil)
#
# ...e eles são usados no lugar dos sons gerados, sem mudar nenhum código.
#
# Nomes dos efeitos: passo, golpe, acerto, dano, coleta, dom, nascimento,
#   construir, magia, trovao, rugido, onda, explosao, sombra_morre, vitoria
# Nomes das músicas: dia, noite, lua_cheia, chefe
#
# Usar de qualquer script:
#   SomManager.tocar("coleta")                        -> som "na cabeça" (sem posição)
#   SomManager.tocar_em("trovao", global_position)    -> som 3D (mais alto perto)
# Tecla M: liga/desliga a música.
# =====================================================================
extends Node

const TAXA_SFX := 22050       # amostras por segundo dos efeitos
const TAXA_MUSICA := 11025    # música gerada em qualidade menor (fica mais leve)
const PASTA_SFX := "res://assets/audio/sfx/"
const PASTA_MUSICA := "res://assets/audio/musica/"
const SILENCIO_DB := -60.0

@export var volume_musica_db: float = -14.0
@export var volume_sfx_db: float = -4.0
var musica_ligada := true

# Receita de cada música gerada: andamento (bpm) e 4 acordes (notas MIDI: 60 = Dó central)
const MUSICAS := {
	"dia":       {"bpm": 92.0,  "brilho": 1.0, "baixo": false, "acordes": [[60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 62]]},
	"noite":     {"bpm": 62.0,  "brilho": 0.5, "baixo": false, "acordes": [[57, 60, 64], [53, 57, 60], [48, 52, 55], [52, 56, 59]]},
	"lua_cheia": {"bpm": 70.0,  "brilho": 0.7, "baixo": true,  "acordes": [[50, 53, 57], [46, 50, 53], [43, 46, 50], [45, 49, 52]]},
	"chefe":     {"bpm": 140.0, "brilho": 0.9, "baixo": true,  "acordes": [[52, 55, 59], [48, 52, 55], [50, 54, 57], [47, 51, 54]]},
}

var _cache := {}                        # nome -> AudioStream (para não gerar 2 vezes)
var _sfx_2d: Array[AudioStreamPlayer] = []
var _musica_a: AudioStreamPlayer
var _musica_b: AudioStreamPlayer
var _tocando_a := true
var _faixa_atual := ""
var _relogio_musica := 0.0
var _ultimo_total_estoque := 0
var _ultima_coleta_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # a música continua com o jogo pausado (menus)
	_musica_a = _novo_player()
	_musica_b = _novo_player()
	for i in 8:   # 8 "canais" para efeitos sem posição
		_sfx_2d.append(_novo_player())

	# Eventos dos outros sistemas que já tocam som sozinhos (sem mexer nos scripts deles)
	FamiliaManager.filhote_nasceu.connect(func(_f): tocar("nascimento"))
	FamiliaManager.dom_despertou.connect(func(_f): tocar("dom"))
	FamiliaManager.filhote_cresceu.connect(func(_f): tocar("dom"))
	FamiliaManager.construcao_adicionada.connect(func(_d): tocar("construir"))
	FamiliaManager.construcao_mudou.connect(func(_d): tocar("construir"))     # Módulo 14: melhorou / mudou de lugar
	FamiliaManager.construcao_removida.connect(func(_d): tocar("construir"))  # demoliu
	FamiliaManager.estoque_mudou.connect(_on_estoque_mudou)
	GravidezManager.gravidez_iniciada.connect(func(): tocar("dom", -6.0))
	_ultimo_total_estoque = _total_estoque()


func _process(delta: float) -> void:
	# Confere 1 vez por segundo qual música deveria estar tocando
	_relogio_musica -= delta
	if _relogio_musica > 0.0:
		return
	_relogio_musica = 1.0
	var faixa := _escolher_faixa()
	if faixa != _faixa_atual:
		_trocar_musica(faixa)


func _unhandled_input(event: InputEvent) -> void:
	# (Módulo 14: M agora abre o MAPA; a música liga/desliga no F2)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		alternar_musica()


# ---------------------------------------------------------------------
# Efeitos
# ---------------------------------------------------------------------

## Toca um efeito sem posição (ouvido igual em qualquer lugar).
func tocar(nome: String, volume_extra_db: float = 0.0) -> void:
	var som := _get_som(nome)
	if som == null:
		return
	var escolhido: AudioStreamPlayer = _sfx_2d[0]
	for p in _sfx_2d:
		if not p.playing:
			escolhido = p
			break
	escolhido.stream = som
	escolhido.volume_db = volume_sfx_db + volume_extra_db
	escolhido.play()


## Toca um efeito 3D num ponto do mundo (mais alto quanto mais perto do pai).
func tocar_em(nome: String, posicao: Vector3, volume_extra_db: float = 0.0) -> void:
	var som := _get_som(nome)
	var cena := get_tree().current_scene
	if som == null or cena == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = som
	p.volume_db = volume_sfx_db + volume_extra_db + 4.0
	p.unit_size = 6.0
	p.max_distance = 45.0
	cena.add_child(p)
	p.global_position = posicao
	p.finished.connect(p.queue_free)   # some sozinho quando o som acaba
	p.play()


func _get_som(nome: String) -> AudioStream:
	if _cache.has(nome):
		return _cache[nome]
	var som := _carregar_arquivo(PASTA_SFX, nome)
	if som == null:
		som = _sintetizar_efeito(nome)
	_cache[nome] = som
	return som


## Procura um arquivo de verdade (.ogg / .wav / .mp3). null se não existir.
func _carregar_arquivo(pasta: String, nome: String) -> AudioStream:
	for extensao in ["ogg", "wav", "mp3"]:
		var caminho: String = pasta + nome + "." + extensao
		if ResourceLoader.exists(caminho):
			return load(caminho) as AudioStream
	return null


func _on_estoque_mudou(_estoque: Dictionary) -> void:
	var total := _total_estoque()
	var agora := Time.get_ticks_msec()
	if total > _ultimo_total_estoque and agora - _ultima_coleta_ms > 80:
		tocar("coleta", -3.0)
		_ultima_coleta_ms = agora
	_ultimo_total_estoque = total


func _total_estoque() -> int:
	var total := 0
	for id in FamiliaManager.estoque:
		total += int(FamiliaManager.estoque[id])
	return total


# ---------------------------------------------------------------------
# Música
# ---------------------------------------------------------------------

func _escolher_faixa() -> String:
	var cena := get_tree().current_scene
	if cena and cena.is_in_group("menu_principal"):
		return "noite"   # música calma no menu inicial
	if get_tree().get_first_node_in_group("chefe") != null:
		return "chefe"
	if TimeManager.eh_noite_de_lua_cheia():
		return "lua_cheia"
	if TimeManager.eh_noite():
		return "noite"
	return "dia"


## Troca de música suavemente (uma some enquanto a outra aparece, em 2 s).
func _trocar_musica(faixa: String) -> void:
	_faixa_atual = faixa
	var entra := _musica_b if _tocando_a else _musica_a
	var sai := _musica_a if _tocando_a else _musica_b
	_tocando_a = not _tocando_a
	entra.stream = _get_musica(faixa)
	entra.volume_db = SILENCIO_DB
	entra.play()
	var tween := create_tween().set_parallel(true)
	tween.tween_property(entra, "volume_db", _volume_musica(), 2.0)
	tween.tween_property(sai, "volume_db", SILENCIO_DB, 2.0)
	tween.chain().tween_callback(sai.stop)


## Chamado pelas Opções (Módulo 13). Valores de 0 a 100.
func definir_volumes(musica_0_100: float, efeitos_0_100: float) -> void:
	volume_musica_db = _porcento_para_db(musica_0_100, -10.0)
	volume_sfx_db = _porcento_para_db(efeitos_0_100, -2.0)
	var atual := _musica_a if _tocando_a else _musica_b
	if atual.playing:
		atual.volume_db = _volume_musica()


## 100% = "base" dB; 50% ~ base - 6 dB; 0% = mudo.
func _porcento_para_db(porcento: float, base: float) -> float:
	if porcento <= 0.5:
		return -80.0
	return linear_to_db(porcento / 100.0) + base


func alternar_musica() -> void:
	musica_ligada = not musica_ligada
	var atual := _musica_a if _tocando_a else _musica_b
	atual.volume_db = _volume_musica()
	FamiliaManager.avisar("Música " + ("ligada" if musica_ligada else "desligada") + " (tecla M)")


func get_faixa_atual() -> String:
	return _faixa_atual


func _volume_musica() -> float:
	return volume_musica_db if musica_ligada else -80.0


func _get_musica(nome: String) -> AudioStream:
	var chave := "musica_" + nome
	if _cache.has(chave):
		return _cache[chave]
	var musica := _carregar_arquivo(PASTA_MUSICA, nome)
	if musica is AudioStreamOggVorbis:
		(musica as AudioStreamOggVorbis).loop = true
	elif musica is AudioStreamMP3:
		(musica as AudioStreamMP3).loop = true
	if musica == null:
		musica = _gerar_musica(nome)
	_cache[chave] = musica
	return musica


func _novo_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	add_child(p)
	return p


# ---------------------------------------------------------------------
# Síntese: criando som com matemática
#   sin(TAU * frequência * t) = um tom puro (como um apito)
#   randf_range(-1, 1)        = ruído (como um "chiado")
#   exp(-k * t)               = o som vai sumindo (quanto maior k, mais rápido)
# ---------------------------------------------------------------------

func _sintetizar_efeito(nome: String) -> AudioStreamWAV:
	match nome:
		"passo":
			return _gerar(0.08, func(t, _d): return randf_range(-1, 1) * exp(-t * 60.0) * 0.7, 0.12)
		"golpe":
			return _gerar(0.15, func(t, d): return randf_range(-1, 1) * sin(PI * t / d) * 0.6, 0.35)
		"acerto":
			return _gerar(0.2, func(t, _d): return sin(TAU * (150.0 * t - 160.0 * t * t)) * exp(-t * 16.0) + randf_range(-1, 1) * exp(-t * 50.0) * 0.4, 0.6)
		"dano":
			return _gerar(0.25, func(t, _d): return signf(sin(TAU * 90.0 * t)) * exp(-t * 8.0) * 0.45, 0.3)
		"coleta":
			return _gerar(0.25, func(t, _d): return sin(TAU * (880.0 if t < 0.07 else 1320.0) * t) * exp(-t * 12.0) * 0.45)
		"dom":
			return _gerar(0.8, func(t, _d): return (sin(TAU * 660.0 * t) + sin(TAU * 990.0 * t) * 0.7 + sin(TAU * 1320.0 * t) * 0.4 * (0.5 + 0.5 * sin(TAU * 8.0 * t))) * exp(-t * 4.0) * 0.28)
		"nascimento":
			return _gerar_arpejo([72, 76, 79, 84], 0.13, 0.9)
		"vitoria":
			return _gerar_arpejo([72, 76, 79, 84, 79, 84, 88], 0.15, 1.6)
		"construir":
			return _gerar(0.38, _onda_construir, 0.5)
		"magia":
			return _gerar(0.5, func(t, _d): return sin(TAU * (900.0 + 600.0 * t) * t) * (0.6 + 0.4 * sin(TAU * 10.0 * t)) * exp(-t * 5.0) * 0.3)
		"trovao":
			return _gerar(1.0, func(t, _d): return randf_range(-1, 1) * (exp(-t * 3.5) * 0.9 + exp(-t * 60.0)), 0.1)
		"rugido":
			return _gerar(1.6, _onda_rugido, 0.18)
		"onda":
			return _gerar(1.2, func(t, _d): return sin(TAU * (100.0 * t + 220.0 * t * t)) * minf(t / 1.2, 1.0) * 0.4)
		"explosao":
			return _gerar(0.9, func(t, _d): return randf_range(-1, 1) * exp(-t * 5.0) + sin(TAU * 50.0 * t) * exp(-t * 6.0) * 0.6, 0.12)
		"sombra_morre":
			return _gerar(0.55, func(t, _d): return sin(TAU * (420.0 * t - 320.0 * t * t)) * exp(-t * 5.0) * 0.4)
	# Nome desconhecido: um bipe curto
	return _gerar(0.1, func(t, _d): return sin(TAU * 600.0 * t) * exp(-t * 20.0) * 0.3)


## Gera um som de "duracao" segundos chamando gerador(t, duracao) para cada amostra.
## passa_baixa (0 a 1): menor = som mais "abafado".
func _gerar(duracao: float, gerador: Callable, passa_baixa: float = 1.0) -> AudioStreamWAV:
	var n := int(duracao * TAXA_SFX)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var y := 0.0
	for i in n:
		var t := float(i) / TAXA_SFX
		var x: float = gerador.call(t, duracao)
		y += passa_baixa * (x - y)
		bytes.encode_s16(i * 2, int(clampf(y, -1.0, 1.0) * 32000.0))
	return _montar_wav(bytes, TAXA_SFX, false)


## Duas batidas de martelo.
func _onda_construir(t: float, _d: float) -> float:
	var tt := fmod(t, 0.19)
	return (sin(TAU * 180.0 * tt) * exp(-tt * 30.0) + randf_range(-1, 1) * exp(-tt * 60.0) * 0.5) * 0.65


## Rugido grave com "tremido" (onda dente-de-serra + ruído).
func _onda_rugido(t: float, _d: float) -> float:
	var fase := fmod(65.0 * t + 0.4 * sin(TAU * 5.0 * t), 1.0)
	var envelope := minf(t / 0.2, 1.0) * exp(-1.5 * maxf(t - 0.2, 0.0))
	return ((fase * 2.0 - 1.0) * 0.8 + randf_range(-1, 1) * 0.25) * envelope


## Notas em sequência (MIDI), cada uma com "passo" segundos. A última fica soando.
func _gerar_arpejo(notas: Array, passo: float, duracao: float) -> AudioStreamWAV:
	# .bind() "cola" as notas e o passo no fim dos argumentos da função
	return _gerar(duracao, _onda_arpejo.bind(notas, passo))


func _onda_arpejo(t: float, _d: float, notas: Array, passo: float) -> float:
	var indice := mini(int(t / passo), notas.size() - 1)
	var f := _freq(notas[indice])
	var tn := t - indice * passo
	return (sin(TAU * f * t) + signf(sin(TAU * f * t)) * 0.15) * exp(-tn * 5.0) * 0.35


## Música em loop: "pad" (acordes suaves) + arpejo + baixo (opcional).
@warning_ignore("integer_division")
func _gerar_musica(nome: String) -> AudioStreamWAV:
	var receita: Dictionary = MUSICAS.get(nome, MUSICAS["dia"])
	var batida: float = 60.0 / float(receita["bpm"])
	var por_acorde := batida * 4.0
	var oitavo := batida / 2.0
	var acordes: Array = receita["acordes"]
	var brilho: float = receita["brilho"]
	var com_baixo: bool = receita["baixo"]

	# Pré-calcula as frequências (bem mais rápido do que calcular a cada amostra)
	var freqs: Array = []
	for acorde in acordes:
		var lista: Array[float] = []
		for nota in acorde:
			lista.append(_freq(nota))
		freqs.append(lista)

	var n := int(por_acorde * acordes.size() * TAXA_MUSICA)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var t := float(i) / TAXA_MUSICA
		var k := int(t / por_acorde) % acordes.size()
		var f_acorde: Array[float] = freqs[k]
		var t_acorde := fmod(t, por_acorde)

		# Pad: os 3 tons do acorde, entrando e saindo devagar
		var env_pad := minf(t_acorde / 0.5, 1.0) * minf((por_acorde - t_acorde) / 0.3, 1.0)
		var s := 0.0
		for f in f_acorde:
			s += sin(TAU * f * t) * 0.07 * env_pad

		# Arpejo: uma nota do acorde por "colcheia", 1 ou 2 oitavas acima
		var passo := int(t_acorde / oitavo)
		@warning_ignore("integer_division")
		var f_arp: float = f_acorde[passo % f_acorde.size()] * (2.0 if (passo / f_acorde.size()) % 2 == 0 else 4.0)
		s += sin(TAU * f_arp * t) * exp(-fmod(t_acorde, oitavo) * 6.0) * 0.11 * brilho

		# Baixo: a nota base do acorde, uma oitava abaixo, a cada batida
		if com_baixo:
			s += sin(TAU * f_acorde[0] * 0.5 * t) * exp(-fmod(t, batida) * 7.0) * 0.25

		bytes.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	return _montar_wav(bytes, TAXA_MUSICA, true)


@warning_ignore("integer_division")
func _montar_wav(bytes: PackedByteArray, taxa: int, em_loop: bool) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = taxa
	wav.stereo = false
	wav.data = bytes
	if em_loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		@warning_ignore("integer_division")
		wav.loop_end = bytes.size() / 2
	return wav


## Nota MIDI -> frequência em Hz (69 = Lá 440 Hz).
func _freq(nota_midi: float) -> float:
	return 440.0 * pow(2.0, (nota_midi - 69.0) / 12.0)
