extends Node2D
## NEON PONG - game ping pong neon melawan AI.
## Semua visual digambar prosedural dan efek suara disintesis saat runtime.

const VIEW := Vector2(1152.0, 648.0)
const FIELD := Rect2(72.0, 48.0, 1008.0, 552.0)
const PADDLE_SIZE := Vector2(18.0, 118.0)
const BALL_RADIUS := 10.0
const WIN_SCORE := 7
const BASE_BALL_SPEED := 440.0
const MAX_BALL_SPEED := 1150.0
const PLAYER_X := 100.0
const AI_X := 1052.0
const PLAYER_KEY_SPEED := 760.0

const COL_BG := Color(0.02, 0.035, 0.08)
const COL_PLAYER := Color(0.12, 0.9, 1.0)
const COL_AI := Color(1.0, 0.23, 0.5)
const COL_BALL := Color(1.0, 0.96, 0.8)
const COL_TEXT := Color(0.92, 0.96, 1.0)

const DIFF_NAMES := ["MUDAH", "SEDANG", "SUSAH"]
const DIFF_COLORS := [
	Color(0.22, 0.95, 0.63),
	Color(1.0, 0.78, 0.29),
	Color(1.0, 0.23, 0.5),
]
const AI_SPEED := [380.0, 560.0, 780.0]
const AI_ERROR := [95.0, 44.0, 15.0]
const AI_SMOOTH := [4.0, 8.0, 14.0]

enum State { MENU, PLAYING, PAUSED, GAME_OVER }

var state: int = State.MENU
var difficulty: int = 1
var time := 0.0
var mouse_pos := Vector2(-1000.0, -1000.0)
var muted := false

var scores: Array[int] = [0, 0]
var winner := 0
var last_scorer := 0

var ball_pos := Vector2(576.0, 324.0)
var ball_vel := Vector2.ZERO
var ball_speed := BASE_BALL_SPEED
var ball_active := false
var serve_timer := 0.0
var rally := 0
var ai_error := 0.0

var player_y := 324.0
var player_target_y := 324.0
var player_vy := 0.0
var ai_y := 324.0
var ai_target_y := 324.0
var ai_vy := 0.0

var trail: Array = []
var particles: Array = []
var paddle_flash: Array[float] = [0.0, 0.0]
var score_pop: Array[float] = [0.0, 0.0]
var shake := 0.0
var goal_flash := 0.0
var goal_color := COL_PLAYER

var font: Font
var snd_hit: AudioStreamWAV
var snd_wall: AudioStreamWAV
var snd_serve: AudioStreamWAV
var snd_click: AudioStreamWAV
var snd_score_good: AudioStreamWAV
var snd_score_bad: AudioStreamWAV
var snd_win: AudioStreamWAV
var snd_lose: AudioStreamWAV
var players: Array[AudioStreamPlayer] = []
var next_player := 0


func _ready() -> void:
	font = ThemeDB.fallback_font
	_build_sounds()
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	queue_redraw()


# ---------------------------------------------------------------- AUDIO ----

