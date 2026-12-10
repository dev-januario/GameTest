extends SceneTree
## Verificação ad-hoc da primitiva `ScenarioMesh.swept_sections()` (tarefa 1.1).
##
## Monta 3 estações colineares com um perfil de 3 pontos e confere:
##  • 4 quads (2 pares de estações × 2 quads por perfil de 3 pontos)
##    = 8 triângulos = 24 vértices emitidos;
##  • a POSIÇÃO dos vértices da estação COMPARTILHADA é idêntica entre o quad
##    do segmento 0 e o do segmento 1 (vão geométrico zero, pareamento 1:1).
##
## A malha é NÃO INDEXADA por convenção do projeto, então a mesma posição
## aparece repetida entre triângulos vizinhos; o que importa é que o CONJUNTO de
## posições na estação seja o mesmo dos dois lados da junta.

func _initialize() -> void:
	var m := ScenarioMesh.new()
	var sections: Array = []
	for i in 3:
		var x := float(i) * 2.0
		var pts := PackedVector3Array([
			Vector3(x, 0.0, 0.0), Vector3(x, 0.5, 0.2), Vector3(x, 1.0, 0.4)])
		var nrm := PackedVector3Array([
			Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT])
		sections.append({"points": pts, "normals": nrm})
	m.swept_sections(sections)

	var mesh := m.commit()
	var arr: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var tri_count := verts.size() / 3
	print("vértices emitidos: ", verts.size(), " (esperado 24)")
	print("triângulos: ", tri_count, " (esperado 8 = 4 quads)")

	# Segmento 0 = 2 quads = 4 triângulos = 12 vértices; segmento 1 = os outros 12.
	var at_shared_0 := PackedVector3Array()
	for i in range(0, 12):
		var v := verts[i]
		if absf(v.x - 2.0) < 1e-9:
			at_shared_0.append(v)
	var at_shared_1 := PackedVector3Array()
	for i in range(12, 24):
		var v := verts[i]
		if absf(v.x - 2.0) < 1e-9:
			at_shared_1.append(v)

	print("vértices em x=2 no segmento 0: ", at_shared_0.size())
	print("vértices em x=2 no segmento 1: ", at_shared_1.size())

	# O critério é o CONJUNTO de posições ÚNICAS, não o multiconjunto: a malha é
	# não indexada e `quad_facing` emite os cantos compartilhados do quad com
	# multiplicidade diferente conforme a diagonal da triangulação (um canto
	# aparece 1×, outro 2×). O que prova ausência de vão é que toda posição de um
	# lado tem par exato do outro — ou seja, as duas seções descrevem a MESMA
	# poligonal no plano da junta.
	var uniq_0 := _unique_positions(at_shared_0)
	var uniq_1 := _unique_positions(at_shared_1)
	print("posições únicas em x=2: segmento 0 = ", uniq_0.size(),
		", segmento 1 = ", uniq_1.size())

	var max_gap := 0.0
	if uniq_0.size() != uniq_1.size():
		max_gap = INF
	else:
		var used := []
		used.resize(uniq_1.size())
		for a in uniq_0:
			var best_i := -1
			var best := INF
			for j in uniq_1.size():
				if used[j]:
					continue
				var d: float = a.distance_to(uniq_1[j])
				if d < best:
					best = d
					best_i = j
			if best_i >= 0:
				used[best_i] = true
			max_gap = maxf(max_gap, best)
	print("vão máximo na estação compartilhada: %.9f m" % max_gap)

	var ok := verts.size() == 24 and tri_count == 8 and max_gap < 1e-9
	print("RESULTADO: ", "OK" if ok else "FALHOU")
	quit(0 if ok else 1)


## Posições únicas (dedup por quantização de 1 µm) preservando a ordem.
func _unique_positions(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var seen := {}
	for p in pts:
		var key := "%d|%d|%d" % [
			roundi(p.x * 1000000.0), roundi(p.y * 1000000.0),
			roundi(p.z * 1000000.0)]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(p)
	return out