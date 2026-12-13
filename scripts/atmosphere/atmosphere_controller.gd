extends Node
class_name AtmosphereController
## Controlador central do ambiente: céu, Sol, Lua, estrelas, nuvens, clima,
## chuva, relâmpagos e molhagem das superfícies.
##
## É o ÚNICO nó que escreve no `Environment`, no shader de céu e nas luzes
## celestiais. O `DayNightCycle` continua sendo a autoridade sobre o RELÓGIO e
## delega a aplicação visual para cá (evita dois sistemas disputando o Sol).
##
## Modos:
##  • AUTOMÁTICO (`auto`): o relógio avança e o clima muda sozinho.
##  • MANUAL: o jogador define hora/clima/fase lunar (para testar condições).
##
## Desempenho: o céu é um único sky shader; as nuvens animam por uniform
## (`cloud_time`) sem recalcular o cubemap em tempo real (process_mode
## incremental). Nada é recriado por frame.

signal weather_changed(id: String, label: String)

var config: AtmosphereConfig
var weather: WeatherSystem
var fx: AtmosphereFX

var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _env: Environment
var _sky_mat: ShaderMaterial
var _kit: ScenarioKit
var _day_night: DayNightCycle
## Pós-processamento de color grading (criado e possuído por este controlador).
var color_grade: ColorGrade

var _celestial: Dictionary = {}
var _cloud_time: float = 0.0
var _wetness: float = 0.0
## Emitido quando a molhagem muda o suficiente para valer uma atualização
## visual (escoamento da sarjeta). Evita polling por frame.
signal wetness_changed(value: float)
## Último valor emitido (para histerese).
var _wetness_emitted: float = -1.0
## Vento das árvores (0..1), suavizado a partir do `wind` do clima
## (improve-urban-trees, D4). Emitido com histerese para não reescrever os
## uniforms a cada frame quando o clima está estável.
signal wind_changed(value: float)
## Variação máxima do vento das árvores por segundo (sem trancos nas trocas).
const WIND_RATE := 0.35
var _wind: float = -1.0
var _wind_emitted: float = -1.0
var _manual: bool = false

## Base values of the materials we darken when wet (key -> {mat, albedo, rough, metal}).
var _wet_mats: Array[Dictionary] = []
## Last applied sun energy (for tests).
var _last_sun_energy: float = 0.0
var _last_moon_energy: float = 0.0
var _flash: float = 0.0

## Aplicação dos valores-base das superfícies molháveis.
## Superfícies que escurecem e ficam espelhadas com a chuva.
##
## `curb` entrou aqui junto com o refinamento da infraestrutura: o pano de
## sarjeta e o topo do meio-fio são concreto exposto e precisam molhar
## junto com o asfalto, senão a guia fica com aspecto seco no meio da rua
## molhada. `drain_void` fica FORA de propósito: é o interior da caixa,
## que deve permanecer escuro e sem reflexo.
const WET_SURFACES := ["asphalt", "asphalt_avenue", "sidewalk", "concrete",
	"bike_lane", "curb", "road_paint_white", "road_paint_yellow"]


func setup(sun: DirectionalLight3D, environment: Environment, kit: ScenarioKit,
		cfg: AtmosphereConfig = null) -> void:
	config = cfg if cfg != null else AtmosphereConfig.default()
	_sun = sun
	_env = environment
	_kit = kit
	_build_sky_material()
	_build_moon_light()
	_cache_wet_materials()

	weather = WeatherSystem.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(config, WeatherTypes.CLEAR)
	weather.weather_changed.connect(_on_weather_changed)

	fx = AtmosphereFX.new()
	fx.name = "FX"
	add_child(fx)
	fx.flash_seconds = config.lightning_flash_seconds

	# Pós-processamento de color grading (cinematográfico, compatível com o
	# renderer Compatibility). Fica na árvore como CanvasLayer de camada baixa.
	color_grade = ColorGrade.new()
	color_grade.name = "ColorGrade"
	add_child(color_grade)

	_configure_environment_tonemap()
	set_process(true)
	_apply_all(0.0)


func bind_day_night(dn: DayNightCycle) -> void:
	_day_night = dn
	_apply_all(0.0)


## Configura o Environment para a nova identidade visual: tonemap filmico,
## ajustes NEUTROS (a saturação/contraste agora vêm do shader de grade, por
## canal e por horário) e GLOW (bloom) controlado — que também realça o Sol,
## a Lua, os relâmpagos e as luminárias.
func _configure_environment_tonemap() -> void:
	if _env == null:
		return
	# Filmic: preserva detalhes nas altas-luzes (evita o "estouro" do ACES
	# quando combinado com saturação alta). Exposição um pouco abaixo de 1.
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 0.85
	_env.tonemap_white = 6.0
	# Ajustes do Environment NEUTROS: o color grading por shader assume o
	# controle (antes era saturation 1.10 = causa do exagero de cor).
	_env.adjustment_enabled = true
	_env.adjustment_brightness = 1.0
	_env.adjustment_contrast = 1.0
	_env.adjustment_saturation = 1.0
	# BLOOM (Glow): realça fontes luminosas (sol, lua, lâmpadas, raios) com
	# halo suave. `glow_bloom` fica em 0: ele soma um borrão da CENA INTEIRA e
	# era o que transformava o Sol num "leque branco" cobrindo o céu. Com o
	# limiar alto, só o que é realmente brilhante (disco, lâmpadas) floresce.
	_env.glow_enabled = true
	_env.glow_intensity = config.bloom_intensity
	_env.glow_strength = 1.0
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = config.bloom_threshold
	_env.glow_hdr_scale = 1.0
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT


