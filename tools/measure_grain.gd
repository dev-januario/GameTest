extends SceneTree
## Mede a GRANULACAO das texturas petreas (tarefas 5.1-5.4).
##
## Para cada textura, mede o desvio-padrao da luminancia e o desvio-padrao do
## GRADIENTE entre texels vizinhos. O gradiente e a metrica que importa: uma
## textura com variacao suave de baixa frequencia pode ter desvio-padrao alto e
## ainda assim ler como superficie compacta; o que faz "areia" e o salto
## texel-a-texel.
##
## Reporta tambem mm/texel no mundo, usando o uv1_scale do material, porque a
## granulacao aparente depende do tamanho do texel projetado.
##
## Uso:
##   godot --path . --headless --script tools/measure_grain.gd

const TARGETS := {
	"asphalt": 512,
	"sidewalk": 512,
	"concrete": 256,
}


func _initialize() -> void:
	print("=== Granulacao das texturas petreas ===")
	print("%-10s %8s %8s %10s %10s" % ["textura", "lum_sd", "grad_sd", "grad_p99", "mm/texel"])
	for key in TARGETS.keys():
		var size: int = TARGETS[key]
		var tex := _get_tex(key, size)
		if tex == null:
			print("%-10s  [indisponivel]" % key)
			continue
		var img := tex.get_image()
		if img == null:
			print("%-10s  [sem imagem]" % key)
			continue
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width()
		var h := img.get_height()
		var data := img.get_data()
		var lum := PackedFloat32Array()
		lum.resize(w * h)
		for i in w * h:
			var o := i * 4
			lum[i] = (float(data[o]) * 0.299 + float(data[o + 1]) * 0.587
				+ float(data[o + 2]) * 0.114) / 255.0
		# Desvio-padrao da luminancia.
		var mean := 0.0
		for v in lum:
			mean += v
		mean /= float(lum.size())
		var var_l := 0.0
		for v in lum:
			var d := v - mean
			var_l += d * d
		var sd_l := sqrt(var_l / float(lum.size()))
		# Gradiente entre texels vizinhos (horizontal e vertical).
		var grads := PackedFloat32Array()
		for y in h:
			for x in w - 1:
				grads.append(absf(lum[y * w + x + 1] - lum[y * w + x]))
			if y < h - 1:
				for x in w:
					grads.append(absf(lum[(y + 1) * w + x] - lum[y * w + x]))
		var gm := 0.0
		for g in grads:
			gm += g
		gm /= float(grads.size())
		var gv := 0.0
		for g in grads:
			var d2 := g - gm
			gv += d2 * d2
		var sd_g := sqrt(gv / float(grads.size()))
		var sorted := Array(grads)
		sorted.sort()
		var p99: float = sorted[int(float(sorted.size()) * 0.99)]
		var mm := _mm_per_texel(key, size)
		print("%-10s %8.4f %8.4f %10.4f %10.2f" % [key, sd_l, sd_g, p99, mm])
	quit(0)


## mm por texel no mundo, dado o uv1_scale do material.
func _mm_per_texel(key: String, size: int) -> float:
	var kit := ScenarioKit.new()
	kit.ensure_built()
	var scale_world := 1.0
	match key:
		"asphalt":
			scale_world = kit.asphalt.uv1_scale.x
		"sidewalk":
			scale_world = kit.sidewalk.uv1_scale.x
		"concrete":
			scale_world = kit.curb.uv1_scale.x
	if scale_world <= 0.0:
		return 0.0
	# uv1_scale = repeticoes por metro. Tile no mundo = 1/scale_world metros.
	var tile_m := 1.0 / scale_world
	return tile_m * 1000.0 / float(size)


func _get_tex(key: String, size: int) -> ImageTexture:
	match key:
		"asphalt":
			return TextureFactory.asphalt()
		"sidewalk":
			return TextureFactory.sidewalk()
		"concrete":
			return TextureFactory.concrete()
	return null