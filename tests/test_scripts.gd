extends RefCounted
## Todos os scripts do jogo compilam (pega erro de digitação em arquivo que
## nenhum outro teste abre).


func test_todos_compilam(t) -> void:
	var bad: Array[String] = []
	for path in _scripts("res://"):
		var s: GDScript = load(path)
		if s == null or not s.can_instantiate() and not s.is_abstract():
			bad.append(path)
	t.check(bad.is_empty(), "não compilam: %s" % ", ".join(bad))


func _scripts(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for d in dir.get_directories():
		if d.begins_with(".") or d in ["addons", "tests"]:
			continue
		out.append_array(_scripts(dir_path.path_join(d)))
	for f in dir.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))
	return out
