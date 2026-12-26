extends Node2D

# variables for the whole game
var current_level := 1
var customers_total := 10
var customers_spawned := 0
var customers_finished := 0
var coins := 0
var coin_goal := 20
var level_ended := false
var pending_action := "" # "retry_level", "next_level", or "restart_game"

var orders := [{}, {}, {}]
var wait_times := [0.0, 0.0, 0.0]
var max_wait := 60.0
var respawn_timers := [0.0, 0.0, 0.0]
var respawn_delay := 10.0

var tuna_state := "idle"
var tuna_plates := [false, false, false]
var tuna_lemon := [false, false, false]
var tuna_sauce := [false, false, false]
var tuna_last_click := 0

var egg_state := "idle"
var egg_plates := [false, false, false]
var egg_lemon := [false, false, false]
var egg_sauce := [false, false, false]
var egg_last_click := 0

var milk_filling := false
var milk_bottles := [false, false, false, false]

const ASSET_DIR := "res://assets/"

var bg_texture: Texture2D = null
var counter_texture: Texture2D = null
var bottle_texture: Texture2D = null
var lemon_texture: Texture2D = null
var sauce_texture: Texture2D = null
var dustbin_texture: Texture2D = null
var customer_textures: Array[Texture2D] = []
var food_textures := {
	"tuna": {
		"base": null,
		"lemon": null,
		"sauce": null,
		"both": null,
	},
	"egg": {
		"base": null,
		"lemon": null,
		"sauce": null,
		"both": null,
	},
}
var prep_textures := {
	"prep": null,
	"tuna_1": null,
	"tuna_2": null,
	"egg_1": null,
	"egg_2": null,
	"milk": null,
}

func _load_tex(file_name: String) -> Texture2D:
	var path := ASSET_DIR + file_name
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	push_warning("Missing or invalid texture: " + path)
	return null

func _load_customer_textures(max_index: int) -> void:
	customer_textures.clear()
	for i in range(1, max_index + 1):
		var c_tex := _load_tex("customer" + str(i) + ".png")
		if c_tex != null:
			customer_textures.append(c_tex)

func _load_assets() -> void:
	bg_texture = _load_tex("bg.png")
	counter_texture = _load_tex("counter.png")
	bottle_texture = _load_tex("bottle.png")
	lemon_texture = _load_tex("lemon.png")
	sauce_texture = _load_tex("sauce.png")
	dustbin_texture = _load_tex("dustbin.png")

	_load_customer_textures(4)

	food_textures["tuna"]["base"] = _load_tex("fish.png")
	food_textures["tuna"]["lemon"] = _load_tex("fishlemon.png")
	food_textures["tuna"]["sauce"] = _load_tex("fishsauce.png")
	food_textures["tuna"]["both"] = _load_tex("fishlemonsauce.png")

	food_textures["egg"]["base"] = _load_tex("egg.png")
	food_textures["egg"]["lemon"] = _load_tex("egglemon.png")
	food_textures["egg"]["sauce"] = _load_tex("eggsauce.png")
	food_textures["egg"]["both"] = _load_tex("egglemonsauce.png")

	prep_textures["prep"] = _load_tex("prep.png")
	prep_textures["tuna_1"] = _load_tex("prepfish1.png")
	prep_textures["tuna_2"] = _load_tex("prepfish2.png")
	prep_textures["egg_1"] = _load_tex("prepegg1.png")
	prep_textures["egg_2"] = _load_tex("prepegg2.png")
	prep_textures["milk"] = _load_tex("prepmilk.png")

