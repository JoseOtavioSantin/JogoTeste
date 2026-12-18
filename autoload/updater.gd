extends Node
## Atualização automática (autoload "Updater").
##
## O jogo fica num repositório do GitHub. Ao abrir o menu, compara o número em
## versao.txt daqui com o do GitHub; se lá for maior, o menu mostra o botão
## "Atualizar". Atualizar baixa o .zip do repositório, troca os arquivos do
## jogo (os saves e opções ficam em outra pasta, não são tocados), prepara as
## imagens novas (--import) e abre o jogo de novo.
##
## Só funciona rodando a pasta do projeto (não num .exe exportado).

signal checked(remote_version: int) ## -1 = não deu para conferir
signal progress(text: String)

## "usuario/repositorio" no GitHub (público). Vazio = atualização desligada.
const REPO := "JoseOtavioSantin/JogoTeste"
const BRANCH := "main"
const ZIP_PATH := "user://atualizacao.zip"

var local_version := 0
var remote_version := -1
var busy := false


func _ready() -> void:
	local_version = _read_local()


func enabled() -> bool:
	return REPO != "" and not OS.has_feature("template") # .exe exportado não se atualiza assim


func has_update() -> bool:
	return remote_version > local_version


func _read_local() -> int:
	var f := FileAccess.open("res://versao.txt", FileAccess.READ)
	return f.get_as_text().strip_edges().to_int() if f else 0


## Confere a versão no GitHub (em segundo plano).
func check() -> void:
	if not enabled() or busy:
		checked.emit(-1)
		return
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			remote_version = body.get_string_from_utf8().strip_edges().to_int()
		else:
			remote_version = -1
		checked.emit(remote_version))
	# "?t=" evita pegar uma cópia velha guardada no caminho.
	var url := "https://raw.githubusercontent.com/%s/%s/versao.txt?t=%d" % [REPO, BRANCH, Time.get_unix_time_from_system()]
	if http.request(url) != OK:
		http.queue_free()
		checked.emit(-1)


## Baixa e instala a versão nova; no fim reabre o jogo.
## Tenta pelo Godot; se a conexão segura falhar (antivírus que inspeciona
## downloads costuma causar isso), baixa pelo curl ou PowerShell do Windows,
## que confiam nos mesmos certificados do navegador.
func update() -> void:
	if busy or not enabled():
		return
	busy = true
	progress.emit("Baixando a versão nova...")
	var url := "https://codeload.github.com/%s/zip/refs/heads/%s" % [REPO, BRANCH]
	var zip_abs := ProjectSettings.globalize_path(ZIP_PATH)
	var http := HTTPRequest.new()
	http.download_file = ZIP_PATH
	http.timeout = 300.0
	http.max_redirects = 8
	add_child(http)
	var err := http.request(url, ["User-Agent: Expedicao"])
	var ok := false
	var why := "não começou"
	if err == OK:
		var r: Array = await http.request_completed
		ok = r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200
		why = "%d / %d" % [r[0], r[1]]
	http.queue_free()
	if not ok and OS.get_name() == "Windows":
		progress.emit("Baixando por outro caminho (Windows)...")
		await get_tree().process_frame
		ok = _download_windows(url, zip_abs)
	if not ok:
		busy = false
		progress.emit("Não deu para baixar (erro %s). Confira a internet ou o antivírus e tente de novo." % why)
		return
	_install()


func _download_windows(url: String, final_dest: String) -> bool:
	# Baixa numa pasta sem acento (a do jogo tem "Expedição") e depois copia.
	var dest := OS.get_environment("TEMP").path_join("expedicao_atualizacao.zip")
	DirAccess.remove_absolute(dest)
	var out := []
	# curl.exe vem no Windows 10/11.
	OS.execute("curl.exe", ["-L", "-f", "-s", "-o", dest, url], out)
	if not _zip_ok(dest):
		OS.execute("powershell.exe", ["-NoProfile", "-Command",
			"[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -UseBasicParsing -Uri '%s' -OutFile '%s'" % [url, dest]], out)
	if not _zip_ok(dest):
		return false
	DirAccess.copy_absolute(dest, final_dest)
	DirAccess.remove_absolute(dest)
	return _zip_ok(final_dest)


func _zip_ok(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return false
	var ok := z.get_files().size() > 10
	z.close()
	return ok


func _install(relaunch := true) -> void:
	progress.emit("Instalando...")
	await get_tree().process_frame
	var zip := ZIPReader.new()
	if zip.open(ZIP_PATH) != OK:
		busy = false
		progress.emit("O arquivo baixado veio com defeito. Tente de novo.")
		return
	var root := ProjectSettings.globalize_path("res://")
	var count := 0
	for entry in zip.get_files():
		# Tudo vem dentro de uma pasta "repositorio-main/": tira esse começo.
		var cut := entry.find("/")
		if cut < 0:
			continue
		var rel := entry.substr(cut + 1)
		if rel == "" or rel.ends_with("/") or rel.begins_with(".godot/") or rel.begins_with(".git/"):
			continue
		var dest := root.path_join(rel)
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var f := FileAccess.open(dest, FileAccess.WRITE)
		if f == null:
			continue
		f.store_buffer(zip.read_file(entry))
		f.close()
		count += 1
	zip.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ZIP_PATH))
	progress.emit("Preparando as imagens novas (%d arquivos)..." % count)
	await get_tree().process_frame
	if not relaunch:
		busy = false
		return
	var exe := OS.get_executable_path()
	# Importa as imagens novas (o Godot só faz isso pelo editor) e reabre.
	OS.execute(exe, ["--headless", "--path", root, "--import"])
	OS.create_process(exe, ["--path", root])
	get_tree().quit()
