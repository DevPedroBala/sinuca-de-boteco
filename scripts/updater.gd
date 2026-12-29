extends Node
# Compara o numero do APK instalado com o ultimo Release do GitHub.

signal status(text: String)

var repo := ""
var build := 0
var apk_url := ""
var latest := 0
var busy := false
var tell_result := false
var installer = null
var last_status := ""

func _ready() -> void:
	var f := FileAccess.open("res://build_info.json", FileAccess.READ)
	if f:
		var data = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			repo = str(data.get("repo", ""))
			build = int(data.get("build", 0))

func check(tell := false) -> void:
	if repo == "":
		return
	tell_result = tell
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(_checked.bind(req))
	req.request("https://api.github.com/repos/%s/releases/latest" % repo, ["User-Agent: sinucadeboteco", "Accept: application/vnd.github+json"])

func _checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, req: HTTPRequest) -> void:
	req.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if tell_result:
			status.emit("Nao consegui verificar. Confira a internet")
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not (data is Dictionary):
		return
	latest = int(str(data.get("tag_name", "v0")).trim_prefix("v"))
	for asset in data.get("assets", []):
		if str(asset.get("name", "")).ends_with(".apk"):
			apk_url = str(asset.get("browser_download_url", ""))
	if latest > build and apk_url != "":
		status.emit("ATUALIZACAO %d disponivel: abra o MENU" % latest)
	elif tell_result:
		status.emit("Voce ja esta na versao mais nova (%d)" % build)

func has_update() -> bool:
	return latest > build and apk_url != ""

func download() -> void:
	if busy or not has_update():
		return
	busy = true
	status.emit("Baixando atualizacao...")
	var req := HTTPRequest.new()
	req.download_file = "user://update.apk"
	add_child(req)
	req.request_completed.connect(_downloaded.bind(req))
	req.request(apk_url, ["User-Agent: sinucadeboteco"])

func _downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray, req: HTTPRequest) -> void:
	req.queue_free()
	busy = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		status.emit("Falha ao baixar. Tente de novo pelo MENU")
		return
	_install(ProjectSettings.globalize_path("user://update.apk"))

# Instalador nativo (android_src/java).
func _install(path: String) -> void:
	var java = JavaClassWrapper.wrap("com.sinucadeboteco.update.Updater")
	if java == null or not Engine.has_singleton("AndroidRuntime"):
		status.emit("Instalador indisponivel nesta versao")
		return
	installer = java
	java.install(Engine.get_singleton("AndroidRuntime").getActivity(), path)

func _process(_delta: float) -> void:
	if installer == null:
		return
	var text := str(installer.getStatus())
	if text != last_status:
		last_status = text
		status.emit(text)