func _set_children_mouse_ignore(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_children_mouse_ignore(child)

func _connect_item_node(node: Node, food: String, index: int) -> void:
	if node == null:
		return
	_set_children_mouse_ignore(node)
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_STOP
		var cb_input := Callable(self, "_on_item_clicked").bind(food, index)
		if not node.gui_input.is_connected(cb_input):
			node.gui_input.connect(cb_input)
	if node is BaseButton:
		var cb_pressed := Callable(self, "try_serve").bind(food, index)
		if not node.pressed.is_connected(cb_pressed):
			node.pressed.connect(cb_pressed)

func _set_node_texture(target: Node, tex: Texture2D, show_target: bool = true) -> void:
	if target == null:
		return
	if target is TextureRect:
		target.texture = tex
		target.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if show_target:
			target.visible = tex != null
		return
	if target is Sprite2D:
		target.texture = tex
		if show_target:
			target.visible = tex != null
		return

	for child_name in ["Sprite", "Sprite2D", "TextureRect", "Avatar", "Icon"]:
		var child := target.get_node_or_null(child_name)
		if child is TextureRect:
			child.texture = tex
			child.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			child.visible = tex != null
			return
		if child is Sprite2D:
			child.texture = tex
			child.visible = tex != null
			return

func _get_station_node(paths: Array[String]) -> Node:
	for p in paths:
		var node := get_node_or_null(p)
		if node != null:
			return node
	return null

func _apply_station_rect_texture(station_paths: Array[String], state: String, one_tex: Texture2D, two_tex: Texture2D) -> void:
	var station := _get_station_node(station_paths)
	if station == null:
		push_warning("Missing station node: " + ", ".join(station_paths))
		return

	var idle_tex: Texture2D = prep_textures["prep"] if prep_textures["prep"] != null else one_tex
	var chosen_tex: Texture2D = idle_tex
	if state == "burnt":
		chosen_tex = two_tex
	elif state == "cooking" or state == "ready":
		chosen_tex = one_tex

	if station is TextureRect:
		station.texture = chosen_tex
	else:
		_set_node_texture(station, chosen_tex, false)

func _get_dustbin_button() -> BaseButton:
	for path in ["counter/Dustbin", "counter/dustbin", "Dustbin", "dustbin"]:
		var node := get_node_or_null(path)
		if node is BaseButton:
			return node
	return null

func _apply_button_child_rect(btn: Node, child_name: String, tex: Texture2D) -> void:
	if btn == null or tex == null:
		return
	var rect := btn.get_node_or_null(child_name) as TextureRect
	if rect == null:
		for child in btn.get_children():
			if child is TextureRect:
				rect = child
				break
	if rect != null:
		rect.texture = tex
		rect.visible = true
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	else:
		_set_node_texture(btn, tex, false)

func _update_level_visibility() -> void:
	var show_egg := current_level >= 2
	var show_lemon := current_level >= 2
	var show_sauce := true

	var egg_station := _get_station_node(["Eggstation", "eggstation"])
	if egg_station is CanvasItem:
		egg_station.visible = show_egg
	var egg_btn := get_node_or_null("Eggstation/PrepEggButton") as CanvasItem
	if egg_btn != null:
		egg_btn.visible = show_egg
	var egg_lbl := get_node_or_null("Eggstation/EggCountLabel") as CanvasItem
	if egg_lbl != null:
		egg_lbl.visible = show_egg

	for i in range(3):
		var egg_plate := get_node_or_null("counter/eggplate" + str(i + 1)) as CanvasItem
		if egg_plate != null:
			egg_plate.visible = show_egg and egg_plates[i]

	var lemon_btn := get_node_or_null("counter/Lemon") as CanvasItem
	if lemon_btn == null:
		lemon_btn = get_node_or_null("Lemon") as CanvasItem
	if lemon_btn != null:
		lemon_btn.visible = show_lemon

	var sauce_btn := get_node_or_null("counter/Sauce") as CanvasItem
	if sauce_btn == null:
		sauce_btn = get_node_or_null("Sauce") as CanvasItem
	if sauce_btn != null:
		sauce_btn.visible = show_sauce

func _apply_bg_texture() -> void:
	if bg_texture == null:
		return

	var bg_node := _get_station_node(["bg", "Bg", "BG", "Background", "background"])
	if bg_node is TextureRect:
		bg_node.texture = bg_texture
		bg_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_node.stretch_mode = TextureRect.STRETCH_SCALE
		bg_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_children_mouse_ignore(bg_node)
		bg_node.visible = true
		return
	elif bg_node != null:
		if bg_node is CanvasItem:
			bg_node.visible = true
		if bg_node is Control:
			bg_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_set_children_mouse_ignore(bg_node)
		_set_node_texture(bg_node, bg_texture)
		return

	var fallback_bg := get_node_or_null("_AutoBg") as TextureRect
	if fallback_bg == null:
		fallback_bg = TextureRect.new()
		fallback_bg.name = "_AutoBg"
		fallback_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fallback_bg)
		move_child(fallback_bg, 0)

	fallback_bg.texture = bg_texture
	fallback_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fallback_bg.stretch_mode = TextureRect.STRETCH_SCALE
	var vp_size := get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0:
		fallback_bg.position = Vector2.ZERO
		fallback_bg.size = vp_size
	fallback_bg.visible = true

