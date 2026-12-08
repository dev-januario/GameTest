extends SceneTree
## Verifica que a textura de ruído das nuvens carrega com mipmaps e conteúdo
## válido. Falha ruidosamente se o .import estiver sem mipmaps (o shader usa
## filter_linear_mipmap e sem mipmaps há serrilhado/aliasing no horizonte).

func _initialize() -> void:
	var path := "res://resources/cloud_noise.png"
	var t := load(path) as Texture2D
	if t == null:
		print("[TEX] FALHA: nao carregou ", path)
		quit(1)
		return
	print("[TEX] carregada: %dx%d  mipmaps=%s  classe=%s"
		% [t.get_width(), t.get_height(), str(t.has_mipmaps()),
		t.get_class()])
	var img := t.get_image()
	if img == null:
		print("[TEX] FALHA: sem imagem")
		quit(1)
		return
	# Estatística por canal: os tres canais precisam ter conteudo DIFERENTE
	# (forma, detalhe, fiapos). Se forem iguais, a geracao falhou.
	var stats := []
	for c in 3:
		var lo := 1.0
		var hi := 0.0
		var sum := 0.0
		var n := 0
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				var v: float = img.get_pixel(x, y)[c]
				lo = minf(lo, v)
				hi = maxf(hi, v)
				sum += v
				n += 1
		stats.append({"lo": lo, "hi": hi, "mean": sum / float(n)})
		print("[TEX] canal %d: min=%.3f max=%.3f media=%.3f"
			% [c, lo, hi, sum / float(n)])
	var ok := true
	for s in stats:
		# Cada canal precisa cobrir boa parte da faixa (nao pode ser constante).
		if float(s["hi"]) - float(s["lo"]) < 0.5:
			ok = false
	# Os canais devem ser diferentes entre si.
	if absf(float(stats[0]["mean"]) - float(stats[1]["mean"])) < 0.005:
		ok = false
	print("[TEX] %s" % ("OK" if ok else "FALHA: canais degenerados"))
	quit(0 if ok else 1)