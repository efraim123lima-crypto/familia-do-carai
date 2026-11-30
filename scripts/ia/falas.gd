# =====================================================================
# Falas.gd  —  O que cada um diz em cada situação (Módulo 16)
# ---------------------------------------------------------------------
# Papel:  "crianca"  (filhote na fase infantil: falas curtas e inocentes)
#         "jovem"    (adolescente ou adulto: falas mais elaboradas)
#         "mae"      (a mãe raposa: carinhosa e protetora)
# Situações: ver o pai, chegar na mãe, fome, sono, brincar, medo, lutar,
# curar, coletar, comer, acordar, chamado (tecla Q), ambiente...
# Para mudar ou acrescentar falas é só editar as listas abaixo.
# =====================================================================
class_name Falas
extends RefCounted

const LISTAS := {
	"crianca": {
		"pai": ["Papa!", "Papai!", "Papa, papa!"],
		"mae": ["Mama!", "Mamãe!", "Mama!!"],
		"fome": ["Fome...", "Papá?", "Barriguinha..."],
		"comer": ["Nham!", "Gostoso!", "Nhac nhac!"],
		"sono": ["Sono...", "Naninha...", "Zzz..."],
		"brincar": ["Brincar!", "Pega-pega!", "Hihi!"],
		"medo": ["Medo!", "Mamãe!!", "Socorro!"],
		"lutar": ["Vai, bichinho!", "Sai daqui!"],
		"curar": ["Dodói? Eu ajudo!", "Sara, sara!"],
		"coletar": ["Fruta!", "Vou pegar!"],
		"treinar": ["Hiá!", "Toma!"],
		"acordar": ["Bom dia!", "Acordei!"],
		"chamado_pai": ["Papa!", "Papai!!", "Oi, papa!"],
		"chamado": ["Oi!", "Hihi!", "Eu!"],
		"ambiente": ["Olha!", "Borboleta!", "Lá-lá-lá", "Hm?"],
	},
	"jovem": {
		"pai": ["Oi, pai!", "E aí, pai?", "Pai, olha só!"],
		"mae": ["Oi, mãe!", "Tô aqui, mãe."],
		"fome": ["Estou com fome, mãe.", "Bateu uma fome...", "Vou comer alguma coisa."],
		"comer": ["Bem melhor agora.", "Estava precisando disso!"],
		"sono": ["Que sono... vou deitar.", "Boa noite, família."],
		"brincar": ["Quem pega quem?", "Vem, vamos treinar!"],
		"medo": ["Cuidado, inimigo perto!", "Fiquem atrás de mim!"],
		"lutar": ["Deixa comigo!", "Cuidado, inimigo perto!", "Não chega perto da minha família!"],
		"curar": ["Aguenta firme, vou te curar.", "Deixa eu cuidar disso."],
		"coletar": ["Vou ajudar na caça!", "Vou buscar comida!", "A despensa tá vazia, já volto."],
		"treinar": ["Mais uma vez!", "Tô ficando mais forte!"],
		"acordar": ["Bom dia, pessoal!", "Que noite boa."],
		"chamado_pai": ["Oi, pai! Precisa de algo?", "Pai! Tô aqui."],
		"chamado": ["Oi?", "Tô aqui!"],
		"ambiente": ["Que dia bonito.", "Vou dar uma volta.", "Hmm, o que será aquilo?"],
	},
	"mae": {
		"pai": ["Oi, querido.", "Que bom te ver.", "Os pequenos estão bem."],
		"chamar": ["Venham cá, pequenos!", "Não se afastem muito!", "Fiquem perto da mamãe."],
		"fome": ["Vou comer alguma coisa.", "Preciso me alimentar."],
		"comer": ["Agora sim.", "Hmm, que delícia."],
		"sono": ["Hora de descansar.", "Todo mundo pra cama!", "Boa noite, meus amores."],
		"medo": ["Fiquem atrás de mim!", "Protejam-se, pequenos!"],
		"lutar": ["Fiquem atrás de mim!", "Ninguém toca nos meus filhos!", "Saia daqui!"],
		"acordar": ["Bom dia, meus amores.", "Levantem, dorminhocos!"],
		"chamado_pai": ["Oi, amor!", "Estou aqui, querido.", "Precisa de mim?"],
		"chamado": ["Oi?"],
		"ambiente": ["Que dia tranquilo.", "Meus pequenos crescem tão rápido...", "Hmm..."],
	},
}


## Uma fala sorteada para o papel e a situação ("" se não houver).
static func escolher(papel: String, situacao: String) -> String:
	var lista: Array = LISTAS.get(papel, {}).get(situacao, [])
	return "" if lista.is_empty() else lista.pick_random()