# ------------------------------------------------------------ Construção ---

func _build_sky_material() -> void:
	if _env == null:
		return
	# Reaproveita o Sky existente se houver; senão cria um.
	var sky: Sky = _env.sky
	if sky == null:
		sky = Sky.new()
		_env.sky = sky
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load("res://shaders/sky_atmosphere.gdshader")
	sky.sky_material = _sky_mat
	# O cubemap de radiância NÃO é usado para ambiente (ambient usa cor), então
	# atualizamos de forma incremental para economizar GPU.
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	# Fundo = céu procedural (mantém o mundo coerente com o horizonte).
	_env.background_mode = Environment.BG_SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_sky_contribution = 0.0
	# Aplica as paletas configuráveis ao shader.
	_sky_mat.set_shader_parameter("day_zenith", config.sky_day_zenith)
	_sky_mat.set_shader_parameter("day_horizon", config.sky_day_horizon)
	_sky_mat.set_shader_parameter("night_zenith", config.sky_night_zenith)
	_sky_mat.set_shader_parameter("night_horizon", config.sky_night_horizon)
	_sky_mat.set_shader_parameter("sunset_color", config.sky_sunset)
	_sky_mat.set_shader_parameter("milky_way_strength", config.milky_way_strength)
	# Mapa de albedo REAL da Lua (foto de lua cheia processada). Se o arquivo
	# não existir, o shader cai na superfície procedural (strength = 0).
	_apply_moon_texture()
	# Textura de ruído TILEÁVEL das nuvens (gerada por tools/make_cloud_noise.py).
	# Substitui o ruído procedural por pixel: uma amostra de textura com mipmaps
	# custa muito menos que um fbm de 4 oitavas e tem bordas definidas de graça.
	var cloud_tex: Texture2D = load(CLOUD_NOISE_PATH) as Texture2D
	if cloud_tex != null:
		_sky_mat.set_shader_parameter("cloud_noise", cloud_tex)
	else:
		push_warning("cloud_noise.png ausente — rode tools/make_cloud_noise.py")


## Textura de ruído das nuvens (512x512, RGB: forma/detalhe/fiapos).
const CLOUD_NOISE_PATH := "res://resources/cloud_noise.png"


## Vento das nuvens em unidades de TEXTURA por segundo.
##
## O shader amostra `cloud_noise` com UV = projeção_planar + cloud_wind*time.
## Como a textura é tileável e a projeção não tem polo, a deriva atravessa o
## céu em vários minutos sem costura nem tremor.
##
## Duas direções (base e alta) criam cisalhamento entre as camadas — é o que dá
## a paralaxe: a camada baixa corre mais rápido que a alta.
const CLOUD_WIND_BASE := Vector2(0.0042, 0.0011)
const CLOUD_WIND_CIRRUS_SCALE := 0.30


## Carrega e aplica as texturas REAIS da Lua (NASA LRO) ao shader.
##
## São duas resoluções (1024 e 2048) de albedo + heightmap, importadas uma única
## vez e reaproveitadas. A 1024 serve as escalas pequenas; a 2048 entra só nas
## escalas grandes (>= 2.35x), onde o disco ocupa muitos pixels na tela e a
## 1024 pixelizaria. Se faltarem, o shader desenha o disco com albedo neutro
## (sem crateras) — nunca com ruído procedural, que produzia o aspecto de
## "nuvem".
const MOON_TEX_HI_THRESHOLD := 2.35

var _moon_albedo_lo: Texture2D
var _moon_height_lo: Texture2D
var _moon_albedo_hi: Texture2D
var _moon_height_hi: Texture2D
## Qual conjunto está aplicado agora (evita trocar a textura a cada frame).
var _moon_tex_is_hi: bool = false


func _apply_moon_texture() -> void:
	if _sky_mat == null:
		return
	_moon_albedo_lo = load("res://resources/moon/moon_albedo.png") as Texture2D
	_moon_height_lo = load("res://resources/moon/moon_height.png") as Texture2D
	_moon_albedo_hi = load("res://resources/moon/moon_albedo_2k.png") as Texture2D
	_moon_height_hi = load("res://resources/moon/moon_height_2k.png") as Texture2D
	# Se a 2k não existir, usa a 1k também nas escalas grandes.
	if _moon_albedo_hi == null:
		_moon_albedo_hi = _moon_albedo_lo
	if _moon_height_hi == null:
		_moon_height_hi = _moon_height_lo
	_set_moon_texture(false)


## Troca o conjunto de texturas conforme a escala aparente.
func _set_moon_texture(hi: bool) -> void:
	if _sky_mat == null or hi == _moon_tex_is_hi:
		return
	_moon_tex_is_hi = hi
	var albedo := _moon_albedo_hi if hi else _moon_albedo_lo
	var height := _moon_height_hi if hi else _moon_height_lo
	if albedo != null:
		_sky_mat.set_shader_parameter("moon_albedo", albedo)
	if height != null:
		_sky_mat.set_shader_parameter("moon_height", height)


func _build_moon_light() -> void:
	if _sun == null:
		return
	# Direcional próprio para o luar (o Sol é a outra luz direcional).
	_moon = DirectionalLight3D.new()
	_moon.name = "MoonLight"
	_moon.light_color = config.moon_color
	_moon.light_energy = 0.0
	_moon.shadow_enabled = false
	_moon.light_angular_distance = 0.8
	# Irmão do Sol (mesmo pai) para não herdar transformações estranhas.
	_sun.get_parent().add_child(_moon)