func _apply_static_textures() -> void:
	_apply_bg_texture()

	var counter_node := get_node_or_null("counter")
	if counter_node != null:
		if counter_node is CanvasItem:
			counter_node.visible = true
		if counter_node is Control:
			counter_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if counter_texture != null:
			_set_node_texture(counter_node, counter_texture)

	if bottle_texture != null:
		for i in range(4):
			var bottle := get_node_or_null("counter/bottle" + str(i + 1))
			if bottle != null:
				_set_node_texture(bottle, bottle_texture, false)
				if bottle is CanvasItem:
					bottle.visible = milk_bottles[i]

	var dustbin_btn := _get_dustbin_button()
	if dustbin_btn != null and dustbin_texture != null:
		_apply_button_child_rect(dustbin_btn, "dustbin", dustbin_texture)

	var lemon_btn := get_node_or_null("counter/Lemon")
	if lemon_btn == null:
		lemon_btn = get_node_or_null("Lemon")
	if lemon_btn != null and lemon_texture != null:
		_apply_button_child_rect(lemon_btn, "lemon", lemon_texture)

	var sauce_btn := get_node_or_null("counter/Sauce")
	if sauce_btn == null:
		sauce_btn = get_node_or_null("Sauce")
	if sauce_btn != null and sauce_texture != null:
		_apply_button_child_rect(sauce_btn, "sauce", sauce_texture)

	_update_level_visibility()

func _ready() -> void:
	_load_assets()
	_apply_static_textures()

	var dustbin_btn := _get_dustbin_button()
	if dustbin_btn != null and not dustbin_btn.pressed.is_connected(_on_dustbin_pressed):
		dustbin_btn.pressed.connect(_on_dustbin_pressed)

	for i in range(4):
		var bottle := get_node_or_null("counter/bottle" + str(i + 1))
		if bottle != null:
			_connect_item_node(bottle, "milk", i)
		else:
			push_warning("Missing node: counter/bottle" + str(i + 1))

	for i in range(3):
		var tuna_plate := get_node_or_null("counter/tunaplate" + str(i + 1))
		if tuna_plate != null:
			_connect_item_node(tuna_plate, "tuna", i)
		else:
			push_warning("Missing node: counter/tunaplate" + str(i + 1))

		var egg_plate := get_node_or_null("counter/eggplate" + str(i + 1))
		if egg_plate != null:
			_connect_item_node(egg_plate, "egg", i)
		else:
			push_warning("Missing node: counter/eggplate" + str(i + 1))

	start_level_1()

func _update_prep_visuals() -> void:
	_apply_station_rect_texture(["tunastation", "fishstation"], tuna_state, prep_textures["tuna_1"], prep_textures["tuna_2"])
	_apply_station_rect_texture(["Eggstation", "eggstation"], egg_state, prep_textures["egg_1"], prep_textures["egg_2"])

	var milk_station := _get_station_node(["milkstation", "Milkstation"])
	if milk_station == null:
		push_warning("Missing station node: milkstation, Milkstation")
		return
	if milk_station is CanvasItem:
		milk_station.visible = true
	if prep_textures["milk"] != null:
		if milk_station is TextureRect:
			milk_station.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			milk_station.texture = prep_textures["milk"]
		else:
			_set_node_texture(milk_station, prep_textures["milk"], false)

	_update_level_visibility()

func _stop_all_timers_and_stations() -> void:
	var tuna_timer := get_node_or_null("tunastation/TunaTimer") as Timer
	if tuna_timer != null:
		tuna_timer.stop()
	var egg_timer := get_node_or_null("Eggstation/Eggtimer") as Timer
	if egg_timer != null:
		egg_timer.stop()
	var milk_timer := get_node_or_null("milkstation/MilkTimer") as Timer
	if milk_timer != null:
		milk_timer.stop()

	tuna_state = "idle"
	tuna_plates = [false, false, false]
	tuna_lemon = [false, false, false]
	tuna_sauce = [false, false, false]
	tuna_last_click = 0

	egg_state = "idle"
	egg_plates = [false, false, false]
	egg_lemon = [false, false, false]
	egg_sauce = [false, false, false]
	egg_last_click = 0

	milk_filling = false
	milk_bottles = [false, false, false, false]

	var tuna_btn := get_node_or_null("tunastation/PrepTunaButton") as Button
	if tuna_btn != null:
		tuna_btn.text = "Tuna prep:"
	var egg_btn := get_node_or_null("Eggstation/PrepEggButton") as Button
	if egg_btn != null:
		egg_btn.text = "Egg prep:"
	var milk_btn := get_node_or_null("milkstation/PrepMilkButton") as Button
	if milk_btn != null:
		milk_btn.text = "Milk prep:"

	_update_prep_visuals()
	_update_food_ui("tuna")
	_update_toppings_ui("tuna")
	_update_food_ui("egg")
	_update_toppings_ui("egg")
	_update_milk_ui()

