extends Node
class_name GraphicsSettings
## Gerenciador central de QUALIDADE GRÁFICA e LIMITE DE FPS.
##
## Não existia menu de configurações no projeto; este é o ponto único que
## aplica presets de qualidade compatíveis com o renderer **Compatibility** e
## controla o limitador de FPS. Integra-se ao `AtmosphereController` (bloom,
## god rays, nuvens, sombras) e ao `WorldEnvironment`.
##
## Presets:
##  • ECONÔMICO  — foco em máquinas fracas: sombras menores, sem bloom, sem
##    god rays, nuvens mais baratas, FPS livre (sem limite) ou 60.
##  • EQUILIBRADO — bloom leve, god rays discretos, sombras médias.
##  • ALTO       — bloom e god rays completos, sombras grandes, FPS até 120.
##  • ULTRA      — qualidade máxima (Forward+): PBR completo, SSAO, SSR,
##    reflexos, geometria detalhada. É o preset FIXO do jogo.
##
## IMPORTANTE: o jogo roda SEMPRE no preset ULTRA — não há menu nem atalho de
## troca de qualidade. Os presets inferiores permanecem apenas para ferramentas
## de captura/medição e para os testes automatizados (que comparam níveis).

signal preset_changed(preset: String)

enum Preset { ECONOMY, BALANCED, HIGH, ULTRA }

const PRESET_NAMES := {
	Preset.ECONOMY: "Econômico",
	Preset.BALANCED: "Equilibrado",
	Preset.HIGH: "Alto",
	Preset.ULTRA: "Ultra",
}

## Preset ativo. O jogo FORÇA `ULTRA` (ver `_load`). Só as ferramentas/testes
## alteram este valor via `set_preset`. Persistido em `user://graphics.cfg`.
var preset: int = Preset.ULTRA
## Limite de FPS (0 = sem limite).
var fps_cap: int = 0

## Referências aplicáveis (injetadas por `attach`).
var _atmo: AtmosphereController
var _env: Environment
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _lights: ScenarioLights
var _builder: ScenarioBuilder

## Definições por preset. Os valores alimentam o controlador e o Environment.
##
## Chaves:
##  • bloom_intensity / bloom_threshold — bloom (glow).
##  • glow_hdr_scale                   — espalhamento HDR do glow (baixo = contido).
##  • godray_strength                   — raios solares no céu.
##  • cloud_detail                      — oitavas/detalhe das nuvens (1 = cheio).
##  • cloud_layers                      — camadas de nuvem (1 = só baixa).
##  • cloud_light_samples               — amostras da luz falsa (0, 1 ou 2).
##  • celestial_detail                  — detalhe de Sol/Lua no céu (0..1).
##  • lamp_shadow_budget                — quantas luminárias projetam sombra.
##  • shadow_atlas                      — tamanho do atlas de sombras posicionais.
##  • tree_detail                       — 1 = vegetação refinada (preset ALTO).
##  • shadow_size / shadow_distance     — sombras direcionais.
##  • msaa / fps_cap                    — anti-aliasing e limitador de FPS.
const PRESETS := {
	Preset.ECONOMY: {
		"bloom_intensity": 0.0, "bloom_threshold": 1.4,
		"godray_strength": 0.0, "cloud_detail": 0.6, "celestial_detail": 0.0,
		"cloud_layers": 1.0, "cloud_light_samples": 0.0,
		"glow_hdr_scale": 1.0,
		"lamp_shadow_budget": 2, "shadow_atlas": 2048,
		"tree_detail": 0,
		"shadow_size": 1024, "shadow_distance": 140.0,
		"msaa": 0, "fps_cap": 60,
	},
	Preset.BALANCED: {
		"bloom_intensity": 0.32, "bloom_threshold": 1.25,
		"godray_strength": 0.55, "cloud_detail": 1.0, "celestial_detail": 0.55,
		"cloud_layers": 2.0, "cloud_light_samples": 1.0,
		"glow_hdr_scale": 0.95,
		"lamp_shadow_budget": 4, "shadow_atlas": 4096,
		"tree_detail": 0,
		"shadow_size": 2048, "shadow_distance": 220.0,
		"msaa": 1, "fps_cap": 0,
	},
	Preset.HIGH: {
		"bloom_intensity": 0.40, "bloom_threshold": 1.20,
		"godray_strength": 0.85, "cloud_detail": 1.0, "celestial_detail": 1.0,
		"cloud_layers": 2.0, "cloud_light_samples": 2.0,
		"glow_hdr_scale": 0.90,
		"lamp_shadow_budget": 8, "shadow_atlas": 4096,
		"tree_detail": 1,
		"shadow_size": 4096, "shadow_distance": 320.0,
		"msaa": 2, "fps_cap": 120,
		"pbr_detail": 1, "facade_geometry": 1,
		"ssao": 1, "ssao_radius": 1.4, "ssao_intensity": 2.0, "ssao_power": 1.5,
		"ssr": 0, "ssr_max_steps": 48, "ssr_fade": 0.15,
		"volumetric_fog": 0, "reflections": 0,
	},
	Preset.ULTRA: {
		"bloom_intensity": 0.42, "bloom_threshold": 1.15,
		"godray_strength": 0.90, "cloud_detail": 1.0, "celestial_detail": 1.0,
		"cloud_layers": 2.0, "cloud_light_samples": 2.0,
		"glow_hdr_scale": 0.88,
		"lamp_shadow_budget": 8, "shadow_atlas": 8192,
		"tree_detail": 1,
		"shadow_size": 4096, "shadow_distance": 400.0,
		"msaa": 2, "fps_cap": 0,
		"pbr_detail": 1, "facade_geometry": 1,
		"ssao": 1, "ssao_radius": 1.5, "ssao_intensity": 2.2, "ssao_power": 1.6,
		"ssr": 1, "ssr_max_steps": 64, "ssr_fade": 0.12,
		"volumetric_fog": 1, "reflections": 1,
	},
}