func _cache_wet_materials() -> void:
	_wet_mats.clear()
	if _kit == null:
		return
	for key in WET_SURFACES:
		var mat: StandardMaterial3D = _kit.get(key) as StandardMaterial3D
		if mat == null:
			continue
		_wet_mats.append({
			"mat": mat,
			"albedo": mat.albedo_color,
			"roughness": mat.roughness,
			"metallic": mat.metallic,
		})


# ----------------------------------------------------------- Modo manual ---

func set_manual(enabled: bool) -> void:
	_manual = enabled
	if _day_night != null:
		_day_night.auto_advance = not enabled
	weather.set_auto(not enabled)


func is_manual() -> bool:
	return _manual


## Define hora, clima e/ou fase lunar manualmente (entra em modo manual).
func set_hour(h: float) -> void:
	if _day_night != null:
		_day_night.set_hour(h)


func set_weather(id: String, immediate: bool = false) -> void:
	weather.set_weather(id, immediate)
	_apply_all(0.0)


## Fixa a fase lunar (0..1) — sobrepõe o calendário até ser liberado.
func set_moon_phase(phase: float) -> void:
	_manual_moon_phase = fposmod(phase, 1.0)
	_has_manual_moon = true
	_apply_all(0.0)


func clear_moon_phase_override() -> void:
	_has_manual_moon = false


var _manual_moon_phase: float = 0.5
var _has_manual_moon: bool = false
## Escala lunar forçada (0 = usar a da noite). Só para testes/capturas.
var _manual_moon_scale: float = 0.0


## Força a escala aparente da Lua (0 volta a usar o sorteio por noite).
func set_moon_scale(scale: float) -> void:
	_manual_moon_scale = maxf(0.0, scale)
	_apply_all(0.0)


## Escala aparente atual do disco lunar.
func moon_scale() -> float:
	return float(_celestial.get("moon_scale", 1.0))


## Oclusão atmosférica atual da Lua (0 limpo → 1 encoberta).
func moon_occlusion() -> float:
	return float(_celestial.get("moon_occlusion", 0.0))


## Inclinação forçada do eixo dos chifres (graus). < 0 = usar a sorteada.
var _manual_moon_tilt: float = -1.0


## Força a inclinação do eixo dos chifres (graus). < 0 volta ao sorteio.
func set_moon_tilt(deg: float) -> void:
	_manual_moon_tilt = deg
	_apply_all(0.0)


## Inclinação atual do eixo dos chifres (graus).
func moon_tilt() -> float:
	return _moon_tilt_current()


## Oclusão forçada da Lua (0..1). < 0 = usar a do clima.
## 1.0 esconde a Lua por completo — usado no teste "céu com vs sem Lua".
var _manual_moon_occlusion: float = -1.0


func set_moon_occlusion_override(value: float) -> void:
	_manual_moon_occlusion = value
	_apply_all(0.0)


func _moon_occlusion_current(wp: Dictionary) -> float:
	if _manual_moon_occlusion >= 0.0:
		return _manual_moon_occlusion
	return _moon_occlusion_from_weather(wp)


func _moon_tilt_current() -> float:
	if _manual_moon_tilt >= 0.0:
		return _manual_moon_tilt
	return float(_celestial.get("moon_tilt", config.moon_tilt_deg))


# --------------------------------------------------------------- Process ---

func _process(delta: float) -> void:
	_apply_all(delta)


## Aplica o estado IMEDIATAMENTE (delta 0), sem avançar animações. Usado pelo
## `DayNightCycle` quando o horário muda (tecla N, testes, restauração de save)
## para que o Sol, o céu e o ambiente reflitam a hora na mesma chamada.
func apply_now() -> void:
	_apply_all(0.0)


## Aplica tudo. `delta` alimenta animações (nuvens, clima, chuva, relâmpago).
func _apply_all(delta: float) -> void:
	var hour := 0.0
	var day := 0
	if _day_night != null:
		hour = _day_night.current_hour()
		day = _day_night.current_day()
	else:
		hour = 9.0

	# 1) Astronomia. A aparência lunar (fase + escala aparente) é sorteada por
	# NOITE dentro de `CelestialSystem` e fica estável até a próxima meia-noite.
	_celestial = CelestialSystem.compute(hour, day, config.lunar_cycle_days,
		config.moon_seed, config.moon_scale_min, config.moon_scale_max)
	if _has_manual_moon:
		_celestial["moon_phase"] = _manual_moon_phase
		_celestial["moon_phase_index"] = CelestialSystem.phase_index(_manual_moon_phase)
		_celestial["moon_illumination"] = (1.0 - cos(TAU * _manual_moon_phase)) * 0.5
		var elev: float = _celestial["moon_elevation"]
		var above := smoothstep(-0.05, 0.10, elev)
		_celestial["moon_brightness"] = above * (0.06 + 0.94 * float(_celestial["moon_illumination"]))
	# Escala aparente fixa da noite (pode ser sobreposta manualmente).
	if _manual_moon_scale > 0.0:
		_celestial["moon_scale"] = _manual_moon_scale

	var day_factor := float(_celestial["day_factor"])
	var night := day_factor < 0.5

	# 2) Clima (transições suaves).
	if weather != null:
		weather.tick(delta, night)
	var wp := weather.params if weather != null else WeatherTypes.get_preset(WeatherTypes.CLEAR)

	# 3) Relâmpagos.
	if fx != null:
		var lightning_on := float(wp.get("lightning", 0.0)) > 0.01 and float(wp.get("rain", 0.0)) > 0.2
		fx.lightning_rate = config.lightning_base_rate * float(wp.get("lightning", 0.0))
		fx.flash_strength = config.lightning_flash_strength
		_flash = fx.tick_lightning(delta, lightning_on)
	else:
		_flash = 0.0

	# 4) Aplica céu, luzes, ambiente e clima.
	_apply_sky(day_factor, wp, delta)
	_apply_lights(day_factor, wp)
	_apply_environment(day_factor, wp)
	_apply_wetness(wp, delta)
	_apply_wind(wp, delta)
	_apply_rain(wp)

	# 5) Color grading cinematográfico (acompanha hora e clima).
	if color_grade != null:
		color_grade.update_grade(hour, day_factor, wp)


