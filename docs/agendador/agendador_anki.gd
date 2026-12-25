class_name AgendadorAnki
extends RefCounted
## Agendador de revisões no estilo Anki (SM-2), para Godot 4.
##
## REGRA DE OURO: o prazo escrito no botão é o prazo gravado.
##   1. opcoes() calcula os 4 prazos UMA vez, quando a resposta é revelada.
##   2. A tela mostra opcao.rotulo em cada botão.
##   3. aplicar() grava a opção clicada, sem recalcular nada.
## Não há sorteio (fuzz) nem arredondamento do vencimento.
##
## Unidades aceitas: 10min (ou 10m) | 2h | 3d | 2sem | 1mes (ou 1mo)
## Também aceita composto: "1h 30min". Atenção: "m" é MINUTO; mês é "mes".

const ERREI := "errei"
const DIFICIL := "dificil"
const BOM := "bom"
const FACIL := "facil"
const BOTOES := [ERREI, DIFICIL, BOM, FACIL]

const MODO_FIXO := "fixo"  # cada botão aplica sempre o tempo digitado
const MODO_ANKI := "anki"  # o prazo cresce conforme o desempenho

const DIA := 86400
const EASE_MINIMO := 1.3

var config := {
	"modo": MODO_ANKI,

	# --- MODO_FIXO: tempo exato de cada botão ---
	"fixo": {ERREI: "10min", DIFICIL: "1d", BOM: "1sem", FACIL: "1mes"},

	# --- MODO_ANKI ---
	"passos_aprendizado": ["1min", "10min"],
	"passos_reaprendizado": ["10min"],
	"intervalo_graduacao": "1d",  # Bom no último passo
	"intervalo_facil": "4d",      # Fácil durante o aprendizado
	"intervalo_minimo": "1d",     # piso depois de um erro
	"intervalo_maximo": "36500d",
	"ease_inicial": 2.5,
	"mult_dificil": 1.2,
	"bonus_facil": 1.3,
	"modificador": 1.0,
	"novo_intervalo": 0.0,        # fração mantida após erro (0.0 = recomeça)
}


# ------------------------------------------------------------------ API

static func nova_carta(id: String) -> Dictionary:
	return {
		"id": id,
		"estado": "nova",  # nova | aprendendo | revisao | reaprendendo
		"passo": 0,
		"intervalo_dias": 0,
		"ease": 0.0,
		"vence_em": 0,     # horário Unix, em segundos
		"repeticoes": 0,
		"lapsos": 0,
	}


## Calcula os quatro botões. Chame uma única vez, ao revelar a resposta.
## Retorna { "errei": {intervalo, rotulo, carta}, "dificil": ..., ... }
func opcoes(carta: Dictionary, agora: int) -> Dictionary:
	if config.modo == MODO_FIXO:
		return _opcoes_fixas(carta)
	match carta.estado:
		"revisao":
			return _opcoes_revisao(carta, agora)
		"reaprendendo":
			return _opcoes_passos(carta, config.passos_reaprendizado, true)
		_:
			return _opcoes_passos(carta, config.passos_aprendizado, false)


## Grava a opção clicada. O prazo conta a partir do clique.
static func aplicar(opcao: Dictionary, agora: int) -> Dictionary:
	var c: Dictionary = opcao.carta.duplicate(true)
	c.repeticoes = int(c.repeticoes) + 1
	c.vence_em = somar(agora, opcao.intervalo)
	return c


## Cartas já vencidas, da mais atrasada para a mais recente (novas não entram).
static func vencidas(cartas: Array, agora: int) -> Array:
	var fila := cartas.filter(
		func(c): return c.estado != "nova" and int(c.vence_em) <= agora)
	fila.sort_custom(func(a, b): return int(a.vence_em) < int(b.vence_em))
	return fila


# ------------------------------------------------------------ Tempo