const CFG_PATH := "user://graphics.cfg"


func _ready() -> void:
	_load()
	set_process(false)


## Liga o gerenciador às referências vivas e aplica o preset atual.
func attach(atmo: AtmosphereController, env: Environment,
		sun: DirectionalLight3D, moon: DirectionalLight3D) -> void:
	_atmo = atmo
	_env = env
	_sun = sun
	_moon = moon
	apply()


func current_preset_name() -> String:
	return String(PRESET_NAMES.get(preset, "?"))


## O jogo NÃO oferece troca de qualidade: sempre ULTRA. Mantido como no-op
## para não quebrar chamadas antigas.
func cycle_preset() -> void:
	preset = Preset.ULTRA
	apply()
	_save()


## Verdadeiro quando o preset ativo é o ULTRA (o único usado pelo jogo).
func is_ultra() -> bool:
	return preset == Preset.ULTRA


## Define o preset. `persist=false` aplica sem gravar em `user://graphics.cfg`
## (usado por ferramentas de captura/medição, que não devem alterar a
## preferência do jogador).
func set_preset(p: int, persist: bool = true) -> void:
	preset = clampi(p, 0, Preset.ULTRA)
	apply()
	if persist:
		_save()


## Aplica o preset ativo a todos os sistemas.
func apply() -> void:
	var def: Dictionary = PRESETS[preset]

	# 1) Limitador de FPS (0 = sem limite).
	fps_cap = int(def["fps_cap"])
	Engine.max_fps = fps_cap

	# 2) MSAA (reconstrução do viewport para aplicar de fato).
	_set_msaa(int(def["msaa"]))

	# 3) Sombras direcionais (tamanho do shadow map + distância).
	var shadow_size := int(def["shadow_size"])
	RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
	if _sun != null:
		_sun.directional_shadow_max_distance = float(def["shadow_distance"])

	# 3b) Atlas de sombras POSICIONAIS (postes). O tamanho precisa caber as
	# luzes com sombra do orçamento; abaixo do necessário, o renderer para de
	# aplicar sombra nas luzes excedentes.
	var atlas := int(def.get("shadow_atlas", 4096))
	var vp := get_tree().root if is_inside_tree() else null
	if vp is Viewport:
		(vp as Viewport).positional_shadow_atlas_size = atlas

	# 3c) Sombras dos postes: DESLIGADAS (ver `ScenarioLights.LAMP_SHADOWS_ENABLED`).
	# Ligá-las deixa o chão mais claro ("luz inventada") e gera faixas em ângulo
	# rasante nesta build do renderer Compatibility. O orçamento fica 0.
	if _lights == null:
		_lights = _find_lights()
	if _lights != null:
		_lights.set_shadow_budget(0)

	# 3d) Vegetação: só o preset ALTO usa a geometria refinada (mais segmentos,
	# mais lobos, galhos). Os presets inferiores preservam a geometria anterior.
	if _builder == null:
		_builder = _find_builder()
	if _builder != null:
		_builder.set_tree_detail(int(def.get("tree_detail", 0)))

	# 4) Ambiente: bloom (glow) e god rays via controlador.
	if _env != null:
		_env.glow_enabled = float(def["bloom_intensity"]) > 0.001
		_env.glow_intensity = float(def["bloom_intensity"])
		_env.glow_hdr_threshold = float(def["bloom_threshold"])
		_env.glow_hdr_scale = float(def.get("glow_hdr_scale", 1.0))
		# `glow_bloom` soma um borrão da cena inteira; com ele o disco do Sol
		# virava um "leque branco". Mantido em 0 em todos os presets.
		_env.glow_bloom = 0.0
		# 4b) Oclusão de ambiente (SSAO) — só Forward+; no Compatibility é no-op.
		var ssao_on := int(def.get("ssao", 0)) == 1
		_env.ssao_enabled = ssao_on
		if ssao_on:
			_env.ssao_radius = float(def.get("ssao_radius", 1.5))
			_env.ssao_intensity = float(def.get("ssao_intensity", 2.0))
			_env.ssao_power = float(def.get("ssao_power", 1.5))
		# 4c) Reflexos de tela (SSR) — asfalto molhado e vidros refletem.
		var ssr_on := int(def.get("ssr", 0)) == 1
		_env.ssr_enabled = ssr_on
		if ssr_on:
			_env.ssr_max_steps = int(def.get("ssr_max_steps", 64))
			_env.ssr_fade_in = 0.15
			_env.ssr_fade_out = float(def.get("ssr_fade", 0.12))
			_env.ssr_depth_tolerance = 0.5
		# 4d) Névoa volumétrica leve — profundidade atmosférica nas ruas.
		var vol_on := int(def.get("volumetric_fog", 0)) == 1
		_env.volumetric_fog_enabled = vol_on
		if vol_on:
			_env.volumetric_fog_density = 0.008
			_env.volumetric_fog_albedo = Color(0.90, 0.93, 0.98)
			_env.volumetric_fog_length = 64.0
	if _atmo != null and _atmo.config != null:
		_atmo.config.bloom_intensity = float(def["bloom_intensity"])
		_atmo.config.bloom_threshold = float(def["bloom_threshold"])
		_atmo.config.godray_strength = float(def["godray_strength"])
		# Detalhe dos astros (Sol/Lua) e das nuvens. Só o preset ALTO liga o
		# conjunto completo de aprimoramentos visuais desta atualização.
		_atmo.set_celestial_detail(float(def.get("celestial_detail", 1.0)))
		# Nuvens: no preset econômico reduz o detalhe (menos oitavas de FBM).
		_atmo.set_cloud_scale(float(def["cloud_detail"]))
		# Camadas e amostras de luz falsa das nuvens (custo por pixel do céu).
		_atmo.set_cloud_quality(float(def.get("cloud_layers", 2.0)),
			float(def.get("cloud_light_samples", 1.0)))
		_atmo.apply_now()

	preset_changed.emit(current_preset_name())