func _make_tone(freqs: Array, dur: float, shape: String, vol: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var env := pow(1.0 - float(i) / float(n), 1.8)
		var attack := minf(1.0, t / 0.004)
		var s := 0.0
		for f in freqs:
			var ph := fmod(t * float(f), 1.0)
			match shape:
				"sine":
					s += sin(TAU * t * float(f))
				"square":
					s += (1.0 if ph < 0.5 else -1.0) * 0.6
				"tri":
					s += 4.0 * absf(ph - 0.5) - 1.0
		s = s / float(freqs.size()) * env * attack * vol
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.mix_rate = rate
	st.stereo = false
	st.loop_mode = AudioStreamWAV.LOOP_DISABLED
	st.data = data
	return st


func _build_sounds() -> void:
	snd_hit = _make_tone([520.0, 1040.0], 0.09, "square", 0.32)
	snd_wall = _make_tone([300.0], 0.07, "tri", 0.30)
	snd_serve = _make_tone([440.0, 660.0], 0.14, "tri", 0.30)
	snd_click = _make_tone([720.0], 0.045, "square", 0.20)
	snd_score_good = _make_tone([660.0, 880.0, 1320.0], 0.36, "tri", 0.40)
	snd_score_bad = _make_tone([220.0, 165.0], 0.36, "sine", 0.42)
	snd_win = _make_tone([523.0, 659.0, 784.0, 1047.0], 0.8, "sine", 0.50)
	snd_lose = _make_tone([330.0, 262.0, 196.0], 0.9, "sine", 0.45)


func _play(stream: AudioStreamWAV, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if muted or stream == null:
		return
	var p := players[next_player]
	next_player = (next_player + 1) % players.size()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()


# ---------------------------------------------------------------- INPUT ----

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse_pos = event.position
		if state == State.PLAYING:
			player_target_y = event.position.y
	elif event is InputEventMouseButton:
		mouse_pos = event.position
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_handle_click(event.position)
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_handle_key(event.keycode)


func _handle_key(k: int) -> void:
	if k == KEY_M:
		muted = not muted
		AudioServer.set_bus_mute(0, muted)
		if not muted:
			_play(snd_click, 1.0, -4.0)
		return
	match state:
		State.MENU:
			if k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
				start_game()
			elif k == KEY_LEFT or k == KEY_A:
				difficulty = maxi(0, difficulty - 1)
				_play(snd_click, 0.9 + difficulty * 0.1, -4.0)
			elif k == KEY_RIGHT or k == KEY_D:
				difficulty = mini(2, difficulty + 1)
				_play(snd_click, 0.9 + difficulty * 0.1, -4.0)
			elif k == KEY_1 or k == KEY_2 or k == KEY_3:
				difficulty = [KEY_1, KEY_2, KEY_3].find(k)
				_play(snd_click, 0.9 + difficulty * 0.1, -4.0)
		State.PLAYING:
			if k == KEY_P or k == KEY_ESCAPE:
				state = State.PAUSED
				_play(snd_click, 0.9, -4.0)
		State.PAUSED:
			if k == KEY_P or k == KEY_ESCAPE or k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
				state = State.PLAYING
				_play(snd_click, 1.1, -4.0)
			elif k == KEY_Q or k == KEY_BACKSPACE:
				go_to_menu()
		State.GAME_OVER:
			if k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE or k == KEY_R:
				start_game()
			elif k == KEY_ESCAPE or k == KEY_Q:
				go_to_menu()


func _handle_click(pos: Vector2) -> void:
	match state:
		State.MENU:
			for i in 3:
				if _diff_rect(i).has_point(pos):
					if difficulty != i:
						difficulty = i
						_play(snd_click, 0.9 + difficulty * 0.1, -4.0)
					return
			if _start_rect().has_point(pos):
				start_game()
		State.PAUSED:
			if _over_rect(0).has_point(pos):
				state = State.PLAYING
				_play(snd_click, 1.1, -4.0)
			elif _over_rect(1).has_point(pos):
				go_to_menu()
		State.GAME_OVER:
			if _over_rect(0).has_point(pos):
				start_game()
			elif _over_rect(1).has_point(pos):
				go_to_menu()


# ------------------------------------------------------------ GAME FLOW ----

func start_game() -> void:
	scores[0] = 0
	scores[1] = 0
	rally = 0
	winner = 0
	ball_pos = FIELD.get_center()
	ball_speed = BASE_BALL_SPEED
	ball_vel = Vector2.ZERO
	ball_active = false
	serve_timer = 1.1
	player_y = FIELD.get_center().y
	player_target_y = player_y
	player_vy = 0.0
	ai_y = player_y
	ai_target_y = player_y
	ai_vy = 0.0
	trail.clear()
	particles.clear()
	paddle_flash[0] = 0.0
	paddle_flash[1] = 0.0
	score_pop[0] = 0.0
	score_pop[1] = 0.0
	shake = 0.0
	goal_flash = 0.0
	last_scorer = randi() % 2
	_new_ai_error()
	state = State.PLAYING
	_play(snd_click, 1.2, -4.0)
	_spawn_sparks(ball_pos, COL_BALL, 18, 60.0, 260.0)


func go_to_menu() -> void:
	state = State.MENU
	trail.clear()
	particles.clear()
	shake = 0.0
	goal_flash = 0.0
	ball_active = false
	_play(snd_click, 0.9, -4.0)


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	time += delta
	shake = maxf(0.0, shake - delta * 42.0)
	goal_flash = maxf(0.0, goal_flash - delta * 2.2)
	for i in 2:
		paddle_flash[i] = maxf(0.0, paddle_flash[i] - delta * 5.0)
		score_pop[i] = maxf(0.0, score_pop[i] - delta * 3.0)
	if state == State.PLAYING:
		_update_player(delta)
		_update_ai(delta)
		_update_ball(delta)
		_update_trail(delta)
		_update_particles(delta)
	elif state == State.GAME_OVER or state == State.MENU:
		_update_trail(delta)
		_update_particles(delta)
	queue_redraw()


# ---------------------------------------------------------------- UPDATE ----

func _update_player(delta: float) -> void:
	var axis := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		axis -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		axis += 1.0
	var half := PADDLE_SIZE.y * 0.5
	var lo := FIELD.position.y + half
	var hi := FIELD.end.y - half
	if axis != 0.0:
		player_target_y = clampf(player_target_y + axis * PLAYER_KEY_SPEED * delta, lo, hi)
	player_target_y = clampf(player_target_y, lo, hi)
	var prev := player_y
	var k := 1.0 - exp(-26.0 * delta)
	player_y = clampf(lerpf(player_y, player_target_y, k), lo, hi)
	player_vy = (player_y - prev) / maxf(delta, 0.0001)


func _update_ai(delta: float) -> void:
	var half := PADDLE_SIZE.y * 0.5
	var lo := FIELD.position.y + half
	var hi := FIELD.end.y - half
	var target := FIELD.get_center().y + sin(time * 1.2) * 36.0
	if ball_active and ball_vel.x > 0.0:
		target = _predict_ball_y(AI_X) + ai_error
	target = clampf(target, lo, hi)
	ai_target_y = lerpf(ai_target_y, target, 1.0 - exp(-float(AI_SMOOTH[difficulty]) * delta))
	var prev := ai_y
	ai_y = clampf(move_toward(ai_y, ai_target_y, float(AI_SPEED[difficulty]) * delta), lo, hi)
	ai_vy = (ai_y - prev) / maxf(delta, 0.0001)


func _predict_ball_y(target_x: float) -> float:
	if ball_vel.x <= 0.0:
		return FIELD.get_center().y
	var t := (target_x - ball_pos.x) / ball_vel.x
	var y := ball_pos.y + ball_vel.y * t
	var top := FIELD.position.y + BALL_RADIUS
	var bottom := FIELD.end.y - BALL_RADIUS
	var span := bottom - top
	var rel := fposmod(y - top, span * 2.0)
	if rel > span:
		rel = span * 2.0 - rel
	return top + rel


func _new_ai_error() -> void:
	var e := float(AI_ERROR[difficulty]) * randf_range(-1.0, 1.0)
	if difficulty == 0 and randf() < 0.25:
		e += randf_range(-70.0, 70.0)
	ai_error = e


func _update_ball(delta: float) -> void:
	if not ball_active:
		serve_timer -= delta
		if serve_timer <= 0.0:
			_launch_ball()
		return
	var dist := ball_vel.length() * delta
	var steps := maxi(1, int(ceil(dist / 6.0)))
	var step := delta / float(steps)
	for s in steps:
		ball_pos += ball_vel * step
		_check_walls()
		_check_paddles()
		if _check_goal():
			break


func _launch_ball() -> void:
	ball_active = true
	ball_pos = FIELD.get_center()
	ball_speed = BASE_BALL_SPEED
	var dir_x := 1.0 if last_scorer == 0 else -1.0
	var ang := randf_range(-0.32, 0.32)
	ball_vel = Vector2(cos(ang) * dir_x, sin(ang)).normalized() * ball_speed
	if dir_x > 0.0:
		_new_ai_error()
	_play(snd_serve, 1.0, -4.0)
	_spawn_sparks(ball_pos, COL_BALL, 10, 60.0, 200.0)


func _check_walls() -> void:
	var top := FIELD.position.y + BALL_RADIUS
	var bottom := FIELD.end.y - BALL_RADIUS
	if ball_pos.y < top and ball_vel.y < 0.0:
		ball_pos.y = top
		ball_vel.y = -ball_vel.y
		_on_wall_hit()
	elif ball_pos.y > bottom and ball_vel.y > 0.0:
		ball_pos.y = bottom
		ball_vel.y = -ball_vel.y
		_on_wall_hit()


func _on_wall_hit() -> void:
	shake = minf(shake + 2.5, 16.0)
	_spawn_sparks(ball_pos, COL_BALL, 7, 60.0, 260.0, Vector2(0.0, signf(ball_vel.y)), 140.0)
	_play(snd_wall, 1.0 + minf(float(rally), 12.0) * 0.02, -2.0)


func _circle_hits_rect(rect: Rect2) -> bool:
	var cx := clampf(ball_pos.x, rect.position.x, rect.end.x)
	var cy := clampf(ball_pos.y, rect.position.y, rect.end.y)
	var dx := ball_pos.x - cx
	var dy := ball_pos.y - cy
	return dx * dx + dy * dy <= BALL_RADIUS * BALL_RADIUS


func _check_paddles() -> void:
	var half_w := PADDLE_SIZE.x * 0.5
	var half_h := PADDLE_SIZE.y * 0.5
	if ball_vel.x < 0.0:
		var r := Rect2(PLAYER_X - half_w, player_y - half_h, PADDLE_SIZE.x, PADDLE_SIZE.y)
		if _circle_hits_rect(r):
			_paddle_bounce(r, 0)
	elif ball_vel.x > 0.0:
		var r := Rect2(AI_X - half_w, ai_y - half_h, PADDLE_SIZE.x, PADDLE_SIZE.y)
		if _circle_hits_rect(r):
			_paddle_bounce(r, 1)


func _paddle_bounce(rect: Rect2, who: int) -> void:
	var cy := rect.get_center().y
	var rel := clampf((ball_pos.y - cy) / (PADDLE_SIZE.y * 0.5 + BALL_RADIUS), -1.0, 1.0)
	ball_speed = minf(ball_speed * 1.045 + 10.0, MAX_BALL_SPEED)
	var ang := rel * deg_to_rad(56.0)
	var dir := Vector2(cos(ang), sin(ang))
	dir.x = absf(dir.x) if who == 0 else -absf(dir.x)
	ball_vel = dir * ball_speed
	var pv := player_vy if who == 0 else ai_vy
	ball_vel.y = clampf(ball_vel.y + pv * 0.16, -ball_speed * 0.82, ball_speed * 0.82)
	ball_vel = ball_vel.normalized() * ball_speed
	if who == 0:
		ball_pos.x = rect.end.x + BALL_RADIUS
		paddle_flash[0] = 1.0
		_new_ai_error()
	else:
		ball_pos.x = rect.position.x - BALL_RADIUS
		paddle_flash[1] = 1.0
	rally += 1
	shake = minf(shake + 4.0, 16.0)
	var col: Color = COL_PLAYER if who == 0 else COL_AI
	var out_dir := Vector2(1.0 if who == 0 else -1.0, 0.0)
	_spawn_sparks(ball_pos, col, 16, 100.0, 440.0, out_dir, 220.0, ball_vel * 0.18)
	_play(snd_hit, 1.0 + minf(float(rally), 16.0) * 0.03, 0.0)


func _check_goal() -> bool:
	if ball_pos.x < FIELD.position.x - 14.0:
		ball_pos.x = FIELD.position.x - 14.0
		_handle_goal(1)
		return true
	elif ball_pos.x > FIELD.end.x + 14.0:
		ball_pos.x = FIELD.end.x + 14.0
		_handle_goal(0)
		return true
	return false


func _handle_goal(scorer: int) -> void:
	scores[scorer] += 1
	score_pop[scorer] = 1.0
	last_scorer = scorer
	ball_active = false
	ball_vel = Vector2.ZERO
	trail.clear()
	shake = 18.0
	goal_flash = 1.0
	goal_color = COL_PLAYER if scorer == 0 else COL_AI
	_spawn_sparks(ball_pos, goal_color, 52, 120.0, 640.0)
	_play(snd_score_good if scorer == 0 else snd_score_bad)
	if scores[scorer] >= WIN_SCORE:
		winner = scorer
		state = State.GAME_OVER
		ball_pos = FIELD.get_center()
		_play(snd_win if scorer == 0 else snd_lose, 1.0, -3.0)
		return
	ball_pos = FIELD.get_center()
	ball_speed = BASE_BALL_SPEED
	serve_timer = 1.2
	rally = 0


# ------------------------------------------------------------- PARTICLES ----

func _spawn_sparks(pos: Vector2, color: Color, count: int, vmin: float, vmax: float,
		base_dir: Vector2 = Vector2.ZERO, spread_deg: float = 360.0, inherit: Vector2 = Vector2.ZERO) -> void:
	if particles.size() > 420:
		return
	for i in count:
		var ang: float
		if base_dir == Vector2.ZERO:
			ang = randf() * TAU
		else:
			ang = base_dir.angle() + deg_to_rad(randf_range(-spread_deg * 0.5, spread_deg * 0.5))
		var spd := randf_range(vmin, vmax)
		var life := randf_range(0.3, 0.8)
		particles.append({
			"pos": pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd + inherit,
			"life": life,
			"max": life,
			"color": color,
			"size": randf_range(1.6, 4.2),
		})


func _update_particles(delta: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		var life: float = float(p["life"]) - delta
		p["life"] = life
		if life <= 0.0:
			particles.remove_at(i)
			continue
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		p["vel"] = (p["vel"] as Vector2) * exp(-2.6 * delta)


func _update_trail(delta: float) -> void:
	for i in range(trail.size() - 1, -1, -1):
		var life: float = float(trail[i]["life"]) - delta * 4.2
		trail[i]["life"] = life
		if life <= 0.0:
			trail.remove_at(i)
	if state == State.PLAYING and ball_active:
		trail.append({"pos": ball_pos, "life": 1.0})
		if trail.size() > 22:
			trail.remove_at(0)


# ------------------------------------------------------------ UI LAYOUT ----

func _diff_rect(i: int) -> Rect2:
	var w := 184.0
	var gap := 20.0
	var total := w * 3.0 + gap * 2.0
	var x0 := (VIEW.x - total) * 0.5
	return Rect2(x0 + i * (w + gap), 316.0, w, 54.0)


func _start_rect() -> Rect2:
	return Rect2(VIEW.x * 0.5 - 130.0, 420.0, 260.0, 60.0)


func _over_rect(i: int) -> Rect2:
	var w := 230.0
	var gap := 24.0
	var x0 := VIEW.x * 0.5 - (w * 2.0 + gap) * 0.5
	return Rect2(x0 + i * (w + gap), 420.0, w, 58.0)


func _make_sb(bg: Color, border: Color, bw: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 8
	sb.anti_aliasing = true
	return sb


func _text(txt: String, x_center: float, baseline: float, size: int, color: Color,
		glow_color: Color = Color(0, 0, 0, 0), glow: int = 0) -> void:
	if font == null:
		return
	var pos := Vector2(x_center - 700.0, baseline)
	if glow > 0 and glow_color.a > 0.0:
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 1400.0, size,
				int(glow * 1.8), Color(glow_color, glow_color.a * 0.4))
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 1400.0, size,
				glow, glow_color)
	draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 1400.0, size, color)


# --------------------------------------------------------------- DRAWING ----

func _draw() -> void:
	_draw_background()
	var off := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	draw_set_transform(off)
	_draw_field_border()
	if state != State.MENU:
		_draw_goal_flash()
		if state != State.GAME_OVER:
			_draw_scores()
			_draw_paddles()
			_draw_trail()
			_draw_ball()
		_draw_particles()
	draw_set_transform(Vector2.ZERO)
	_draw_hud()
	if state == State.MENU:
		_draw_menu()
	elif state == State.PAUSED:
		_draw_pause_overlay()
	elif state == State.GAME_OVER:
		_draw_game_over_overlay()


func _draw_background() -> void:
	draw_rect(Rect2(-50.0, -50.0, VIEW.x + 100.0, VIEW.y + 100.0), COL_BG)
	var c := FIELD.get_center()
	for i in 9:
		draw_circle(c, 520.0 - i * 48.0, Color(0.1, 0.35, 0.75, 0.009))
	for i in 5:
		draw_circle(Vector2(0.0, VIEW.y * 0.5), 240.0 - i * 40.0, Color(COL_PLAYER, 0.006))
		draw_circle(Vector2(VIEW.x, VIEW.y * 0.5), 240.0 - i * 40.0, Color(COL_AI, 0.006))
	var grid_col := Color(0.25, 0.45, 0.8, 0.035)
	var step := 48.0
	var ox := fmod(time * 6.0, step)
	var x := -step + ox
	while x < VIEW.x + step:
		draw_line(Vector2(x, 0.0), Vector2(x, VIEW.y), grid_col, 1.0)
		x += step
	var oy := fmod(time * 4.0, step)
	var y := -step + oy
	while y < VIEW.y + step:
		draw_line(Vector2(0.0, y), Vector2(VIEW.x, y), grid_col, 1.0)
		y += step


func _draw_field_border() -> void:
	var base := Color(0.48, 0.74, 1.0)
	for layer in [[16.0, 0.045], [10.0, 0.08], [4.0, 0.35], [1.5, 0.85]]:
		draw_rect(FIELD, Color(base, float(layer[1])), false, float(layer[0]))
	var cx := FIELD.get_center().x
	var y := FIELD.position.y + 22.0
	while y < FIELD.end.y - 26.0:
		draw_rect(Rect2(cx - 1.5, y, 3.0, 18.0), Color(0.55, 0.75, 1.0, 0.22))
		y += 36.0


func _draw_goal_flash() -> void:
	if goal_flash <= 0.0:
		return
	var a := goal_flash * goal_flash * 0.35
	if goal_color == COL_PLAYER:
		draw_rect(Rect2(FIELD.end.x - 70.0, FIELD.position.y, 70.0, FIELD.size.y), Color(COL_PLAYER, a * 0.5))
		draw_rect(Rect2(FIELD.end.x - 5.0, FIELD.position.y, 5.0, FIELD.size.y), Color(COL_PLAYER, a))
	else:
		draw_rect(Rect2(FIELD.position.x, FIELD.position.y, 70.0, FIELD.size.y), Color(COL_AI, a * 0.5))
		draw_rect(Rect2(FIELD.position.x, FIELD.position.y, 5.0, FIELD.size.y), Color(COL_AI, a))


func _draw_scores() -> void:
	var cx := FIELD.get_center().x
	for i in 2:
		var col: Color = COL_PLAYER if i == 0 else COL_AI
		var pop := score_pop[i]
		var x := cx - 138.0 if i == 0 else cx + 138.0
		var size := int(94.0 + pop * 14.0)
		var base_y := 164.0 - pop * 10.0
		_text(str(scores[i]), x, base_y, size, Color(col, 0.92), Color(col, 0.28 + pop * 0.3), 10 + int(pop * 6.0))
		_text("KAMU" if i == 0 else "AI", x, 190.0, 14, Color(col, 0.5))


func _draw_paddles() -> void:
	_draw_paddle(PLAYER_X, player_y, COL_PLAYER, paddle_flash[0])
	_draw_paddle(AI_X, ai_y, COL_AI, paddle_flash[1])


func _draw_paddle(x: float, y: float, col: Color, flash: float) -> void:
	var rect := Rect2(x - PADDLE_SIZE.x * 0.5, y - PADDLE_SIZE.y * 0.5, PADDLE_SIZE.x, PADDLE_SIZE.y)
	var f := 1.0 + flash * 0.25
	draw_rect(rect.grow(14.0 * f), Color(col, 0.045 + flash * 0.06))
	draw_rect(rect.grow(8.0 * f), Color(col, 0.1 + flash * 0.1))
	draw_rect(rect.grow(3.0), Color(col, 0.35 + flash * 0.3))
	draw_rect(rect, Color(col, 0.95).lerp(Color(1, 1, 1, 1), flash * 0.6))
	draw_rect(Rect2(rect.position.x + 5.0, rect.position.y + 6.0, 3.0, rect.size.y - 12.0),
			Color(1, 1, 1, 0.45 + flash * 0.4))


func _draw_trail() -> void:
	var n := trail.size()
	for i in n:
		var tr: Dictionary = trail[i]
		var a := clampf(float(tr["life"]), 0.0, 1.0) * (float(i + 1) / float(n)) * 0.4
		var rad := BALL_RADIUS * (0.25 + 0.7 * float(i + 1) / float(n))
		draw_circle(tr["pos"], rad, Color(COL_BALL, a))


func _draw_ball() -> void:
	if not ball_active:
		if state == State.PLAYING:
			var c := FIELD.get_center()
			var pulse := 0.5 + 0.5 * sin(time * 9.0)
			var r := 26.0 + pulse * 6.0
			draw_arc(c, r, 0.0, TAU, 48, Color(COL_BALL, 0.2 + pulse * 0.25), 2.0, true)
			draw_arc(c, r + 8.0, 0.0, TAU, 48, Color(COL_BALL, 0.08 + pulse * 0.1), 4.0, true)
			draw_circle(c, BALL_RADIUS, Color(COL_BALL, 0.85 + pulse * 0.15))
		return
	draw_circle(ball_pos, BALL_RADIUS * 3.0, Color(COL_BALL, 0.07))
	draw_circle(ball_pos, BALL_RADIUS * 2.1, Color(COL_BALL, 0.14))
	draw_circle(ball_pos, BALL_RADIUS * 1.45, Color(COL_BALL, 0.28))
	draw_circle(ball_pos, BALL_RADIUS, COL_BALL)
	draw_circle(ball_pos + Vector2(-2.5, -3.0), BALL_RADIUS * 0.38, Color(1, 1, 1, 0.85))


func _draw_particles() -> void:
	for p in particles:
		var ratio: float = clampf(float(p["life"]) / float(p["max"]), 0.0, 1.0)
		var col: Color = p["color"]
		var pos: Vector2 = p["pos"]
		var rad := float(p["size"]) * (0.35 + 0.65 * ratio)
		draw_circle(pos, rad * 2.4, Color(col, 0.12 * ratio))
		draw_circle(pos, rad, Color(col, 0.9 * ratio))


func _draw_hud() -> void:
	if state == State.PLAYING or state == State.PAUSED:
		_text("P / Esc: PAUSE", 100.0, 32.0, 13, Color(COL_TEXT, 0.32))
		var sound_label := "M: SUARA OFF" if muted else "M: SUARA ON"
		_text(sound_label, VIEW.x - 100.0, 32.0, 13, Color(COL_TEXT, 0.32))
		if rally > 0:
			_text("RALLY %d" % rally, VIEW.x * 0.5, 32.0, 13,
					Color(COL_BALL, 0.28 + minf(float(rally), 12.0) * 0.02))


func _draw_pill(rect: Rect2, accent: Color, selected: bool, hovered: bool) -> void:
	if selected:
		draw_style_box(_make_sb(Color(accent, 0.07), Color(accent, 0.22), 7, 34), rect.grow(5.0))
		draw_style_box(_make_sb(Color(accent, 0.2), accent, 2, 28), rect)
	elif hovered:
		draw_style_box(_make_sb(Color(accent, 0.1), Color(accent, 0.85), 2, 28), rect)
	else:
		draw_style_box(_make_sb(Color(accent, 0.05), Color(accent, 0.3), 2, 28), rect)


func _draw_button(rect: Rect2, label: String, accent: Color, hovered: bool,
		font_size: int = 22, primary: bool = false) -> void:
	if hovered or primary:
		draw_style_box(_make_sb(Color(accent, 0.07), Color(accent, 0.2), 7, 24), rect.grow(5.0))
	var bg := Color(accent, 0.22 if hovered else (0.14 if primary else 0.07))
	var border := Color(accent, 1.0 if (hovered or primary) else 0.5)
	draw_style_box(_make_sb(bg, border, 2, 18), rect)
	_text(label, rect.get_center().x, rect.get_center().y + font_size * 0.35, font_size,
			Color(COL_TEXT, 1.0 if (hovered or primary) else 0.7))


func _draw_menu() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW.x, VIEW.y), Color(COL_BG, 0.55))
	var cx := VIEW.x * 0.5
	var pulse := 0.5 + 0.5 * sin(time * 2.2)
	_text("NEON PONG", cx, 186.0, 112, COL_TEXT, Color(COL_PLAYER, 0.4 + pulse * 0.25), 16)
	draw_line(Vector2(cx - 150.0, 206.0), Vector2(cx + 150.0, 206.0), Color(COL_PLAYER, 0.55), 2.0)
	draw_line(Vector2(cx - 70.0, 206.0), Vector2(cx + 70.0, 206.0), Color(COL_AI, 0.7), 3.0)
	_text("KALAHKAN AI  |  CAPAI %d POIN" % WIN_SCORE, cx, 250.0, 18, Color(COL_TEXT, 0.62))
	_text("PILIH TINGKAT KESULITAN", cx, 300.0, 14, Color(COL_TEXT, 0.42))
	for i in 3:
		var r := _diff_rect(i)
		var accent: Color = DIFF_COLORS[i]
		var sel := i == difficulty
		var hov := r.has_point(mouse_pos)
		_draw_pill(r, accent, sel, hov)
		_text(DIFF_NAMES[i], r.get_center().x, r.get_center().y + 7.0, 20,
				Color(COL_TEXT, 1.0 if sel else (0.8 if hov else 0.5)))
	var sr := _start_rect()
	_draw_button(sr, "MULAI", COL_PLAYER, sr.has_point(mouse_pos), 26, true)
	_text("Mouse / W-S / Panah Atas-Bawah  :  gerakkan paddle", cx, 548.0, 16, Color(COL_TEXT, 0.5))
	_text("Enter / Klik MULAI  :  mulai     A-D atau 1-3  :  kesulitan     M  :  suara",
			cx, 580.0, 14, Color(COL_TEXT, 0.34))


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW.x, VIEW.y), Color(0.01, 0.02, 0.05, 0.72))
	var cx := VIEW.x * 0.5
	_text("PAUSED", cx, 258.0, 76, COL_TEXT, Color(COL_PLAYER, 0.4), 12)
	_text("PERMAINAN DIJEDA", cx, 300.0, 16, Color(COL_TEXT, 0.5))
	var b0 := _over_rect(0)
	var b1 := _over_rect(1)
	_draw_button(b0, "LANJUTKAN", COL_PLAYER, b0.has_point(mouse_pos), 22, true)
	_draw_button(b1, "KE MENU", COL_AI, b1.has_point(mouse_pos), 22, false)
	_text("P / Esc / Enter  :  lanjut     Q  :  menu", cx, 536.0, 15, Color(COL_TEXT, 0.42))


