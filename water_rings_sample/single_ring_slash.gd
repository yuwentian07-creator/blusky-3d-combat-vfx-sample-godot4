extends Node3D
## WaterRingsR2 Free Sample — Sub01_SingleRingSlash (01_IceWater only).
## 98 local frames at 60 Hz. Drop onto a WeaponSocket or world Node3D and call play().
signal finished

const RING_MAT = preload("res://water_rings_sample/data/RingMaterial.tres")
const RING_MESH = preload("res://water_rings_sample/data/Ring_Single.res")
const BANK = preload("res://water_rings_sample/data/SingleRingBank.res")
const NOISE = preload("res://water_rings_sample/data/Noise_FBM.png")
const CLIP = preload("res://water_rings_sample/audio/02_RingSlash_01.wav")
const DURATION_FRAMES := 98.0
const CONTACT_OFFSET := 2.92 # 6.42 lead-in -> shader contact 3.5

@export var auto_play := true
@export var enable_sound := true
@export var loop := false

@export_group("Single Ring Slash (Ice Water Sample)")
@export_range(0.01, 10.0, 0.01) var radius_scale := 1.0:
	set(value):
		radius_scale = maxf(0.01, value)
		_update_pivot()
@export var yaw_deg := 0.0:
	set(value):
		yaw_deg = value
		_update_pivot()
@export var pitch_deg := 0.0:
	set(value):
		pitch_deg = value
		_update_pivot()
@export var roll_deg := 0.0:
	set(value):
		roll_deg = value
		_update_pivot()
@export_range(0.0, 4.0, 0.01) var intensity := 1.0:
	set(value):
		intensity = maxf(0.0, value)
		_set_param("intensity", intensity)
@export_range(0.0, 1.0, 0.01) var opacity := 1.0:
	set(value):
		opacity = clampf(value, 0.0, 1.0)
		_set_param("opacity", opacity)
@export_range(0.01, 10.0, 0.01) var scale_mult := 1.0:
	set(value):
		scale_mult = maxf(0.01, value)
		_update_pivot()
@export_range(0.05, 3.0, 0.01) var speed_mult := 1.0:
	set(value):
		speed_mult = clampf(value, 0.05, 3.0)
		if is_instance_valid(_audio):
			_audio.pitch_scale = speed_mult

var film_space := false
var manual_clock := false
var clock_frame := 0.0
var source_frame := 0.0
var playing := false
var _active := false
var _sink_available := true
var _audio_triggered := false
var _pivot: Node3D
var _audio: AudioStreamPlayer
var _layers: Array[Dictionary] = []

func _ready() -> void:
	_sink_available = AudioServer.get_driver_name() != "Dummy" or "--write-movie" in OS.get_cmdline_args() or "--exercise-audio" in OS.get_cmdline_user_args()
	_pivot = Node3D.new()
	_pivot.name = "LocalPivot"
	add_child(_pivot)
	_update_pivot()
	for layer in 3:
		var mat: ShaderMaterial = RING_MAT.duplicate()
		mat.render_priority = layer
		mat.set_shader_parameter("layer_mode", layer)
		mat.set_shader_parameter("film_space", film_space)
		mat.set_shader_parameter("stress", BANK.stress)
		mat.set_shader_parameter("noise_fbm", NOISE)
		mat.set_shader_parameter("polar", BANK.polar)
		mat.set_shader_parameter("contact_frame", 3.5)
		mat.set_shader_parameter("stress_offset", 22.0)
		mat.set_shader_parameter("intensity", intensity)
		mat.set_shader_parameter("opacity", opacity)
		var mi := MeshInstance3D.new()
		mi.name = "ArcSingle_%d" % layer
		mi.mesh = RING_MESH
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(mi)
		_layers.append({"node": mi, "mat": mat})
	_audio = AudioStreamPlayer.new()
	_audio.name = "CueSlash01"
	_audio.stream = CLIP
	_audio.pitch_scale = speed_mult
	add_child(_audio)
	visible = false
	if auto_play:
		play()

func _set_param(key: String, val) -> void:
	for item in _layers:
		item.mat.set_shader_parameter(key, val)

func set_user_params(values: Dictionary) -> void:
	for k in ["intensity", "opacity", "scale_mult", "speed_mult", "radius_scale", "yaw_deg", "pitch_deg", "roll_deg"]:
		if values.has(k):
			set(k, values[k])

func _update_pivot() -> void:
	if not is_instance_valid(_pivot):
		return
	_pivot.basis = Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), deg_to_rad(roll_deg))) * (radius_scale * scale_mult)

func play(start_sec: float = 0.0) -> void:
	playing = true
	seek_frame(start_sec * 60.0)

func stop() -> void:
	playing = false
	_active = false
	visible = false
	_audio_triggered = false
	if is_instance_valid(_audio):
		_audio.stop()
	clock_frame = 0.0

func seek_frame(frame: float) -> void:
	_active = true
	visible = true
	clock_frame = clampf(frame, 0.0, DURATION_FRAMES - 0.001)
	_draw_frame()
	_sync_audio(true)

func advance(delta: float) -> void:
	if not playing:
		return
	clock_frame += delta * 60.0 * speed_mult
	if absf(clock_frame - roundf(clock_frame)) < 0.000001:
		clock_frame = roundf(clock_frame)
	if clock_frame >= DURATION_FRAMES:
		if loop:
			play(fmod(clock_frame, DURATION_FRAMES) / 60.0)
		else:
			stop()
			finished.emit()
		return
	_draw_frame()
	_sync_audio(false)

func _process(delta: float) -> void:
	if not manual_clock:
		advance(delta)

func _sync_audio(reset: bool) -> void:
	if not is_instance_valid(_audio):
		return
	if reset:
		_audio.stop()
		_audio_triggered = false
	var t := clock_frame / 60.0
	if playing and enable_sound and _sink_available and not _audio_triggered and t >= 0.0 and t < _audio.stream.get_length():
		_audio.play(t)
		_audio_triggered = true

func _draw_frame() -> void:
	if not _active:
		return
	var f := clock_frame - CONTACT_OFFSET
	source_frame = f
	var q: Vector4 = BANK.shape
	q.w = 1.0 - smoothstep(34.0, 72.0, f)
	var show := f >= 0.0 and f <= q.x + 6.0
	for item in _layers:
		item.node.visible = show
		item.mat.set_shader_parameter("frame", f)
		item.mat.set_shader_parameter("shape_params", q)