## Converte texto em {seg, meses}. Texto inválido retorna {} e registra erro.
static func ler_tempo(texto: String) -> Dictionary:
	var t := texto.strip_edges().to_lower().replace("ê", "e")
	var re := RegEx.create_from_string("(\\d+)\\s*([a-z]+)\\s*")
	var seg := 0
	var meses := 0
	var pos := 0
	for r in re.search_all(t):
		if r.get_start() != pos:
			break
		var n := int(r.get_string(1))
		match r.get_string(2):
			"m", "min", "mins", "minuto", "minutos": seg += n * 60
			"h", "hora", "horas": seg += n * 3600
			"d", "dia", "dias": seg += n * DIA
			"s", "sem", "semana", "semanas":
				# "s" é recusado: poderia ser segundo ou semana
				if r.get_string(2) == "s":
					break
				seg += n * 7 * DIA
			"mes", "meses", "mo": meses += n
			_: break
		pos = r.get_end()
	if pos != t.length() or (seg == 0 and meses == 0):
		push_error("Tempo inválido: '%s'. Use 10min, 2h, 3d, 2sem ou 1mes." % texto)
		return {}
	return {"seg": seg, "meses": meses}


## Soma o intervalo. Mês é de calendário: 31/01 + 1 mês = último dia de fevereiro.
static func somar(agora: int, intervalo: Dictionary) -> int:
	var fim := agora
	var meses := int(intervalo.meses)
	if meses > 0:
		var fuso := int(Time.get_time_zone_from_system().bias) * 60
		var d := Time.get_datetime_dict_from_unix_time(agora + fuso)
		var total: int = int(d.year) * 12 + int(d.month) - 1 + meses
		d.year = floori(total / 12.0)
		d.month = total % 12 + 1
		d.day = mini(d.day, _dias_no_mes(d.year, d.month))
		fim = Time.get_unix_time_from_datetime_dict(d) - fuso
	return fim + int(intervalo.seg)


## Escreve o intervalo sem arredondar: o rótulo sempre equivale ao prazo real.
static func rotular(intervalo: Dictionary) -> String:
	var partes: Array[String] = []
	var meses := int(intervalo.meses)
	if meses > 0:
		partes.append("%d %s" % [meses, "mês" if meses == 1 else "meses"])
	var s := int(intervalo.seg)
	if s > 0 and s % (7 * DIA) == 0:
		partes.append("%d sem" % (s / (7 * DIA)))
		s = 0
	for u in [[DIA, "d"], [3600, "h"], [60, "min"], [1, "s"]]:
		var n: int = s / int(u[0])
		if n > 0:
			partes.append("%d %s" % [n, u[1]])
			s -= n * int(u[0])
	return " ".join(partes)


static func _dias_no_mes(ano: int, mes: int) -> int:
	if mes == 2:
		var bissexto := (ano % 4 == 0 and ano % 100 != 0) or ano % 400 == 0
		return 29 if bissexto else 28
	return 30 if mes in [4, 6, 9, 11] else 31


# ------------------------------------------------------ Cálculo dos botões

func _opcoes_fixas(carta: Dictionary) -> Dictionary:
	var r := {}
	for b in BOTOES:
		var tempo := ler_tempo(config.fixo[b])
		if tempo.is_empty():
			return {}
		var c := carta.duplicate(true)
		if b == ERREI and carta.estado == "revisao":
			c.lapsos = int(c.lapsos) + 1
		c.estado = "revisao"
		c.passo = 0
		c.intervalo_dias = maxi(1, ceili(_segundos(tempo) / float(DIA)))
		if float(c.ease) <= 0.0:
			c.ease = config.ease_inicial
		r[b] = _opcao(c, tempo)
	return r