func _style_action_button(btn: Button) -> void:
	btn.size = Vector2(240, 64)
	var vp_size := get_viewport_rect().size
	if vp_size.x > 0.0 and vp_size.y > 0.0:
		btn.position = (vp_size - btn.size) * 0.5

	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)

	var normal_box := StyleBoxFlat.new()
	normal_box.bg_color = Color("2e7d32")
	normal_box.border_color = Color("a5d6a7")
	normal_box.set_border_width_all(2)
	normal_box.set_corner_radius_all(14)
	normal_box.content_margin_left = 18
	normal_box.content_margin_right = 18
	normal_box.content_margin_top = 10
	normal_box.content_margin_bottom = 10

	var hover_box := normal_box.duplicate() as StyleBoxFlat
	hover_box.bg_color = Color("388e3c")
	hover_box.border_color = Color.WHITE

	var pressed_box := normal_box.duplicate() as StyleBoxFlat
	pressed_box.bg_color = Color("1b5e20")
	pressed_box.border_color = Color("c8e6c9")

	btn.add_theme_stylebox_override("normal", normal_box)
	btn.add_theme_stylebox_override("hover", hover_box)
	btn.add_theme_stylebox_override("pressed", pressed_box)
	btn.add_theme_stylebox_override("focus", hover_box)

func _get_or_create_action_button() -> Button:
	var btn := get_node_or_null("ActionButton") as Button
	if btn == null:
		btn = Button.new()
		btn.name = "ActionButton"
		btn.text = "Next Level"
		add_child(btn)
	_style_action_button(btn)
	if not btn.pressed.is_connected(_on_action_button_pressed):
		btn.pressed.connect(_on_action_button_pressed)
	return btn

func _show_action_button(label_text: String, action_name: String) -> void:
	pending_action = action_name
	var btn := _get_or_create_action_button()
	btn.text = label_text
	_style_action_button(btn)
	btn.visible = true

func _hide_action_button() -> void:
	pending_action = ""
	var btn := get_node_or_null("ActionButton") as Button
	if btn != null:
		btn.visible = false

func _on_action_button_pressed() -> void:
	var action := pending_action
	_hide_action_button()
	if action == "retry_level":
		if current_level == 4:
			start_level_4()
		elif current_level == 3:
			start_level_3()
		elif current_level == 2:
			start_level_2()
		else:
			start_level_1()
	elif action == "next_level":
		if current_level == 1:
			start_level_2()
		elif current_level == 2:
			start_level_3()
		elif current_level == 3:
			start_level_4()
	elif action == "restart_game":
		start_level_1()

func _setup_level(level_num: int, total_customers: int, goal_coins: int, wait_limit: float, max_customer_sprite: int) -> void:
	current_level = level_num
	customers_total = total_customers
	customers_spawned = 0
	customers_finished = 0
	coins = 0
	coin_goal = goal_coins
	max_wait = wait_limit
	level_ended = false
	orders = [{}, {}, {}]
	wait_times = [0.0, 0.0, 0.0]
	respawn_timers = [0.0, 0.0, 0.0]

	_load_customer_textures(max_customer_sprite)
	_set_win_label("", false)
	_hide_action_button()
	_stop_all_timers_and_stations()
	_apply_static_textures()

	for seat in range(3):
		spawn_customer(seat)
	update_hud()

func start_level_1() -> void:
	# 10 customers, 20 coins goal, 4 customer sprites (tuna / tunasauce + milk only)
	_setup_level(1, 10, 20, 60.0, 4)

func _process(delta: float) -> void:
	if level_ended:
		return

	for seat in range(3):
		if orders[seat].is_empty():
			if respawn_timers[seat] > 0.0:
				respawn_timers[seat] -= delta
				if respawn_timers[seat] <= 0.0:
					spawn_customer(seat)
			elif customers_spawned < customers_total:
				respawn_timers[seat] = respawn_delay
			continue

		wait_times[seat] += delta
		var time_left := int(max(0.0, ceil(max_wait - wait_times[seat])))
		update_customer_label(seat, time_left)

		if wait_times[seat] >= max_wait:
			orders[seat] = {}
			customers_finished += 1
			print("Customer timed out -> Finished:", customers_finished, "/", customers_total, " | Coins:", coins)
			check_level_1_end_or_spawn(seat)

