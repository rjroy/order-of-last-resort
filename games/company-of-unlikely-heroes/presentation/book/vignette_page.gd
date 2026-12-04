extends "res://presentation/book/guild_book_page.gd"
## One illustrated leaf. The caller owns where it opens and what closing does.

const CAPTION := "You held the line, Edwin. Rather well."

var _close_requested: Callable


func populate(page: VBoxContainer, close_requested: Callable, allow_cancel := false) -> void:
	_close_requested = close_requested
	set_process_unhandled_input(allow_cancel)
	page.add_theme_constant_override("separation", 12)
	var title := text(page, "Marta and Edwin", 36, INK, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var illustration := Illustration.new()
	illustration.name = "VignetteIllustration"
	illustration.size_flags_vertical = Control.SIZE_EXPAND_FILL
	illustration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	illustration.accessibility_name = "Marta rolls a bandage beside Edwin and his battered shield."
	page.add_child(illustration)

	var dialogue := stack(page, 2)
	var caption := text(dialogue, CAPTION, 28, INK, "italic")
	caption.name = "VignetteCaption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var speaker := text(dialogue, "Marta", 16, SUBTLE)
	speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var actions := row(page, 12)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	var replay := button(actions, "VignetteReplay", "Replay", "QuietButton")
	replay.focus_mode = Control.FOCUS_ALL
	replay.pressed.connect(illustration.replay)
	var close := button(actions, "VignetteClose", "Close")
	close.focus_mode = Control.FOCUS_ALL
	close.pressed.connect(close_requested)
	if allow_cancel:
		close.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_requested.call()


class Illustration extends Control:
	enum Pose { REST, GLANCE, RELEASE }

	const ART := "res://assets/vignettes/marta-edwin/"
	const REST_HOLD := 1.8
	const GLANCE_HOLD := 1.2
	const GLANCE_ORIGIN := Vector2(201, 233)
	const RELEASE_ORIGIN := Vector2(313, 188)

	var _rest: Texture2D
	var _glance: Texture2D
	var _release: Texture2D
	var _pose := Pose.REST
	var _hold := Timer.new()

	func _ready() -> void:
		_rest = load(ART + "rest.png") as Texture2D
		_glance = load(ART + "glance.png") as Texture2D
		_release = load(ART + "release.png") as Texture2D
		_hold.one_shot = true
		_hold.timeout.connect(_advance_pose)
		add_child(_hold)
		resized.connect(queue_redraw)
		replay()

	func replay() -> void:
		_pose = Pose.REST
		queue_redraw()
		_hold.start(REST_HOLD)

	func _advance_pose() -> void:
		if _pose == Pose.REST:
			_pose = Pose.GLANCE
			_hold.start(GLANCE_HOLD)
		else:
			_pose = Pose.RELEASE
		queue_redraw()

	func _draw() -> void:
		if _rest == null:
			return
		var side := minf(size.x, size.y)
		var origin := (size - Vector2.ONE * side) * 0.5
		# Everything draws in plate pixels through one centered transform.
		draw_set_transform(origin, 0.0, Vector2.ONE * (side / _rest.get_width()))
		draw_texture(_rest, Vector2.ZERO)
		match _pose:
			Pose.GLANCE:
				if _glance != null:
					draw_texture(_glance, GLANCE_ORIGIN)
			Pose.RELEASE:
				if _release != null:
					draw_texture(_release, RELEASE_ORIGIN)