func _apply_sky(day_factor: float, wp: Dictionary, delta: float) -> void:
	if _sky_mat == null:
		return
	var sun_dir: Vector3 = _celestial["sun_dir"]
	var moon_dir: Vector3 = _celestial["moon_dir"]

	# Animação das nuvens (independente do tempo do engine → pausável/testável).
	var speed := config.cloud_speed * float(wp.get("cloud_speed_mult", 1.0)) \
		* (1.0 + float(wp.get("wind", 0.0)) * 0.6)
	_cloud_time += delta * speed

	var storm := float(wp.get("storminess", 0.0))
	var day := day_factor
	# Cobertura efetiva: base do clima + leve aumento noturno/em tempestade.
	var coverage := clampf(float(wp.get("cloud_coverage", 0.1)), 0.0, 1.0)
	# Override de calibração (ferramentas): tem precedência sobre o clima.
	if _cloud_override_enabled:
		coverage = _cloud_override_cov
		wp = wp.duplicate()
		wp["cloud_density"] = _cloud_override_dens
		wp["cloud_kind"] = _cloud_override_kind

	_sky_mat.set_shader_parameter("sun_direction", sun_dir)
	_sky_mat.set_shader_parameter("moon_direction", moon_dir)
	_sky_mat.set_shader_parameter("sun_color", _sun_visual_color(day_factor))
	_sky_mat.set_shader_parameter("moon_color", config.moon_color)
	# Parâmetros artísticos da Lua (todos vindos do AtmosphereConfig).
	_sky_mat.set_shader_parameter("moon_earthshine", config.moon_earthshine)
	_sky_mat.set_shader_parameter("moon_halo_strength", config.moon_halo_strength)
	_sky_mat.set_shader_parameter("moon_albedo_max", config.moon_albedo_max)
	_sky_mat.set_shader_parameter("moon_relief", config.moon_relief)
	_sky_mat.set_shader_parameter("moon_lit_side", config.moon_lit_side)
	_sky_mat.set_shader_parameter("moon_edge_px", config.moon_edge_px)
	_sky_mat.set_shader_parameter("day_factor", day)
	_sky_mat.set_shader_parameter("sun_visibility", 1.0)
	_sky_mat.set_shader_parameter("moon_brightness", float(_celestial["moon_brightness"]))
	_sky_mat.set_shader_parameter("moon_phase", float(_celestial["moon_phase"]))
	_sky_mat.set_shader_parameter("moon_scale", float(_celestial.get("moon_scale", 1.0)))
	_sky_mat.set_shader_parameter("moon_tilt_deg", _moon_tilt_current())
	# Textura: 2048 nas escalas grandes (>= 2.35x), 1024 nas pequenas.
	_set_moon_texture(float(_celestial.get("moon_scale", 1.0)) >= MOON_TEX_HI_THRESHOLD)
	_sky_mat.set_shader_parameter("moon_occlusion", _moon_occlusion_current(wp))
	_sky_mat.set_shader_parameter("cloud_coverage", coverage)
	_sky_mat.set_shader_parameter("cloud_density", float(wp.get("cloud_density", 0.5)))
	_sky_mat.set_shader_parameter("cloud_time", _cloud_time)
	_sky_mat.set_shader_parameter("cloud_speed", config.cloud_speed)
	# Vento: direção base escalada pelo vento do clima. A camada alta usa uma
	# fração disso no shader (paralaxe).
	var wind_mult := 1.0 + float(wp.get("wind", 0.0)) * 1.6
	# Override de debug: multiplicador fixo, ignorando o vento do clima.
	if _wind_override >= 0.0:
		wind_mult = _wind_override
	_sky_mat.set_shader_parameter("cloud_wind", CLOUD_WIND_BASE * wind_mult)
	_sky_mat.set_shader_parameter("storminess", storm)
	_sky_mat.set_shader_parameter("flash", _flash)
	# Morfologia das nuvens (cirrus/stratus/cumulus/cumulonimbus) por clima.
	# O WeatherSystem interpola `cloud_kind` durante a transição, então a forma
	# das nuvens evolui suavemente junto com a cobertura (nunca "troca de golpe").
	_sky_mat.set_shader_parameter("cloud_kind", float(wp.get("cloud_kind", 2.0)))
	_sky_mat.set_shader_parameter("cloud_projection", config.cloud_projection)

	# God rays: mais evidentes com o Sol baixo (amanhecer/pôr) e em atmosferas
	# com neblina/nuvens; reduzidos em céu totalmente limpo ao meio-dia. A
	# intensidade é modulada pela config (settings de qualidade) e pela altura
	# do Sol — nunca estáticos.
	var sun_elev := float(_celestial["sun_elevation"])
	var fog_i := clampf(float(wp.get("fog", 0.0)), 0.0, 1.0)
	var low_sun := 1.0 - smoothstep(0.02, 0.5, absf(sun_elev))
	var base_rays := config.godray_strength
	var rays := base_rays * (0.35 + 0.65 * low_sun) * (0.6 + 0.4 * fog_i + 0.3 * coverage)
	# Ao meio-dia com céu limpo, feixes quase invisíveis (evita "mancha").
	if sun_elev > 0.6 and coverage < 0.3:
		rays *= 0.35
	_sky_mat.set_shader_parameter("godray_strength", clampf(rays, 0.0, 2.0))
	_sky_mat.set_shader_parameter("godray_occlusion", clampf(coverage * 0.7 + storm * 0.6, 0.0, 1.0))

	# Estrelas: mais visíveis em noites limpas (pouca nuvem/neblina).
	var clear := 1.0 - clampf(coverage, 0.0, 1.0)
	var fog_dim := 1.0 - clampf(float(wp.get("fog", 0.0)), 0.0, 1.0) * 0.7
	var star := config.star_intensity * config.star_visibility_clear * (0.25 + 0.75 * clear) * fog_dim
	_sky_mat.set_shader_parameter("star_intensity", star)

	# OCLUSÃO DO SOL PELAS NUVENS (1 cálculo leve por frame).
	#
	# O disco e a aura do Sol são multiplicados por (1 - oclusão). Reaproveita a
	# mesma fórmula da Lua (`_cloud_occlusion_from_weather`), então Sol e Lua
	# reagem de forma consistente ao mesmo clima — sem duplicar lógica.
	var sun_occ := _cloud_occlusion_from_weather(wp)
	_celestial["sun_occlusion"] = sun_occ
	_sky_mat.set_shader_parameter("sun_cloud_occlusion", sun_occ)


