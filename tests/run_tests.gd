extends SceneTree
## Roda todos os testes automáticos (arquivos tests/test_*.gd).
##   Godot --headless --path . -s res://tests/run_tests.gd
##   (só um arquivo: ... -s res://tests/run_tests.gd -- test_save)
## Cada arquivo de teste é um RefCounted com funções "test_*". Elas recebem
## o "t" (este runner) e usam t.check(cond, "mensagem"). Os autoloads (Game,
## Defs...) são pegos com t.game / t.defs: em scripts -s eles não existem
## como nomes globais na hora de compilar.

var game: Node
var defs: Node
var failures := 0
var checks := 0
var _current := ""
var _started := false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var logger := ErrorCounter.new()
	OS.add_logger(logger)
	game = root.get_node("Game")
	defs = root.get_node("Defs")
	var only := OS.get_cmdline_user_args()
	var files: Array[String] = []
	var dir := DirAccess.open("res://tests")
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			if only.is_empty() or only.has(f.get_basename()):
				files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		var obj: Object = script.new()
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			_current = "%s::%s" % [f.get_basename(), name]
			var before := failures
			logger.errors.clear()
			await obj.call(name, self)
			for e in logger.errors:
				failures += 1
				printerr("    erro de script em %s: %s" % [_current, e])
			print(("  ok   " if failures == before else "  FALHOU ") + _current)
	print("\n%d verificações, %d falhas" % [checks, failures])
	print("RESULTADO: " + ("OK" if failures == 0 else "FALHOU"))
	quit(1 if failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("    falha em %s: %s" % [_current, msg])


## Espera alguns frames (para a cena processar).
func frames(n := 1) -> void:
	for i in n:
		await process_frame


## Conta erros de script durante cada teste (um erro em runtime vira falha).
class ErrorCounter extends Logger:
	var errors: Array[String] = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT or error_type == ERROR_TYPE_ERROR:
			_mutex.lock()
			errors.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file.get_file(), line, function])
			_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass
