extends SceneTree
## Sonda de CAMADAS da infraestrutura viária (rápida e direcionada).
##
## Uso:
##   godot --path . --headless --script tools/probe_curb_stack.gd -- --out=/tmp/stack
##
## Para uma lista curta de pontos XZ de interesse, reporta TODAS as superfícies
## que cobrem o ponto (chave de material + altura), ordenadas de cima para baixo.
## Isso revela sobreposições (z-fighting) e qual material realmente aparece —
## sem depender de inspeção visual nem de varredura exaustiva.

var _out: String = "/tmp/stack"

## Pontos de sonda: nome -> Vector2(x, z)
const PROBES := {
	# --- Rua residencial: borda do asfalto em x=6 (lado leste) ---
	"street_x6_z20": Vector2(6.00, 20.0),
	"street_x5_9_z20": Vector2(5.90, 20.0),
	"street_x6_05_z20": Vector2(6.05, 20.0),
	"street_x6_5_z20": Vector2(6.50, 20.0),
	"street_x7_9_z20": Vector2(7.90, 20.0),
	"street_x8_z20": Vector2(8.00, 20.0),
	"street_x8_1_z20": Vector2(8.10, 20.0),
	# --- Rua lado oeste ---
	"street_xm6_z20": Vector2(-6.00, 20.0),
	"street_xm8_z20": Vector2(-8.00, 20.0),
	# --- Avenida: borda externa z=13.6 ---
	"ave_z13_6_x26": Vector2(26.0, 13.60),
	"ave_z13_5_x26": Vector2(26.0, 13.50),
	"ave_z13_7_x26": Vector2(26.0, 13.70),
	"ave_z16_1_x26": Vector2(26.0, 16.10),
	# --- Canteiro central: borda z=3 ---
	"median_z3_x26": Vector2(26.0, 3.00),
	"median_z2_9_x26": Vector2(26.0, 2.90),
	"median_z3_1_x26": Vector2(26.0, 3.10),
	"median_z0_x26": Vector2(26.0, 0.0),
	# --- Ciclovia (z 3.0..4.6) ---
	"bike_z4_x26": Vector2(26.0, 4.0),
	# --- Esquina: pad x[6,8] z[13.6,16.1] ---
	"corner_7_15": Vector2(7.0, 15.0),
	"corner_6_z14": Vector2(6.0, 14.0),
	# --- Praça de encerramento (z>=46) ---
	"plaza_z46": Vector2(0.0, 46.00),
	"plaza_z45_9": Vector2(0.0, 45.90),
	"plaza_z46_1": Vector2(0.0, 46.10),
	# --- Cruzamento ---
	"cross_0_0": Vector2(0.0, 0.0),
	"cross_5_10": Vector2(5.0, 10.0),
	# --- Transição praça->calçada da rua ---
	"street_z45_9_x7": Vector2(7.0, 45.90),
	"street_z46_x7": Vector2(7.0, 46.00),
}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	var main: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame

	var scenario := _find_scenario(main)
	if scenario == null:
		push_error("Scenario não encontrado")
		quit(1)
		return

	var tris := _collect_meshes(scenario)
	print("triângulos coletados: ", tris.size())

	var report := PackedStringArray()
	for name in PROBES.keys():
		var p: Vector2 = PROBES[name]
		var stack := _stack_at(tris, p)
		report.append("=== %s  (x=%.2f z=%.2f)  %d camadas" % [name, p.x, p.y, stack.size()])
		for s in stack:
			report.append("    y=%+.4f  %s" % [float(s["y"]), String(s["key"])])
	var txt := "\n".join(report)
	var f := FileAccess.open(_out + ".txt", FileAccess.WRITE)
	f.store_string(txt)
	f.close()
	print(txt)
	quit(0)


func _find_scenario(n: Node) -> Node:
	if String(n.name) == "Scenario" and n is Node3D:
		return n
	for c in n.get_children():
		var r := _find_scenario(c)
		if r != null:
			return r
	return null


func _collect_meshes(scenario: Node) -> Array:
	var out: Array = []
	for mi_v in _all_mesh_instances(scenario):
		var mi: MeshInstance3D = mi_v
		var m: Mesh = mi.mesh
		if m == null:
			continue
		var key := _key_for(mi)
		var xf: Transform3D = mi.global_transform
		for s in m.get_surface_count():
			var arrays: Array = m.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx_v: Variant = arrays[Mesh.ARRAY_INDEX]
			# As malhas do cenário são NÃO indexadas (sem ARRAY_INDEX):
			# cada 3 vértices consecutivos formam um triângulo.
			var pi := PackedInt32Array()
			if idx_v == null:
				pi.resize(verts.size())
				for k in verts.size():
					pi[k] = k
			else:
				pi = idx_v
			var n := pi.size()
			var i := 0
			while i + 2 < n:
				var a: Vector3 = xf * verts[pi[i]]
				var b: Vector3 = xf * verts[pi[i + 1]]
				var c: Vector3 = xf * verts[pi[i + 2]]
				out.append({"a": a, "b": b, "c": c, "key": key})
				i += 3
	return out


func _all_mesh_instances(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_all_mesh_instances(c))
	return out


func _key_for(mi: MeshInstance3D) -> String:
	var n := String(mi.name)
	if n.begins_with("M_"):
		var rest := n.substr(2)
		var t := rest.find("_t")
		if t > 0:
			rest = rest.substr(0, t)
		return rest
	return n


func _stack_at(tris: Array, p: Vector2) -> Array:
	var hits: Array = []
	for t in tris:
		var a: Vector3 = t["a"]
		var b: Vector3 = t["b"]
		var c: Vector3 = t["c"]
		# Rejeição rápida por caixa envolvente.
		if p.x < minf(a.x, minf(b.x, c.x)) - 0.001:
			continue
		if p.x > maxf(a.x, maxf(b.x, c.x)) + 0.001:
			continue
		if p.y < minf(a.z, minf(b.z, c.z)) - 0.001:
			continue
		if p.y > maxf(a.z, maxf(b.z, c.z)) + 0.001:
			continue
		var y := _tri_y_at(a, b, c, p)
		if y > -1e8:
			hits.append({"y": y, "key": String(t["key"])})
	hits.sort_custom(func(x, z): return float(x["y"]) > float(z["y"]))
	return hits


func _tri_y_at(a: Vector3, b: Vector3, c: Vector3, p: Vector2) -> float:
	var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
	if absf(d) < 1e-12:
		return -1e9
	var u := ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / d
	var v := ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / d
	var w := 1.0 - u - v
	if u < -1e-5 or v < -1e-5 or w < -1e-5:
		return -1e9
	return u * a.y + v * b.y + w * c.y