## Oclusão atmosférica por nuvens em função do clima (0 limpo → 1 encoberto).
##
## FUNÇÃO PURA: só lê `wp`, não escreve em nada. É usada tanto pela Lua quanto
## pelo Sol, garantindo que os dois reajam de forma CONSISTENTE ao mesmo clima
## (sem duplicar a fórmula em dois lugares).
##
## Combina cobertura, densidade, chuva e neblina. Nuvens densas e tempestades
## escondem quase por completo; neblina apaga e espalha o halo.
func _cloud_occlusion_from_weather(wp: Dictionary) -> float:
	var cov := clampf(float(wp.get("cloud_coverage", 0.0)), 0.0, 1.0)
	var dens := clampf(float(wp.get("cloud_density", 0.5)), 0.0, 1.0)
	var rain := clampf(float(wp.get("rain", 0.0)), 0.0, 1.0)
	var fog := clampf(float(wp.get("fog", 0.0)), 0.0, 1.0)
	var storm := clampf(float(wp.get("storminess", 0.0)), 0.0, 1.0)
	# Cobertura pesa mais quando as nuvens são densas (cumulonimbus esconde).
	var cloud := cov * lerpf(0.55, 1.0, dens)
	var occ := maxf(cloud, maxf(rain * 0.85, storm * 0.9))
	occ = maxf(occ, fog * 0.75)
	return clampf(occ, 0.0, 1.0)


## Oclusão da Lua: calcula, guarda em `_celestial` (HUD/testes) e devolve.
func _moon_occlusion_from_weather(wp: Dictionary) -> float:
	var occ := _cloud_occlusion_from_weather(wp)
	_celestial["moon_occlusion"] = occ
	return occ


func _sun_visual_color(day_factor: float) -> Color:
	var tw := float(_celestial.get("twilight", 0.0))
	var c := config.sun_color_night.lerp(config.sun_color_noon, day_factor)
	c = c.lerp(config.sun_color_warm, tw * 0.7)
	return c


func _apply_lights(day_factor: float, wp: Dictionary) -> void:
	var sun_elev := float(_celestial["sun_elevation"])
	var tw := float(_celestial.get("twilight", 0.0))
	var overcast := clampf(float(wp.get("cloud_coverage", 0.0)) * 0.7
		+ float(wp.get("storminess", 0.0)) * 0.6, 0.0, 0.85)

	if _sun != null:
		# Direção: o Sol nasce no LESTE (+X) e se põe no OESTE (−X).
		_orient_light(_sun, _celestial["sun_dir"])
		# Energia: dia → noite; nublado/tempestade reduzem a luz direta.
		var e := lerpf(config.sun_energy_night, config.sun_energy_day, day_factor)
		e *= lerpf(1.0, 0.35, overcast)
		# Clarão de relâmpago soma luz solar temporária.
		e += _flash * 0.8
		_sun.light_energy = e
		_last_sun_energy = e
		var color := config.sun_color_night.lerp(config.sun_color_noon, day_factor)
		color = color.lerp(config.sun_color_warm, tw * 0.65)
		_sun.light_color = color
		# SOMBRA DO SOL: só com energia E elevação suficientes.
		#
		# Com o Sol abaixo do horizonte (energia ~0.06) ou rasante, o shadow
		# map direcional cobre uma área enorme com poucos texels: o chão ganha
		# FAIXAS PARALELAS que partem do horizonte e mudam com a câmera. A
		# sombra também não acrescenta leitura quando quase não há luz direta.
		# A força da sombra faz FADE suave entre os limiares (sem pop).
		var shadow_strength := _sun_shadow_strength(e, sun_elev, overcast)
		_sun.shadow_enabled = shadow_strength > 0.001
		_sun.shadow_opacity = lerpf(0.35, 0.85, day_factor) \
			* lerpf(1.0, 0.6, overcast) * shadow_strength
		_sun.shadow_blur = lerpf(1.6, 1.0, day_factor) + overcast * 1.5
		# Distância das sombras: curta à noite (texels densos), longa de dia.
		_sun.directional_shadow_max_distance = lerpf(
			config.sun_shadow_distance_night, config.sun_shadow_distance_day,
			day_factor)

	if _moon != null:
		# DIREÇÃO da sombra lunar é separada da posição VISUAL do astro: usa o
		# mesmo vetor do céu, mas com elevação limitada a ~30° no mínimo, para
		# nunca projetar sombra em ângulo rasante (fonte de listras).
		_orient_light(_moon, _moon_light_dir(_celestial["moon_dir"]))
		var me := config.moon_energy_max * float(_celestial["moon_brightness"])
		# Nuvens/neblina atenuam o luar. Usa a MESMA oclusão do disco, para a
		# luz e a imagem da Lua contarem a mesma história (coerência visual).
		var occ := clampf(float(_celestial.get("moon_occlusion", 0.0)), 0.0, 1.0)
		me *= lerpf(1.0, 0.18, occ)
		me += _flash * 0.4
		_moon.light_energy = me
		_last_moon_energy = me
		# SOMBRAS DA LUA: desligadas por padrão (constante de configuração).
		# Com luar fraco a sombra não acrescenta leitura e, em ângulo rasante,
		# gera listras no chão. Só ligue se ficarem estáveis.
		_moon.shadow_enabled = config.moon_shadows_enabled