## Localiza o construtor do cenário (dono da vegetação).
func _find_builder() -> ScenarioBuilder:
	var w := get_parent()
	while w != null:
		if w is ScenarioWorld:
			return (w as ScenarioWorld).builder
		w = w.get_parent()
	return null


## Localiza o nó de iluminação pública (criado pelo `ScenarioWorld`).
func _find_lights() -> ScenarioLights:
	var w := get_parent()
	while w != null:
		var n := w.get_node_or_null("ScenarioLights")
		if n is ScenarioLights:
			return n as ScenarioLights
		w = w.get_parent()
	return null


## Aplica MSAA recriando o viewport principal (o Godot só aceita antes do
## primeiro frame ou via `Viewport.msaa_3d`).
func _set_msaa(level: int) -> void:
	var vp := get_tree().root if is_inside_tree() else null
	if vp is Viewport:
		(vp as Viewport).msaa_3d = level


# ----------------------------------------------------------- Persistência --

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "preset", preset)
	cfg.save(CFG_PATH)


## O jogo roda SEMPRE em ULTRA: o valor salvo é ignorado e regravado como
## ULTRA. (As ferramentas/testes usam `set_preset` diretamente, depois deste
## ponto, e continuam podendo escolher níveis para comparar.)
func _load() -> void:
	preset = Preset.ULTRA
	_save()