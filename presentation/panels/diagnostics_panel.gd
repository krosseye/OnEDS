extends Control
## The developer overlay's performance card, at the centre right.

const PERF_INTERVAL := 0.25

## Whether the panel is on; static so it stays on across levels (each level builds a new panel).
static var enabled := false

var _perf := Label.new()
var _elapsed := 0.0
## A developer readout, not translated.
const PERF_TEXT := (
	"FPS %d   Frame %.1f ms   Worst %.1f ms\n" + "Process %.1f ms   Physics %.1f ms\n"
	+ "Draw calls %d   Objects %d   Primitives %d\n" + "Video %.0f MB   Memory %.0f MB   Nodes %d"
)

var _worst := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS # keep measuring while paused
	visible = enabled
	var card := PanelContainer.new()
	card.theme_type_variation = &"HudCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_perf.theme_type_variation = &"HudText"
	card.add_child(_perf)
	add_child(card)
	refresh_perf()


func set_enabled(on: bool) -> void:
	enabled = on
	visible = on


func _process(delta: float) -> void:
	if not visible:
		return
	_worst = maxf(_worst, delta)
	_elapsed += delta
	if _elapsed >= PERF_INTERVAL:
		refresh_perf()


func refresh_perf() -> void:
	var mb := 1.0 / (1024.0 * 1024.0)
	_perf.text = PERF_TEXT % [
		Performance.get_monitor(Performance.TIME_FPS),
		1000.0 / maxf(Engine.get_frames_per_second(), 1.0),
		_worst * 1000.0,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) * mb,
		Performance.get_monitor(Performance.MEMORY_STATIC) * mb,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
	]
	_elapsed = 0.0
	_worst = 0.0