func _draw_game_over_overlay() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW.x, VIEW.y), Color(0.01, 0.02, 0.05, 0.7))
	var cx := VIEW.x * 0.5
	var won := winner == 0
	var col: Color = COL_PLAYER if won else COL_AI
	var pulse := 0.5 + 0.5 * sin(time * 3.0)
	var title := "KAMU MENANG!" if won else "KAMU KALAH!"
	_text(title, cx, 236.0, 88, COL_TEXT, Color(col, 0.35 + pulse * 0.25), 14)
	_text("SKOR AKHIR", cx, 286.0, 15, Color(COL_TEXT, 0.48))
	_text(str(scores[0]), cx - 70.0, 356.0, 64, COL_PLAYER, Color(COL_PLAYER, 0.3), 8)
	_text("-", cx, 350.0, 48, Color(COL_TEXT, 0.5))
	_text(str(scores[1]), cx + 70.0, 356.0, 64, COL_AI, Color(COL_AI, 0.3), 8)
	var b0 := _over_rect(0)
	var b1 := _over_rect(1)
	_draw_button(b0, "MAIN LAGI", COL_PLAYER, b0.has_point(mouse_pos), 22, true)
	_draw_button(b1, "MENU", COL_AI, b1.has_point(mouse_pos), 22, false)
	_text("Enter / R  :  main lagi     Esc  :  menu", cx, 536.0, 15, Color(COL_TEXT, 0.42))