func spawn_customer(seat: int) -> void:
	if level_ended:
		return
	var customer_node := get_node_or_null("Customer" + str(seat + 1))
	if customers_spawned >= customers_total:
		orders[seat] = {}
		respawn_timers[seat] = 0.0
		if customer_node != null:
			customer_node.visible = false
		return

	customers_spawned += 1
	orders[seat] = generate_random_order()
	wait_times[seat] = 0.0
	respawn_timers[seat] = 0.0
	if customer_node != null:
		if not customer_textures.is_empty():
			var sprite_idx := (customers_spawned - 1) % customer_textures.size()
			_set_node_texture(customer_node, customer_textures[sprite_idx])
		customer_node.visible = true
	update_customer_label(seat, int(max_wait))

func format_order_text(order: Dictionary) -> String:
	var parts: Array[String] = []
	var foods: Array = order.get("foods", [])
	var has_lemon: bool = order.get("lemon", false)
	var has_sauce: bool = order.get("sauce", false)

	for f in foods:
		var item_name := str(f).to_lower()
		if item_name == "tuna":
			if has_lemon:
				item_name += "lemon"
			if has_sauce:
				item_name += "sauce"
		elif item_name == "egg" and current_level >= 3:
			if has_lemon:
				item_name += "lemon"
			if has_sauce:
				item_name += "sauce"
		parts.append(item_name)

	return "+".join(parts)

func update_customer_label(seat: int, time_left: int) -> void:
	var label := get_node_or_null("Customer" + str(seat + 1) + "/Orderlabel") as Label
	if label == null:
		return
	var order: Dictionary = orders[seat]
	if order.is_empty():
		label.text = ""
		return
	label.text = format_order_text(order) + "\n" + str(time_left) + "s"

func _set_coin_label(text: String) -> void:
	var coin_label := get_node_or_null("CoinLabel") as Label
	if coin_label != null:
		coin_label.visible = true
		coin_label.text = text

func _set_win_label(text: String, show_label: bool = true) -> void:
	var win_label := get_node_or_null("WinLabel") as Label
	if win_label != null:
		win_label.text = text
		win_label.visible = show_label

func check_level_1_end_or_spawn(seat: int) -> void:
	var customer_node := get_node_or_null("Customer" + str(seat + 1))
	if customer_node != null:
		customer_node.visible = false
	update_hud()

	if customers_finished >= customers_total:
		level_ended = true
		_stop_all_timers_and_stations()
		for i in range(3):
			var c_node := get_node_or_null("Customer" + str(i + 1))
			if c_node != null:
				c_node.visible = false
			var lbl := get_node_or_null("Customer" + str(i + 1) + "/Orderlabel") as Label
			if lbl != null:
				lbl.text = ""

		if coins >= coin_goal:
			if current_level < 4:
				_set_win_label("Hurriyee!! Level " + str(current_level) + " Complete (" + str(coins) + "/" + str(coin_goal) + ")", true)
				_show_action_button("Next Level", "next_level")
			else:
				_set_win_label("Hurriyee!! Final Level Complete (" + str(coins) + "/" + str(coin_goal) + ")", true)
				_show_action_button("Play Again", "restart_game")
		else:
			_set_win_label("Not enough coins (" + str(coins) + "/" + str(coin_goal) + ") :(", true)
			_show_action_button("Retry Level " + str(current_level), "retry_level")
		return

	if customers_spawned < customers_total:
		respawn_timers[seat] = respawn_delay

func update_hud() -> void:
	var left: int = maxi(0, customers_total - customers_finished)
	_set_coin_label("Lvl " + str(current_level) + " | Coins: " + str(coins) + "/" + str(coin_goal) + " | Left: " + str(left))

func _on_prep_tuna_button_pressed() -> void:
	_handle_food_click("tuna")

func _on_prep_egg_button_pressed() -> void:
	if current_level == 1:
		return
	_handle_food_click("egg")