## Força (0..1) da sombra do Sol, com fade suave entre os limiares de energia
## e elevação. 0 = desligada; 1 = força cheia.
func _sun_shadow_strength(energy: float, elevation: float,
		overcast: float) -> float:
	var fade := maxf(config.sun_shadow_fade_range, 0.001)
	var by_energy := smoothstep(config.sun_shadow_min_energy,
		config.sun_shadow_min_energy + fade, energy)
	var by_elev := smoothstep(config.sun_shadow_min_elevation,
		config.sun_shadow_min_elevation + fade, elevation)
	return by_energy * by_elev * lerpf(1.0, 0.6, overcast)


## Direção da LUZ lunar com elevação mínima garantida (~30°).
##
## A posição VISUAL da Lua no céu continua a mesma; só a direção usada para a
## luz/sombra é "levantada" quando o astro está baixo. Isso evita sombras
## rasantes (que viram faixas) e mantém a luz coerente com a fase.
const MOON_LIGHT_MIN_ELEVATION := 0.50   # sen(30°)

## Densidade de fog correspondente à neblina CHEIA (`fog` do clima = 1.0).
##
## É a referência para normalizar o peso da neblina no céu (`fog_sky_mix`).
## Existe como constante para que a coerência céu↔cenário não dependa do valor
## de `fog` escolhido no preset: antes a Neblina usava `fog = 0.6`, o peso no céu
## chegava só a 0.51 e o céu continuava azul saturado (defeito D4).
const FOG_REFERENCE := 0.050

func _moon_light_dir(dir: Vector3) -> Vector3:
	var d := dir.normalized()
	if d.y >= MOON_LIGHT_MIN_ELEVATION:
		return d
	# Mantém o azimute e sobe a elevação até o mínimo, preservando a direção
	# horizontal (a luz continua vindo "do lado da Lua").
	var horizontal := Vector3(d.x, 0.0, d.z)
	if horizontal.length_squared() < 1e-6:
		horizontal = Vector3.FORWARD
	horizontal = horizontal.normalized()
	var h := sqrt(maxf(1.0 - MOON_LIGHT_MIN_ELEVATION * MOON_LIGHT_MIN_ELEVATION,
		0.0))
	return (horizontal * h + Vector3.UP * MOON_LIGHT_MIN_ELEVATION).normalized()


## Orienta uma DirectionalLight3D para que a luz venha de `dir` (do chão para
## o astro). A luz viaja em −Z local; apontamos −Z para −dir.
func _orient_light(light: DirectionalLight3D, dir: Vector3) -> void:
	var d := dir.normalized()
	var travel := -d
	var up := Vector3.UP
	if absf(d.dot(Vector3.UP)) > 0.99:
		up = Vector3.FORWARD
	light.look_at_from_position(light.global_position, light.global_position + travel, up)


