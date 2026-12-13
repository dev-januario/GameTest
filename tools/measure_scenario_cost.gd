extends SceneTree
## Mede DESEMPENHO e CONTAGEM DE GEOMETRIA do cenario (tarefa 6.2).
##
## Conta TODOS os MeshInstance3D da cena (recursivo), nao so os filhos diretos da
## raiz do cenario: arvores, postes e casas vivem em subnos.
##
## Baseline medido no HEAD anterior a esta mudanca (git stash A/B):
##   186 malhas / 34153 triangulos / 102600 vertices
##
## Gate: o numero de DRAW NODES nao pode aumentar (a mudanca nao cria malhas
## novas; so reorganiza geometria dentro das existentes). Triangulos podem
## aumentar ate 10%: trocar parede vertical pura por perfil completo (sarjeta +
## face + chanfro + topo) em canteiro, praca e nariz custa faces — e esse e o
## preco explicito da uniformidade de acabamento pedida na spec.
##
## Teto de malhas 186 -> 188 (change `add-bike-lane-markings`): a sinalização
## horizontal ganhou UMA malha por cor de tinta (`M_paint_white` e
## `M_paint_yellow`), compartilhadas pela ciclovia, faixas de pedestre e área
## de conflito. Os triângulos continuam medidos contra a mesma base.
##
## Teto 188 -> 202 malhas e base 34153 -> 35493 triangulos (change
## `add-traffic-signal-placement`): os 4 semaforos do cruzamento entram como um
## `TrafficSignalJunction` de 14 malhas fixas (SignalDark, SignalMetal, 9 de
## lente e 3 de tela). Medido: +14 malhas e +1340 triangulos (37517 -> 38857).
## A base de triangulos sobe exatamente esse custo; a tolerancia de 10% continua.
##
## Base 35493 -> 67679 triangulos (change `improve-urban-trees`, recalibrada com
## aprovacao do usuario): MUDANCA DE METRICA, nao aumento de custo. Este gate conta
## vertices / 3. As copas antigas eram malhas INDEXADAS (51412 triangulos reais
## contados como ~11756); as arvores novas sao malhas NAO indexadas (cartoes de
## folha com alfa), em que vertices / 3 = triangulos reais. Custo real da cena:
## ~82379 -> 67679 triangulos (as arvores caem de 55612 para 40912). Malhas
## continuam 202 (as arvores seguem em 5 malhas); a tolerancia de 10% continua.
##
## Uso:
##   godot --path . --headless --script tools/measure_scenario_cost.gd

const BASE_MESHES := 202
const BASE_PRIMS := 67679
const PRIM_TOLERANCE := 0.10


func _initialize() -> void:
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 120:
		await process_frame

	var counts := {"meshes": 0, "prims": 0, "verts": 0}
	_walk(main, counts)
	var meshes := int(counts["meshes"])
	var prims := int(counts["prims"])
	var verts := int(counts["verts"])

	print("=== Custo da cena (recursivo) ===")
	print("malhas (draw nodes): %d" % meshes)
	print("triangulos:          %d" % prims)
	print("vertices:            %d" % verts)
	print("")
	print("baseline (HEAD anterior): %d malhas / %d triangulos" % [BASE_MESHES, BASE_PRIMS])
	var dp := prims - BASE_PRIMS
	print("delta malhas: %+d (%+.1f%%)" % [meshes - BASE_MESHES,
		100.0 * float(meshes - BASE_MESHES) / float(BASE_MESHES)])
	print("delta triangulos: %+d (%+.1f%%)" % [dp,
		100.0 * float(dp) / float(BASE_PRIMS)])
	var meshes_ok := meshes <= BASE_MESHES
	var prims_ok := dp <= int(float(BASE_PRIMS) * PRIM_TOLERANCE)
	if meshes_ok and prims_ok:
		print("RESULTADO: OK (draws iguais; triangulos dentro da tolerancia de %.0f%%)"
			% (PRIM_TOLERANCE * 100.0))
	else:
		print("RESULTADO: REGRESSAO (malhas %s, triangulos %s)"
			% ["OK" if meshes_ok else "AUMENTOU",
				"OK" if prims_ok else "AUMENTOU"])
	quit(0 if (meshes_ok and prims_ok) else 1)


func _walk(n: Node, counts: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var tris := 0
			var vsum := 0
			for s in mi.mesh.get_surface_count():
				var arr: Array = mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				vsum += v.size()
				tris += v.size() / 3
			if tris > 0:
				counts["meshes"] = int(counts["meshes"]) + 1
				counts["prims"] = int(counts["prims"]) + tris
				counts["verts"] = int(counts["verts"]) + vsum
	for c in n.get_children():
		_walk(c, counts)