func _handle_food_click(food: String) -> void:
	if level_ended:
		return

	var state := tuna_state if food == "tuna" else egg_state
	var plates := tuna_plates if food == "tuna" else egg_plates
	var button := get_node_or_null("tunastation/PrepTunaButton") as Button if food == "tuna" else get_node_or_null("Eggstation/PrepEggButton") as Button
	var timer := get_node_or_null("tunastation/TunaTimer") as Timer if food == "tuna" else get_node_or_null("Eggstation/Eggtimer") as Timer

	if state == "idle":
		if not plates.has(false):
			return
		_set_state(food, "cooking")
		if button != null:
			button.text = "Cooking..."
		if timer != null:
			timer.start(3.0)
	elif state == "ready":
		var slot := plates.find(false)
		if slot != -1:
			plates[slot] = true
			_update_food_ui(food)
			_update_toppings_ui(food)
		if timer != null:
			timer.stop()
		_set_state(food, "idle")
		if button != null:
			button.text = "Tuna prep:" if food == "tuna" else "Egg prep:"
	elif state == "burnt":
		var now := Time.get_ticks_msec()
		var last_click := tuna_last_click if food == "tuna" else egg_last_click
		if now - last_click < 400:
			_set_state(food, "idle")
			if button != null:
				button.text = "Tuna prep:" if food == "tuna" else "Egg prep:"
		_set_last_click(food, now)

	_update_prep_visuals()

func _on_tunatimer_timeout() -> void:
	_handle_timer("tuna")

func _on_eggtimer_timeout() -> void:
	_handle_timer("egg")

func _handle_timer(food: String) -> void:
	if level_ended:
		return

	var state := tuna_state if food == "tuna" else egg_state
	var button := get_node_or_null("tunastation/PrepTunaButton") as Button if food == "tuna" else get_node_or_null("Eggstation/PrepEggButton") as Button
	var timer := get_node_or_null("tunastation/TunaTimer") as Timer if food == "tuna" else get_node_or_null("Eggstation/Eggtimer") as Timer

	if state == "cooking":
		_set_state(food, "ready")
		if button != null:
			button.text = "READY!"
		if timer != null:
			timer.start(4.0)
	elif state == "ready":
		_set_state(food, "burnt")
		coins -= 1
		update_hud()
		if button != null:
			button.text = "BURNT! (2x)"

	_update_prep_visuals()

func _set_state(food: String, new_state: String) -> void:
	if food == "tuna":
		tuna_state = new_state
	else:
		egg_state = new_state

func _set_last_click(food: String, time_ms: int) -> void:
	if food == "tuna":
		tuna_last_click = time_ms
	else:
		egg_last_click = time_ms

func _plate_texture_for_slot(food: String, has_lemon: bool, has_sauce: bool) -> Texture2D:
	var f_dict: Dictionary = food_textures.get(food, {})
	if has_lemon and has_sauce and f_dict.get("both") != null:
		return f_dict["both"]
	if has_lemon and f_dict.get("lemon") != null:
		return f_dict["lemon"]
	if has_sauce and f_dict.get("sauce") != null:
		return f_dict["sauce"]
	return f_dict.get("base")

func _update_food_ui(food: String) -> void:
	var prefix := "tunaplate" if food == "tuna" else "eggplate"
	var plates := tuna_plates if food == "tuna" else egg_plates
	var lemons := tuna_lemon if food == "tuna" else egg_lemon
	var sauces := tuna_sauce if food == "tuna" else egg_sauce

	for i in range(3):
		var p := get_node_or_null("counter/" + prefix + str(i + 1)) as CanvasItem
		if p != null:
			if food == "egg" and current_level == 1:
				p.visible = false
			else:
				p.visible = plates[i]
			if plates[i]:
				_set_node_texture(p, _plate_texture_for_slot(food, lemons[i], sauces[i]))

	var lbl_path := "tunastation/TunaCountLabel" if food == "tuna" else "Eggstation/EggCountLabel"
	var lbl := get_node_or_null(lbl_path) as Label
	if lbl != null:
		var title := "Tuna: " if food == "tuna" else "Egg: "
		lbl.text = title + str(plates.count(true)) + "/3"

func _on_prep_milk_button_pressed() -> void:
	if level_ended or milk_filling:
		return
	if milk_bottles.find(false) == -1:
		return
	milk_filling = true
	_update_prep_visuals()
	var btn := get_node_or_null("milkstation/PrepMilkButton") as Button
	if btn != null:
		btn.text = "Pouring..."
	var tmr := get_node_or_null("milkstation/MilkTimer") as Timer
	if tmr != null:
		tmr.start(2.0)

func _on_milktimer_timeout() -> void:
	if level_ended:
		return
	milk_filling = false
	_update_prep_visuals()
	var btn := get_node_or_null("milkstation/PrepMilkButton") as Button
	if btn != null:
		btn.text = "Milk prep:"
	var slot := milk_bottles.find(false)
	if slot != -1:
		milk_bottles[slot] = true
		_update_milk_ui()