func _apply_environment(day_factor: float, wp: Dictionary) -> void:
	if _env == null:
		return
	var tw := float(_celestial.get("twilight", 0.0))
	var storm := clampf(float(wp.get("storminess", 0.0)), 0.0, 1.0)
	var rain := clampf(float(wp.get("rain", 0.0)), 0.0, 1.0)
	var fog_i := clampf(float(wp.get("fog", 0.0)), 0.0, 1.0)

	# Cor ambiente.
	var amb := config.ambient_night.lerp(config.ambient_day, day_factor)
	amb = amb.lerp(config.ambient_dusk, tw * 0.4)
	# Tempestade/noite escurece levemente, mas nunca abaixo do piso jogável.
	var darken := storm * 0.18 + rain * 0.08
	amb = amb.darkened(darken * (1.0 - day_factor * 0.5))
	_env.ambient_light_color = amb

	# Energia ambiente: de dia é BAIXA (o Sol ilumina o cenário); de noite é um
	# piso alto para manter o mundo jogável. O piso mínimo só vale no escuro —
	# aplicá-lo de dia estouraria as superfícies claras.
	var e := lerpf(config.ambient_energy_night, config.ambient_energy_day, day_factor)
	var floor_now := lerpf(config.ambient_energy_floor, 0.0, day_factor)
	e = maxf(e, floor_now)
	e += _flash * 0.9
	_env.ambient_light_energy = e

	# Nevoeiro: base + neblina do clima + chuva/ tempestade reduzem visibilidade.
	var fog_base := 0.0011
	var fog_density := fog_base + fog_i * FOG_REFERENCE + rain * 0.010 + storm * 0.012
	_env.fog_enabled = true
	_env.fog_density = fog_density
	# COR DA FOG.
	#
	# `amb` é azul de dia (0.62, 0.70, 0.82), então a fog herdava um azul
	# saturado e o céu enevoado continuava azul — a neblina real é
	# CINZA-ESBRANQUIÇADA. Por isso o alvo claro é quase neutro (só um resíduo
	# de azul, 0.86/0.88/0.90) e a mistura com ele cresce com a densidade da
	# neblina: sem neblina a fog acompanha o ambiente (como antes), com neblina
	# cheia ela vai para o branco-acinzentado.
	var fog_target := Color(0.86, 0.88, 0.90)
	var fog_neutral := clampf(fog_i, 0.0, 1.0)
	var fog_col := amb.lerp(fog_target, day_factor * 0.7)
	fog_col = fog_col.lerp(fog_target, fog_neutral * 0.85)
	if storm > 0.4:
		fog_col = fog_col.lerp(Color(0.30, 0.32, 0.36), storm * 0.5)
	_env.fog_light_color = fog_col
	# Relâmpago clareia o nevoeiro.
	if _flash > 0.01:
		_env.fog_light_color = _env.fog_light_color.lightened(_flash * 0.4)

	# ---------------------------------------------------------------------
	# COERÊNCIA DO CÉU COM A NEBLINA (D4)
	# ---------------------------------------------------------------------
	#
	# O shader do céu tem `render_mode disable_fog`, então a fog do Environment
	# NUNCA o atinge: com Neblina ativa o cenário ficava enevoado e o céu
	# continuava azul saturado, com nuvens contrastadas — dois mundos
	# diferentes. Aqui a MESMA cor (`fog_col`) e a MESMA densidade que pintam o
	# cenário são publicadas como uniforms, e o shader mistura explicitamente.
	#
	# Uma única fonte de verdade: se a cor da fog mudar, o céu acompanha sem
	# ninguém precisar lembrar de sincronizar dois lugares.
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("fog_color", fog_col)
		# Peso no céu a partir da DENSIDADE (não do parâmetro `fog` do clima):
		# assim o valor acompanha qualquer combinação de neblina + chuva +
		# tempestade, e não só a neblina pura.
		#
		# A normalização usa `FOG_REFERENCE` = densidade da neblina CHEIA, então
		# `fog_i = 1` dá exatamente o topo da faixa (0.85). Sem essa referência,
		# o teto dependia do valor de `fog` do preset e a Neblina ficava em 0.51
		# — ainda azul, que era o defeito D4.
		#
		# O fator é 1.0 (e não 0.85) porque o preset de Neblina usa `fog = 0.80`
		# e não 1.0: com 0.85 o peso chegava a 0.68, logo ABAIXO da faixa
		# 0.7–0.85 que o spec pede. Assim 0.80 de neblina → 0.80 de peso.
		var fog_from_density := clampf((fog_density - fog_base) / FOG_REFERENCE,
			0.0, 1.0)
		var sky_mix := clampf(fog_from_density, 0.0, 0.85)
		_sky_mat.set_shader_parameter("fog_sky_mix", sky_mix)
		# Nuvens: a neblina as esconde MAIS do que esbranquiça o fundo. Em
		# Neblina cheia elas ficam quase invisíveis (0.90), como no mundo real.
		var flatten := clampf(fog_from_density * 0.90, 0.0, 0.90)
		_sky_mat.set_shader_parameter("fog_cloud_flatten", flatten)


func _apply_wetness(wp: Dictionary, delta: float) -> void:
	var target := clampf(float(wp.get("wetness", 0.0)), 0.0, 1.0)
	# Superfícies secam devagar (evita "espelho" permanente após a chuva).
	var rate := 0.35 if target > _wetness else 0.08
	_wetness = move_toward(_wetness, target, delta * rate)
	if _wet_mats.is_empty():
		return
	for entry in _wet_mats:
		var mat: StandardMaterial3D = entry["mat"]
		var base_albedo: Color = entry["albedo"]
		var base_rough: float = entry["roughness"]
		var base_metal: float = entry["metallic"]
		# Molhado: escurece, fica mais liso e um pouco metálico. Com SSR ligado
		# (Forward+), a rugosidade baixa faz o asfalto REFLETIR os postes e o céu
		# — o efeito de "rua molhada" real, sem virar espelho.
		mat.albedo_color = base_albedo.darkened(_wetness * 0.30)
		mat.roughness = lerpf(base_rough, base_rough * 0.32, _wetness)
		mat.metallic = lerpf(base_metal, 0.30, _wetness)
	# Avisa o consumidor (escoamento da sarjeta) só quando muda de fato:
	# 2% de histerese evita reenviar uniform a cada frame em chuva estável.
	if absf(_wetness - _wetness_emitted) > 0.02:
		_wetness_emitted = _wetness
		wetness_changed.emit(_wetness)


func _apply_wind(wp: Dictionary, delta: float) -> void:
	var target := clampf(float(wp.get("wind", 0.0)), 0.0, 1.0)
	if _wind < 0.0:
		_wind = target
	else:
		_wind = move_toward(_wind, target, delta * WIND_RATE)
	if absf(_wind - _wind_emitted) > 0.005:
		_wind_emitted = _wind
		wind_changed.emit(_wind)


## Vento atual das árvores (0..1), já suavizado.
func wind() -> float:
	return maxf(_wind, 0.0)