func _opcoes_passos(carta: Dictionary, textos: Array, reaprendendo: bool) -> Dictionary:
	var passos: Array[int] = []
	for t in textos:
		var tempo := ler_tempo(t)
		if tempo.is_empty():
			return {}
		passos.append(_segundos(tempo))

	var dias_bom := _dias(config.intervalo_graduacao)
	var dias_facil := _dias(config.intervalo_facil)
	if reaprendendo:
		dias_bom = maxi(1, int(carta.intervalo_dias))
		dias_facil = dias_bom + 1

	if passos.is_empty():
		var direto := _graduar(carta, dias_bom)
		return {ERREI: direto, DIFICIL: direto, BOM: direto,
			FACIL: _graduar(carta, dias_facil)}

	var i := clampi(int(carta.passo), 0, passos.size() - 1)

	# Difícil: média dos 2 primeiros no passo inicial; depois repete o atual.
	var seg_dificil := passos[i]
	if i == 0:
		if passos.size() > 1:
			seg_dificil = roundi((passos[0] + passos[1]) / 2.0)
		else:
			seg_dificil = mini(roundi(passos[0] * 1.5), passos[0] + DIA)

	var ultimo := i == passos.size() - 1
	return {
		ERREI: _no_passo(carta, 0, passos[0], reaprendendo),
		DIFICIL: _no_passo(carta, i, seg_dificil, reaprendendo),
		BOM: _graduar(carta, dias_bom) if ultimo
			else _no_passo(carta, i + 1, passos[i + 1], reaprendendo),
		FACIL: _graduar(carta, dias_facil),
	}


func _opcoes_revisao(carta: Dictionary, agora: int) -> Dictionary:
	var atual := maxi(1, int(carta.intervalo_dias))
	var ease := maxf(EASE_MINIMO, float(carta.ease))
	var atraso := maxi(0, floori((agora - int(carta.vence_em)) / float(DIA)))

	# Cada botão fica pelo menos 1 dia acima do anterior.
	var dificil := _limitar(atual * config.mult_dificil, atual + 1)
	var bom := _limitar((atual + atraso / 2.0) * ease, dificil + 1)
	var facil := _limitar((atual + atraso) * ease * config.bonus_facil, bom + 1)

	var c_dificil := carta.duplicate(true)
	c_dificil.ease = maxf(EASE_MINIMO, ease - 0.15)
	var c_facil := carta.duplicate(true)
	c_facil.ease = ease + 0.15

	# Errei: perde ease, reduz o intervalo e entra em reaprendizado.
	var c_errei := carta.duplicate(true)
	c_errei.ease = maxf(EASE_MINIMO, ease - 0.20)
	c_errei.lapsos = int(c_errei.lapsos) + 1
	c_errei.intervalo_dias = maxi(_dias(config.intervalo_minimo),
		roundi(atual * config.novo_intervalo))

	var op_errei: Dictionary
	if config.passos_reaprendizado.is_empty():
		op_errei = _graduar(c_errei, c_errei.intervalo_dias)
	else:
		var tempo := ler_tempo(config.passos_reaprendizado[0])
		if tempo.is_empty():
			return {}
		op_errei = _no_passo(c_errei, 0, _segundos(tempo), true)

	return {
		ERREI: op_errei,
		DIFICIL: _graduar(c_dificil, dificil),
		BOM: _graduar(carta, bom),
		FACIL: _graduar(c_facil, facil),
	}


# ------------------------------------------------------------ Auxiliares

func _limitar(dias: float, minimo: int) -> int:
	var maximo := _dias(config.intervalo_maximo)
	return mini(maxi(roundi(dias * config.modificador), minimo), maximo)


func _graduar(carta: Dictionary, dias: int) -> Dictionary:
	var c := carta.duplicate(true)
	c.estado = "revisao"
	c.passo = 0
	c.intervalo_dias = dias
	if float(c.ease) <= 0.0:
		c.ease = config.ease_inicial
	return _opcao(c, {"seg": dias * DIA, "meses": 0})


func _no_passo(carta: Dictionary, passo: int, seg: int, reaprendendo: bool) -> Dictionary:
	var c := carta.duplicate(true)
	c.estado = "reaprendendo" if reaprendendo else "aprendendo"
	c.passo = passo
	return _opcao(c, {"seg": seg, "meses": 0})


func _opcao(carta: Dictionary, intervalo: Dictionary) -> Dictionary:
	return {"intervalo": intervalo, "rotulo": rotular(intervalo), "carta": carta}


## Só para cálculo interno do MODO_ANKI, em que 1 mês vale 30 dias.
static func _segundos(tempo: Dictionary) -> int:
	return int(tempo.seg) + int(tempo.meses) * 30 * DIA


static func _dias(texto: String) -> int:
	var tempo := ler_tempo(texto)
	return 1 if tempo.is_empty() else maxi(1, ceili(_segundos(tempo) / float(DIA)))