func _update_milk_ui() -> void:
	for i in range(4):
		var b := get_node_or_null("counter/bottle" + str(i + 1)) as CanvasItem
		if b != null:
			b.visible = milk_bottles[i]
			if milk_bottles[i] and bottle_texture != null:
				_set_node_texture(b, bottle_texture, false)
	var lbl := get_node_or_null("milkstation/MilkCountLabel") as Label
	if lbl != null:
		lbl.text = "Milk: " + str(milk_bottles.count(true)) + "/4"

func _on_dustbin_pressed() -> void:
	if level_ended:
		return

	for i in range(2, -1, -1):
		if tuna_plates[i]:
			tuna_plates[i] = false
			tuna_lemon[i] = false
			tuna_sauce[i] = false
			_update_food_ui("tuna")
			_update_toppings_ui("tuna")
			coins -= 1
			update_hud()
			return
	for i in range(2, -1, -1):
		if egg_plates[i]:
			egg_plates[i] = false
			egg_lemon[i] = false
			egg_sauce[i] = false
			_update_food_ui("egg")
			_update_toppings_ui("egg")
			coins -= 1
			update_hud()
			return
	for i in range(3, -1, -1):
		if milk_bottles[i]:
			milk_bottles[i] = false
			_update_milk_ui()
			coins -= 1
			update_hud()
			return

func _on_lemon_pressed() -> void:
	if current_level == 1:
		return
	_add_topping("lemon")

func _on_sauce_pressed() -> void:
	_add_topping("sauce")

func _add_topping(topping: String) -> void:
	if level_ended:
		return
	if topping == "lemon" and current_level == 1:
		return

	for i in range(3):
		if tuna_plates[i]:
			if topping == "lemon" and not tuna_lemon[i]:
				tuna_lemon[i] = true
				_update_food_ui("tuna")
				_update_toppings_ui("tuna")
				return
			if topping == "sauce" and not tuna_sauce[i]:
				tuna_sauce[i] = true
				_update_food_ui("tuna")
				_update_toppings_ui("tuna")
				return

	if current_level == 2:
		return

	for i in range(3):
		if egg_plates[i]:
			if topping == "lemon" and not egg_lemon[i]:
				egg_lemon[i] = true
				_update_food_ui("egg")
				_update_toppings_ui("egg")
				return
			if topping == "sauce" and not egg_sauce[i]:
				egg_sauce[i] = true
				_update_food_ui("egg")
				_update_toppings_ui("egg")
				return

func _apply_lemon_child_texture(plate: Node, show_lemon: bool) -> void:
	if plate == null:
		return
	var lemon_parent := plate.get_node_or_null("Lemon")
	if lemon_parent == null:
		return

	var lemon_rect: TextureRect = null
	if lemon_parent is TextureRect:
		lemon_rect = lemon_parent
	else:
		lemon_rect = lemon_parent.get_node_or_null("lemon") as TextureRect
		if lemon_rect == null:
			lemon_rect = lemon_parent.get_node_or_null("TextureRect") as TextureRect
		if lemon_rect == null:
			for child in lemon_parent.get_children():
				if child is TextureRect:
					lemon_rect = child
					break

	if lemon_rect != null:
		if lemon_texture != null:
			lemon_rect.texture = lemon_texture
		lemon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lemon_rect.visible = show_lemon and lemon_texture != null
		if lemon_parent is CanvasItem and lemon_parent != lemon_rect:
			lemon_parent.visible = show_lemon
	elif lemon_parent is CanvasItem:
		lemon_parent.visible = show_lemon

func _update_toppings_ui(food: String) -> void:
	var prefix := "tunaplate" if food == "tuna" else "eggplate"
	var plates := tuna_plates if food == "tuna" else egg_plates
	var lemons := tuna_lemon if food == "tuna" else egg_lemon
	var sauces := tuna_sauce if food == "tuna" else egg_sauce

	for i in range(3):
		var plate := get_node_or_null("counter/" + prefix + str(i + 1))
		if plate == null:
			continue

		var f_dict: Dictionary = food_textures.get(food, {})
		var has_l: bool = plates[i] and lemons[i]
		var has_s: bool = plates[i] and sauces[i]
		var uses_combined_tex := (
			(has_l and has_s and f_dict.get("both") != null)
			or (has_l and not has_s and f_dict.get("lemon") != null)
			or (has_s and not has_l and f_dict.get("sauce") != null)
		)

		_apply_lemon_child_texture(plate, has_l and not uses_combined_tex)

		var sauce_node := plate.get_node_or_null("Sauce") as CanvasItem
		if sauce_node != null:
			sauce_node.visible = false

