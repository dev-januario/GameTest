extends SceneTree
## Dump do oráculo de matemática celestial.
##
## Uso:
##   godot --headless --path . --script tools/dump_celestial_oracle.gd -- \
##          --out=../GameTest-UE/RawAssets/config/celestial_oracle.json
##
## Produz amostras de CelestialSystem.compute() em horas e dias variados,
## incluindo as quatro fases lunares e escalas grandes, para que o porte C++
## (Source/MyGameAtmosphere/Private/CelestialSystem.cpp) seja verificável
## numericamente por tools/verify_celestial_parity.py.

var _out: String = "../GameTest-UE/RawAssets/config/celestial_oracle.json"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var abs_out := ProjectSettings.globalize_path("res://").path_join(_out).simplify_path()
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())

	var samples: Array = []
	# Varre horas de 0 a 24 em passos de 0.5 durante 8 dias distintos.
	# Cobre as 4 fases (via dia) e escalas pequenas/grandes.
	for day in range(0, 8):
		var h := 0.0
		while h <= 24.0:
			var r := CelestialSystem.compute(h, day)
			samples.append({
				"day": day,
				"hour": r["hour"],
				"sun_dir": _v(r["sun_dir"]),
				"sun_elevation": r["sun_elevation"],
				"day_factor": r["day_factor"],
				"twilight": r["twilight"],
				"moon_dir": _v(r["moon_dir"]),
				"moon_elevation": r["moon_elevation"],
				"moon_phase": r["moon_phase"],
				"moon_phase_index": r["moon_phase_index"],
				"moon_illumination": r["moon_illumination"],
				"moon_brightness": r["moon_brightness"],
				"moon_scale": r["moon_scale"],
				"moon_tilt": r["moon_tilt"],
			})
			h += 0.5

	# Fases e nomes (classificação de exibição).
	var phases: Array = []
	for p in CelestialSystem.MAIN_PHASE_VALUES:
		phases.append({
			"phase": p,
			"name": CelestialSystem.phase_name(p),
			"index": CelestialSystem.phase_index(p),
		})

	# Escala aparente: amostra a distribuição ponderada.
	var scales: Array = []
	for i in 101:
		scales.append(CelestialSystem.scale_from_unit(float(i) / 100.0))

	var payload := {
		"godot_version": Engine.get_version_info().get("string", "?"),
		"samples": samples,
		"phases": phases,
		"scales": scales,
	}
	var f := FileAccess.open(abs_out, FileAccess.WRITE)
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	print("celestial oracle: ", abs_out, " (", samples.size(), " amostras)")
	quit(0)


func _v(v: Vector3) -> Dictionary:
	return {"x": v.x, "y": v.y, "z": v.z}