## Nível de molhagem atual (0..1), após a suavização de
## `_apply_wetness`. Consumido pela infraestrutura viária para animar o
## escoamento da sarjeta em direção às bocas de lobo.
func wetness() -> float:
	return _wetness


func _apply_rain(wp: Dictionary) -> void:
	if fx == null:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	fx.set_rain(float(wp.get("rain", 0.0)), cam_pos)


# ---------------------------------------------------------------- Eventos ---

func _on_weather_changed(id: String, label: String) -> void:
	weather_changed.emit(id, label)


# ------------------------------------------------------------------ API ----

## Fator dia/noite atual (0..1) — usado pelo DayNightCycle para as janelas.
func day_factor() -> float:
	return float(_celestial.get("day_factor", 1.0))


func moon_phase() -> float:
	return float(_celestial.get("moon_phase", 0.5))


func moon_phase_illumination() -> float:
	return float(_celestial.get("moon_illumination", 0.5))


func rain_intensity() -> float:
	return weather.rain_intensity() if weather != null else 0.0


func fog_intensity() -> float:
	return weather.fog_intensity() if weather != null else 0.0


func moon_phase_name() -> String:
	return CelestialSystem.phase_name(moon_phase())


func sun_energy() -> float:
	return _last_sun_energy


func moon_energy() -> float:
	return _last_moon_energy


func current_weather_id() -> String:
	return weather.target_id if weather != null else WeatherTypes.CLEAR


func weather_label() -> String:
	return weather.target_label() if weather != null else ""


## Ajusta a escala de detalhe das nuvens (qualidade). 1 = padrão; < 1 usa
## menos oitavas (mais barato). O shader lê `cloud_detail`.
func set_cloud_scale(scale: float) -> void:
	_cloud_scale = clampf(scale, 0.3, 1.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("cloud_detail", _cloud_scale)


var _cloud_scale: float = 1.0


## Qualidade das nuvens: quantas camadas desenhar e quantas amostras de luz
## falsa usar. Vem do preset gráfico (ver GraphicsSettings.PRESETS).
##
##   layers = 1 → só a camada baixa (Econômico)
##   layers = 2 → baixa + cirros (Equilibrado/Alto)
##   light_samples = 0 → sem volume (só a forma) — Econômico
##   light_samples = 1 → 1 amostra deslocada ao Sol — Equilibrado
##   light_samples = 2 → 2 amostras, mais contraste — Alto
func set_cloud_quality(layers: float, light_samples: float) -> void:
	_cloud_layers = clampf(layers, 1.0, 2.0)
	_cloud_light_samples = clampf(light_samples, 0.0, 2.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("cloud_layers", _cloud_layers)
		_sky_mat.set_shader_parameter("cloud_light_samples", _cloud_light_samples)


func cloud_quality() -> Vector2:
	return Vector2(_cloud_layers, _cloud_light_samples)


var _cloud_layers: float = 2.0
var _cloud_light_samples: float = 1.0


## Ajusta o detalhe dos ASTROS (Sol/Lua) no céu: crateras da Lua, halo e
## gradiente do disco solar. Só o preset ALTO liga o conjunto completo; os
## presets inferiores usam um Sol/Lua mais simples (sem custo extra de ruído).
func set_celestial_detail(detail: float) -> void:
	_celestial_detail = clampf(detail, 0.0, 1.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("celestial_detail", _celestial_detail)


var _celestial_detail: float = 1.0


## Sobrescreve a cobertura/densidade/morfologia de nuvens por cima do clima.
## Usado por ferramentas de calibração (tools/calibrate_clouds_engine.gd) para
## varrer valores arbitrários de cobertura sem criar 20 climas novos.
## Passe `enabled = false` para voltar ao valor do clima.
var _cloud_override_enabled: bool = false
var _cloud_override_cov: float = 0.0
var _cloud_override_dens: float = 0.5
var _cloud_override_kind: float = 2.0


func set_cloud_override(cov: float, dens: float, kind: float) -> void:
	_cloud_override_enabled = true
	_cloud_override_cov = clampf(cov, 0.0, 1.0)
	_cloud_override_dens = clampf(dens, 0.0, 1.0)
	_cloud_override_kind = clampf(kind, 0.0, 3.0)
	# Reaplica imediatamente para a próxima captura já sair com o valor novo.
	_apply_sky(day_factor(), weather.params if weather != null else {}, 0.0)


func clear_cloud_override() -> void:
	_cloud_override_enabled = false


## Multiplicador de vento forçado (debug). `value < 0` volta ao vento do clima.
## Reaproveita o mesmo caminho de `cloud_wind`, sem duplicar a fórmula.
var _wind_override: float = -1.0


func set_wind_override(value: float) -> void:
	_wind_override = value


## Detalhe atual dos astros (para testes/HUD).
func celestial_detail() -> float:
	return _celestial_detail


## Direção do Sol normalizada (aponta DO centro para o Sol). Usada por
## ferramentas de captura/validação e pelo debug de iluminação.
func sun_direction_vec() -> Vector3:
	return _celestial.get("sun_dir", Vector3.UP)


## Elevação do Sol em GRAUS (0 = horizonte, 90 = zênite). Negativa à noite.
func sun_elevation_deg() -> float:
	return rad_to_deg(asin(clampf(float(_celestial.get("sun_elevation", 0.0)),
		-1.0, 1.0)))


## Oclusão atual do Sol pelas nuvens (0 = livre, 1 = totalmente encoberto).
## Calculada 1x por frame a partir do clima e aplicada ao disco e à aura.
func sun_occlusion() -> float:
	return float(_celestial.get("sun_occlusion", 0.0))


func flash_value() -> float:
	return _flash