func _on_item_clicked(event: InputEvent, food: String, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		try_serve(food, index)

func _complete_order_for_seat(seat: int) -> void:
	give_coins(wait_times[seat])
	orders[seat] = {}
	customers_finished += 1
	print("Customer served -> Finished:", customers_finished, "/", customers_total, " | Coins:", coins)
	check_level_1_end_or_spawn(seat)

func try_serve(food: String, index: int) -> void:
	if level_ended:
		return

	print("Clicked item:", food, index)
	var served := false
	for seat in range(3):
		var order: Dictionary = orders[seat]
		if order.is_empty():
			continue

		var needed_foods: Array = order.get("foods", [])
		if not needed_foods.has(food):
			continue

		if food == "milk":
			if milk_bottles[index]:
				milk_bottles[index] = false
				_update_milk_ui()
				needed_foods.erase("milk")
				served = true
				if needed_foods.is_empty():
					_complete_order_for_seat(seat)
				else:
					var time_left := int(max(0.0, ceil(max_wait - wait_times[seat])))
					update_customer_label(seat, time_left)
				return
		else:
			var plates: Array = tuna_plates if food == "tuna" else egg_plates
			var lemons: Array = tuna_lemon if food == "tuna" else egg_lemon
			var sauces: Array = tuna_sauce if food == "tuna" else egg_sauce
			var wants_lemon: bool = order.get("lemon", false) if food == "tuna" or current_level >= 3 else false
			var wants_sauce: bool = order.get("sauce", false) if food == "tuna" or current_level >= 3 else false

			if not plates[index]:
				continue

			var exact_toppings: bool = (lemons[index] == wants_lemon) and (sauces[index] == wants_sauce)
			if not exact_toppings:
				print("Toppings mismatch on", food, index, "| plate lemon/sauce:", lemons[index], sauces[index], "| order lemon/sauce:", wants_lemon, wants_sauce)
				continue

			plates[index] = false
			lemons[index] = false
			sauces[index] = false
			_update_food_ui(food)
			_update_toppings_ui(food)
			needed_foods.erase(food)
			served = true
			if not needed_foods.has("tuna") and not needed_foods.has("egg"):
				order["lemon"] = false
				order["sauce"] = false
			if needed_foods.is_empty():
				_complete_order_for_seat(seat)
			else:
				var time_left := int(max(0.0, ceil(max_wait - wait_times[seat])))
				update_customer_label(seat, time_left)
			return

	if not served:
		print("Could not serve", food, index, "| active orders:", orders)

func give_coins(waited: float) -> void:
	if waited < 30.0:
		coins += 3
	elif waited < 45.0:
		coins += 2
	elif waited <= 60.0:
		coins += 1
	update_hud()

func generate_random_order() -> Dictionary:
	var pool: Array[String] = []
	var picked_foods: Array[String] = []

	if current_level == 1:
		# Level 1: plain tuna, tunasauce, or milk (or tuna/tunasauce + milk)
		if [true, false].pick_random():
			picked_foods.append("tuna")
		if [true, false].pick_random():
			picked_foods.append("milk")
		if picked_foods.is_empty():
			picked_foods.append("tuna")

		var has_tuna := picked_foods.has("tuna")
		return {
			"foods": picked_foods,
			"lemon": false,
			"sauce": has_tuna and [true, false].pick_random(),
		}

	pool = ["milk", "tuna", "egg"]
	pool.shuffle()
	var choices := [1, 2, 3]
	var count: int = choices.pick_random()
	for i in range(count):
		picked_foods.append(pool[i])

	var has_plate_food := picked_foods.has("tuna") or picked_foods.has("egg")
	var allow_toppings_on_egg := current_level >= 3
	var has_toppable_food := picked_foods.has("tuna") or (allow_toppings_on_egg and picked_foods.has("egg"))

	return {
		"foods": picked_foods,
		"lemon": has_plate_food and has_toppable_food and [true, false].pick_random(),
		"sauce": has_plate_food and has_toppable_food and [true, false].pick_random(),
	}

# level 2: fish with lemon/sauce/both + normal egg + milk + up to 5 customers
func start_level_2() -> void:
	_setup_level(2, 15, 35, 45.0, 5)

# level 3: sauce, lemon, and both for egg too + milk
func start_level_3() -> void:
	_setup_level(3, 18, 45, 40.0, 6)

# level 4: everything with 60 coins target, 35s serve timer, and all customer sprites
func start_level_4() -> void:
	_setup_level(4, 20, 60, 35.0, 7)
