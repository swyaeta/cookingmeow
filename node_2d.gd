extends Node2D

# This is the first level and coin tracks
var current_level := 1
var customers_total := 10
var customers_spawned := 0
var customers_finished := 0
var coins := 0
var coin_goal := 20
var level_ended := false
var pending_action := ""

# there are total 3 customer seats
var orders := [{}, {}, {}]
var wait_times := [0.0, 0.0, 0.0]
var max_wait := 60.0
var respawn_timers := [0.0, 0.0, 0.0]
var respawn_delay := 8.0 # this written to make the new customer faster and sloer

# this is station for tuna which has 3 serving possible at a time
var tuna_state := "idle"
var tuna_plates := [false, false, false]
var tuna_lemon := [false, false, false]
var tuna_sauce := [false, false, false]
var tuna_last_click := 0

# this is for the egg station which has 3 serving psossible
var egg_state := "idle"
var egg_plates := [false, false, false]
var egg_lemon := [false, false, false]
var egg_sauce := [false, false, false]
var egg_last_click := 0

# this is for the milk stationa which has 4 serving 
var milk_filling := false
var milk_bottles := [false, false, false, false]

# this is for the sprites inside texturereact
const ASSET_DIR := "res://assets/"
var bg_texture: Texture2D = null
var counter_texture: Texture2D = null
var bottle_texture: Texture2D = null
var lemon_texture: Texture2D = null
var sauce_texture: Texture2D = null
var dustbin_texture: Texture2D = null
var customer_textures: Array[Texture2D] = []
var prep_textures := {}
var food_textures := {}

func load_tex(file_name: String) -> Texture2D:
	var path := ASSET_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path)
	return tex if tex is Texture2D else null

func load_customer_textures(max_count: int) -> void:
	customer_textures.clear()
	for i in range(1, max_count + 1):
		var tex := load_tex("customer" + str(i) + ".png")
		if tex != null:
			customer_textures.append(tex)

func load_all_textures() -> void:
	bg_texture = load_tex("bg.png")
	counter_texture = load_tex("counter.png")
	bottle_texture = load_tex("bottle.png")
	lemon_texture = load_tex("lemon.png")
	sauce_texture = load_tex("sauce.png")
	dustbin_texture = load_tex("dustbin.png")
	load_customer_textures(4)

	prep_textures = {
		"prep": load_tex("prep.png"),
		"tuna_1": load_tex("prepfish1.png"),
		"tuna_2": load_tex("prepfish2.png"),
		"egg_1": load_tex("prepegg1.png"),
		"egg_2": load_tex("prepegg2.png"),
		"milk": load_tex("prepmilk.png"),
	}
	food_textures = {
		"tuna": {
			"base": load_tex("fish.png"),
			"lemon": load_tex("fishlemon.png"),
			"sauce": load_tex("fishsauce.png"),
			"both": load_tex("fishlemonsauce.png"),
		},
		"egg": {
			"base": load_tex("egg.png"),
			"lemon": load_tex("egglemon.png"),
			"sauce": load_tex("eggsauce.png"),
			"both": load_tex("egglemonsauce.png"),
		},
	}

#this stops the child images from blovking clicks on plates or bottles
func ignore_child_clicks(node: Node) -> void:
	for child in node.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ignore_child_clicks(child)

func setup_counter_item(node: Node, food: String, index: int) -> void:
	if node == null:
		return
	ignore_child_clicks(node)
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_STOP
		var click_cb := Callable(self, "_on_item_clicked").bind(food, index)
		if not node.gui_input.is_connected(click_cb):
			node.gui_input.connect(click_cb)
	if node is BaseButton:
		var press_cb := Callable(self, "try_serve").bind(food, index)
		if not node.pressed.is_connected(press_cb):
			node.pressed.connect(press_cb)

func apply_texture(target: Node, tex: Texture2D, auto_hide: bool = true) -> void:
	if target == null:
		return
	if target is TextureRect:
		target.texture = tex
		target.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if auto_hide:
			target.visible = tex != null
		return

	var rect := target.get_node_or_null("TextureRect") as TextureRect
	if rect != null:
		rect.texture = tex
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if auto_hide:
			rect.visible = tex != null

func apply_button_image(btn: Node, child_name: String, tex: Texture2D) -> void:
	if btn == null or tex == null:
		return
	var rect := btn.get_node_or_null(child_name) as TextureRect
	if rect != null:
		rect.texture = tex
		rect.visible = true
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	else:
		apply_texture(btn, tex, false)

func update_station_image(node_path: String, state: String, ready_tex: Texture2D, burnt_tex: Texture2D) -> void:
	var station := get_node_or_null(node_path)
	if station == null:
		return
	var tex: Texture2D = prep_textures.get("prep")
	if tex == null:
		tex = ready_tex
	if state == "cooking" or state == "ready":
		tex = ready_tex
	elif state == "burnt":
		tex = burnt_tex
	if station is TextureRect:
		station.texture = tex
	else:
		apply_texture(station, tex, false)

# this unlocks the station and food addtion on the basis of the level
func update_level_visibility() -> void:
	var show_egg := current_level >= 2 # Egg starts in Level 2
	var show_lemon := current_level >= 2 # Lemon starts in Level 2

	for path in ["Eggstation", "Eggstation/PrepEggButton", "Eggstation/EggCountLabel"]:
		var n := get_node_or_null(path) as CanvasItem
		if n != null:
			n.visible = show_egg

	for i in range(3):
		var plate := get_node_or_null("counter/eggplate" + str(i + 1)) as CanvasItem
		if plate != null:
			plate.visible = show_egg and egg_plates[i]

	var lemon_btn := get_node_or_null("counter/Lemon") as CanvasItem
	if lemon_btn != null:
		lemon_btn.visible = show_lemon

	var sauce_btn := get_node_or_null("counter/Sauce") as CanvasItem
	if sauce_btn != null:
		sauce_btn.visible = true

# Sets up background, counter, bottles, dustbin, and topping buttons
func apply_static_images() -> void:
	var bg := get_node_or_null("bg")
	if bg != null and bg_texture != null:
		if bg is TextureRect:
			bg.texture = bg_texture
			bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			bg.stretch_mode = TextureRect.STRETCH_SCALE
			bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ignore_child_clicks(bg)
			bg.visible = true
		else:
			apply_texture(bg, bg_texture)

	var counter := get_node_or_null("counter")
	if counter != null:
		if counter is CanvasItem:
			counter.visible = true
		if counter is Control:
			counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if counter_texture != null:
			apply_texture(counter, counter_texture)

	if bottle_texture != null:
		for i in range(4):
			var bottle := get_node_or_null("counter/bottle" + str(i + 1))
			if bottle != null:
				apply_texture(bottle, bottle_texture, false)
				if bottle is CanvasItem:
					bottle.visible = milk_bottles[i]

	var dustbin := get_node_or_null("counter/Dustbin")
	if dustbin != null and dustbin_texture != null:
		apply_button_image(dustbin, "dustbin", dustbin_texture)

	var lemon_btn := get_node_or_null("counter/Lemon")
	if lemon_btn != null and lemon_texture != null:
		apply_button_image(lemon_btn, "lemon", lemon_texture)

	var sauce_btn := get_node_or_null("counter/Sauce")
	if sauce_btn != null and sauce_texture != null:
		apply_button_image(sauce_btn, "sauce", sauce_texture)

	update_level_visibility()

func configure_station_timers() -> void:
	for path in ["tunastation/TunaTimer", "Eggstation/Eggtimer", "milkstation/MilkTimer"]:
		var tmr := get_node_or_null(path) as Timer
		if tmr != null:
			tmr.one_shot = true
			tmr.autostart = false
			tmr.stop()

func _ready() -> void:
	configure_station_timers()
	setup_sound_players()
	load_all_textures()
	apply_static_images()

	var dustbin := get_node_or_null("counter/Dustbin") as BaseButton
	if dustbin != null and not dustbin.pressed.is_connected(_on_dustbin_pressed):
		dustbin.pressed.connect(_on_dustbin_pressed)

	for i in range(4):
		setup_counter_item(get_node_or_null("counter/bottle" + str(i + 1)), "milk", i)
	for i in range(3):
		setup_counter_item(get_node_or_null("counter/tunaplate" + str(i + 1)), "tuna", i)
		setup_counter_item(get_node_or_null("counter/eggplate" + str(i + 1)), "egg", i)

	start_level(1)

func update_prep_visuals() -> void:
	update_station_image("tunastation", tuna_state, prep_textures.get("tuna_1"), prep_textures.get("tuna_2"))
	update_station_image("Eggstation", egg_state, prep_textures.get("egg_1"), prep_textures.get("egg_2"))

	var milk_station := get_node_or_null("milkstation")
	if milk_station != null:
		if milk_station is CanvasItem:
			milk_station.visible = true
		var milk_tex: Texture2D = prep_textures.get("milk")
		if milk_tex != null:
			if milk_station is TextureRect:
				milk_station.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				milk_station.texture = milk_tex
			else:
				apply_texture(milk_station, milk_tex, false)

	update_level_visibility()

func reset_stations() -> void:
	for path in ["tunastation/TunaTimer", "Eggstation/Eggtimer", "milkstation/MilkTimer"]:
		var tmr := get_node_or_null(path) as Timer
		if tmr != null:
			tmr.one_shot = true
			tmr.stop()

	stop_cooking_sound(true)
	stop_cooking_sound(false)
	stop_milk_sound()
	stop_timer_sound()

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

	var b1 := get_node_or_null("tunastation/PrepTunaButton") as Button
	if b1 != null: b1.text = "Tuna prep:"
	var b2 := get_node_or_null("Eggstation/PrepEggButton") as Button
	if b2 != null: b2.text = "Egg prep:"
	var b3 := get_node_or_null("milkstation/PrepMilkButton") as Button
	if b3 != null: b3.text = "Milk prep:"

	update_prep_visuals()
	update_food_ui("tuna")
	update_toppings_ui("tuna")
	update_food_ui("egg")
	update_toppings_ui("egg")
	update_milk_ui()


# this for the button size, font size, or colors 
# i havent quite worked on this part so you can chnage in ur version if ur gonna locally open it and remake it 
func get_action_button() -> Button:
	var btn := get_node_or_null("ActionButton") as Button
	if btn == null:
		btn = Button.new()
		btn.name = "ActionButton"
		add_child(btn)
		btn.pressed.connect(_on_action_button_pressed)

	btn.size = Vector2(240, 64)
	var vp := get_viewport_rect().size
	if vp.x > 0.0 and vp.y > 0.0:
		btn.position = (vp - btn.size) * 0.5

	btn.add_theme_font_size_override("font_size", 24)
	for col_name in ["font_color", "font_hover_color", "font_pressed_color"]:
		btn.add_theme_color_override(col_name, Color.WHITE)

	var box := StyleBoxFlat.new()
	box.bg_color = Color("2e7d32")
	box.border_color = Color("a5d6a7")
	box.set_border_width_all(7)
	box.set_corner_radius_all(14)
	for margin in ["content_margin_left", "content_margin_right"]:
		box.set(margin, 18)
	for margin in ["content_margin_top", "content_margin_bottom"]:
		box.set(margin, 10)

	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = Color("388e3c")
	hover.border_color = Color.WHITE

	var pressed := box.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("1b5e20")

	btn.add_theme_stylebox_override("normal", box)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	return btn

func show_action_button(text: String, action: String) -> void:
	pending_action = action
	var btn := get_action_button()
	btn.text = text
	btn.visible = true

func hide_action_button() -> void:
	pending_action = ""
	var btn := get_node_or_null("ActionButton") as Button
	if btn != null:
		btn.visible = false

func _on_action_button_pressed() -> void:
	var action := pending_action
	hide_action_button()
	if action == "retry_level":
		start_level(current_level)
	elif action == "next_level":
		start_level(mini(current_level + 1, 4))
	elif action == "restart_game":
		start_level(1)

func setup_level(lvl: int, total: int, goal: int, wait: float, sprite_count: int) -> void:
	current_level = lvl
	customers_total = total
	customers_spawned = 0
	customers_finished = 0
	coins = 0
	coin_goal = goal
	max_wait = wait
	level_ended = false
	orders = [{}, {}, {}]
	wait_times = [0.0, 0.0, 0.0]
	respawn_timers = [0.0, 0.0, 0.0]

	load_customer_textures(sprite_count)
	var win_lbl := get_node_or_null("WinLabel") as Label
	if win_lbl != null:
		win_lbl.text = ""
		win_lbl.visible = false

	hide_action_button()
	reset_stations()
	apply_static_images()

	for seat in range(3):
		spawn_customer(seat)
	update_hud()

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
			check_level_1_end_or_spawn(seat)

func spawn_customer(seat: int) -> void:
	if level_ended:
		return
	var node := get_node_or_null("Customer" + str(seat + 1))
	if customers_spawned >= customers_total:
		orders[seat] = {}
		respawn_timers[seat] = 0.0
		if node != null:
			node.visible = false
		return

	customers_spawned += 1
	orders[seat] = generate_random_order()
	wait_times[seat] = 0.0
	respawn_timers[seat] = 0.0

	if node != null:
		if not customer_textures.is_empty():
			var idx := (customers_spawned - 1) % customer_textures.size()
			apply_texture(node, customer_textures[idx])
		node.visible = true

	update_customer_label(seat, int(max_wait))

# this is shows the order name appear in the screen
func format_order_text(order: Dictionary) -> String:
	var parts: Array[String] = []
	var foods: Array = order.get("foods", [])
	var has_lemon: bool = order.get("lemon", false)
	var has_sauce: bool = order.get("sauce", false)

	for f in foods:
		var food_name := str(f).to_lower()
		if food_name == "tuna" or (food_name == "egg" and current_level >= 3):
			if has_lemon: food_name += "lemon"
			if has_sauce: food_name += "sauce"
		parts.append(food_name)

	return "+".join(parts)

func update_customer_label(seat: int, time_left: int) -> void:
	var lbl := get_node_or_null("Customer" + str(seat + 1) + "/Orderlabel") as Label
	if lbl != null:
		lbl.text = "" if orders[seat].is_empty() else format_order_text(orders[seat]) + "\n" + str(time_left) + "s"

func check_level_1_end_or_spawn(seat: int) -> void:
	var node := get_node_or_null("Customer" + str(seat + 1))
	if node != null:
		node.visible = false
	update_hud()

	if customers_finished >= customers_total:
		level_ended = true
		reset_stations()
		for i in range(3):
			var c := get_node_or_null("Customer" + str(i + 1))
			if c != null: c.visible = false
			var lbl := get_node_or_null("Customer" + str(i + 1) + "/Orderlabel") as Label
			if lbl != null: lbl.text = ""

		var win_lbl := get_node_or_null("WinLabel") as Label
		if coins >= coin_goal:
			if win_lbl != null:
				win_lbl.text = ("Hurriyee!! Level " + str(current_level) + " Complete (" + str(coins) + "/" + str(coin_goal) + ")") if current_level < 4 else ("Hurriyee!! Final Level Complete (" + str(coins) + "/" + str(coin_goal) + ")")
				win_lbl.visible = true
			show_action_button("Next Level" if current_level < 4 else "Play Again", "next_level" if current_level < 4 else "restart_game")
		else:
			if win_lbl != null:
				win_lbl.text = "Not enough coins (" + str(coins) + "/" + str(coin_goal) + ") :("
				win_lbl.visible = true
			show_action_button("Retry Level " + str(current_level), "retry_level")
		return

	if customers_spawned < customers_total:
		respawn_timers[seat] = respawn_delay

func update_hud() -> void:
	var lbl := get_node_or_null("CoinLabel") as Label
	if lbl != null:
		var left: int = maxi(0, customers_total - customers_finished)
		lbl.visible = true
		lbl.text = "Lvl " + str(current_level) + " | Coins: " + str(coins) + "/" + str(coin_goal) + " | Left: " + str(left)

# this is the cooking times and burn timers for tuna and egg
func handle_food_prep_click(is_tuna: bool) -> void:
	if level_ended:
		return
	if not is_tuna and current_level == 1:
		return

	var state := tuna_state if is_tuna else egg_state
	var plates := tuna_plates if is_tuna else egg_plates
	var last_click := tuna_last_click if is_tuna else egg_last_click
	var btn_path := "tunastation/PrepTunaButton" if is_tuna else "Eggstation/PrepEggButton"
	var tmr_path := "tunastation/TunaTimer" if is_tuna else "Eggstation/Eggtimer"
	var idle_label := "Tuna prep:" if is_tuna else "Egg prep:"
	var food_key := "tuna" if is_tuna else "egg"

	var btn := get_node_or_null(btn_path) as Button
	var tmr := get_node_or_null(tmr_path) as Timer
	if tmr != null:
		tmr.one_shot = true

	if state == "idle":
		if not plates.has(false):
			return
		state = "cooking"
		if btn != null: btn.text = "Cooking..."
		start_cooking_sound(is_tuna)
		# 1.0s cook time in levels 3+, 3.0s in earlier levels
		if tmr != null: tmr.start(1.0 if current_level >= 3 else 3.0)
	elif state == "ready":
		stop_cooking_sound(is_tuna)
		var slot := plates.find(false)
		if slot != -1:
			plates[slot] = true
			update_food_ui(food_key)
			update_toppings_ui(food_key)
		if tmr != null: tmr.stop()
		state = "idle"
		if btn != null: btn.text = idle_label
	elif state == "burnt":
		var now := Time.get_ticks_msec()
		# Double-click window (400 ms) to clear a burnt station
		if now - last_click < 400:
			stop_cooking_sound(is_tuna)
			state = "idle"
			if btn != null: btn.text = idle_label
		last_click = now

	if is_tuna:
		tuna_state = state
		tuna_last_click = last_click
	else:
		egg_state = state
		egg_last_click = last_click

	update_prep_visuals()

func handle_food_timer(is_tuna: bool) -> void:
	if level_ended:
		return
	var state := tuna_state if is_tuna else egg_state
	var btn_path := "tunastation/PrepTunaButton" if is_tuna else "Eggstation/PrepEggButton"
	var tmr_path := "tunastation/TunaTimer" if is_tuna else "Eggstation/Eggtimer"
	var btn := get_node_or_null(btn_path) as Button
	var tmr := get_node_or_null(tmr_path) as Timer
	if tmr != null:
		tmr.one_shot = true

	if state == "cooking":
		stop_cooking_sound(is_tuna)
		play_timer_1s()
		state = "ready"
		if btn != null: btn.text = "READY!"
		# Seconds before ready food burns (10.0s in levels 3+, 4.0s in earlier levels)
		if tmr != null: tmr.start(10.0 if current_level >= 3 else 4.0)
	elif state == "ready":
		stop_cooking_sound(is_tuna)
		if tmr != null: tmr.stop()
		state = "burnt"
		coins -= 1 # remove coins when food burns
		update_hud()
		if btn != null: btn.text = "BURNT! (2x)"

	if is_tuna:
		tuna_state = state
	else:
		egg_state = state

	update_prep_visuals()

func _on_prep_tuna_button_pressed() -> void:
	handle_food_prep_click(true)

func _on_tunatimer_timeout() -> void:
	handle_food_timer(true)

func _on_prep_egg_button_pressed() -> void:
	handle_food_prep_click(false)

func _on_eggtimer_timeout() -> void:
	handle_food_timer(false)

func update_food_ui(food: String) -> void:
	var is_tuna := food == "tuna"
	var prefix := "tunaplate" if is_tuna else "eggplate"
	var plates := tuna_plates if is_tuna else egg_plates
	var lemons := tuna_lemon if is_tuna else egg_lemon
	var sauces := tuna_sauce if is_tuna else egg_sauce
	var tex_set: Dictionary = food_textures.get(food, {})

	for i in range(3):
		var plate := get_node_or_null("counter/" + prefix + str(i + 1)) as CanvasItem
		if plate != null:
			plate.visible = false if (not is_tuna and current_level == 1) else plates[i]
			if plates[i]:
				var tex: Texture2D = tex_set.get("base")
				if lemons[i] and sauces[i] and tex_set.get("both") != null: tex = tex_set["both"]
				elif lemons[i] and tex_set.get("lemon") != null: tex = tex_set["lemon"]
				elif sauces[i] and tex_set.get("sauce") != null: tex = tex_set["sauce"]
				apply_texture(plate, tex)

	var lbl := get_node_or_null("tunastation/TunaCountLabel" if is_tuna else "Eggstation/EggCountLabel") as Label
	if lbl != null:
		lbl.text = ("Tuna: " if is_tuna else "Egg: ") + str(plates.count(true)) + "/3"

func start_milk_pouring() -> void:
	if level_ended or milk_filling or milk_bottles.find(false) == -1:
		return
	milk_filling = true
	update_prep_visuals()
	play_milk_sound()
	var btn := get_node_or_null("milkstation/PrepMilkButton") as Button
	if btn != null: btn.text = "Pouring..."
	var tmr := get_node_or_null("milkstation/MilkTimer") as Timer
	if tmr != null:
		tmr.one_shot = true
		tmr.start(0.5)

# this is for the milk poring duration
func _on_prep_milk_button_pressed() -> void:
	start_milk_pouring()

func _on_milktimer_timeout() -> void:
	if level_ended:
		return
	var tmr := get_node_or_null("milkstation/MilkTimer") as Timer
	if tmr != null:
		tmr.stop()
	var was_filling := milk_filling
	milk_filling = false
	stop_milk_sound()
	update_prep_visuals()
	var btn := get_node_or_null("milkstation/PrepMilkButton") as Button
	if btn != null: btn.text = "Milk prep:"
	var slot := milk_bottles.find(false)
	if was_filling and slot != -1:
		milk_bottles[slot] = true
		update_milk_ui()
		play_timer_1s()

func update_milk_ui() -> void:
	for i in range(4):
		var bottle := get_node_or_null("counter/bottle" + str(i + 1)) as CanvasItem
		if bottle != null:
			bottle.visible = milk_bottles[i]
			if milk_bottles[i] and bottle_texture != null:
				apply_texture(bottle, bottle_texture, false)
	var lbl := get_node_or_null("milkstation/MilkCountLabel") as Label
	if lbl != null:
		lbl.text = "Milk: " + str(milk_bottles.count(true)) + "/4"
	if milk_bottles.find(false) == -1:
		milk_filling = false
		stop_milk_sound()

# dustbin throws away the newest item at a time and subtracts 1 coin
func _on_dustbin_pressed() -> void:
	if level_ended:
		return
	for i in range(2, -1, -1):
		if tuna_plates[i]:
			tuna_plates[i] = false; tuna_lemon[i] = false; tuna_sauce[i] = false
			update_food_ui("tuna"); update_toppings_ui("tuna"); coins -= 1; update_hud(); return
	for i in range(2, -1, -1):
		if egg_plates[i]:
			egg_plates[i] = false; egg_lemon[i] = false; egg_sauce[i] = false
			update_food_ui("egg"); update_toppings_ui("egg"); coins -= 1; update_hud(); return
	for i in range(3, -1, -1):
		if milk_bottles[i]:
			milk_bottles[i] = false; update_milk_ui(); coins -= 1; update_hud(); return

# this adds lemon and sauce to the ealriest plate
func apply_topping_to_plates(is_lemon: bool) -> void:
	if level_ended:
		return
	if is_lemon and current_level == 1:
		return

	for i in range(3):
		if tuna_plates[i]:
			if is_lemon and not tuna_lemon[i]:
				tuna_lemon[i] = true
				update_food_ui("tuna"); update_toppings_ui("tuna"); return
			if not is_lemon and not tuna_sauce[i]:
				tuna_sauce[i] = true
				update_food_ui("tuna"); update_toppings_ui("tuna"); return

	if current_level >= 3:
		for i in range(3):
			if egg_plates[i]:
				if is_lemon and not egg_lemon[i]:
					egg_lemon[i] = true
					update_food_ui("egg"); update_toppings_ui("egg"); return
				if not is_lemon and not egg_sauce[i]:
					egg_sauce[i] = true
					update_food_ui("egg"); update_toppings_ui("egg"); return

func _on_lemon_pressed() -> void:
	apply_topping_to_plates(true)

func _on_sauce_pressed() -> void:
	apply_topping_to_plates(false)

func update_toppings_ui(food: String) -> void:
	var is_tuna := food == "tuna"
	var prefix := "tunaplate" if is_tuna else "eggplate"
	var plates := tuna_plates if is_tuna else egg_plates
	var lemons := tuna_lemon if is_tuna else egg_lemon
	var sauces := tuna_sauce if is_tuna else egg_sauce
	var tex_set: Dictionary = food_textures.get(food, {})

	for i in range(3):
		var plate := get_node_or_null("counter/" + prefix + str(i + 1))
		if plate == null:
			continue
		var has_l: bool = plates[i] and lemons[i]
		var has_s: bool = plates[i] and sauces[i]
		var combined: bool = (has_l and has_s and tex_set.get("both") != null) or (has_l and not has_s and tex_set.get("lemon") != null) or (has_s and not has_l and tex_set.get("sauce") != null)

		var lemon_node := plate.get_node_or_null("Lemon")
		if lemon_node != null:
			var show_l := has_l and not combined
			if lemon_node is TextureRect:
				if lemon_texture != null: lemon_node.texture = lemon_texture
				lemon_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				lemon_node.visible = show_l and lemon_texture != null
			elif lemon_node is CanvasItem:
				lemon_node.visible = show_l

		var sauce_node := plate.get_node_or_null("Sauce") as CanvasItem
		if sauce_node != null:
			sauce_node.visible = false

func _on_item_clicked(event: InputEvent, food: String, index: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		try_serve(food, index)

func finish_order(seat: int) -> void:
	give_coins(wait_times[seat])
	orders[seat] = {}
	customers_finished += 1
	play_meow_3s()
	check_level_1_end_or_spawn(seat)

func serve_milk(seat: int, needed: Array, index: int) -> bool:
	if not milk_bottles[index]:
		return false
	milk_bottles[index] = false
	update_milk_ui()
	needed.erase("milk")
	if needed.is_empty():
		finish_order(seat)
	else:
		update_customer_label(seat, int(max(0.0, ceil(max_wait - wait_times[seat]))))
	return true

func serve_plate(seat: int, order: Dictionary, needed: Array, food: String, index: int) -> bool:
	var is_tuna := food == "tuna"
	var plates := tuna_plates if is_tuna else egg_plates
	var lemons := tuna_lemon if is_tuna else egg_lemon
	var sauces := tuna_sauce if is_tuna else egg_sauce
	var wants_lemon: bool = order.get("lemon", false) if is_tuna or current_level >= 3 else false
	var wants_sauce: bool = order.get("sauce", false) if is_tuna or current_level >= 3 else false
	if not plates[index] or lemons[index] != wants_lemon or sauces[index] != wants_sauce:
		return false

	plates[index] = false; lemons[index] = false; sauces[index] = false
	update_food_ui(food); update_toppings_ui(food)
	needed.erase(food)
	if not needed.has("tuna") and not needed.has("egg"):
		order["lemon"] = false; order["sauce"] = false
	if needed.is_empty():
		finish_order(seat)
	else:
		update_customer_label(seat, int(max(0.0, ceil(max_wait - wait_times[seat]))))
	return true

func try_serve(food: String, index: int) -> void:
	if level_ended:
		return
	for seat in range(3):
		var order: Dictionary = orders[seat]
		if order.is_empty():
			continue
		var needed: Array = order.get("foods", [])
		if not needed.has(food):
			continue

		if food == "milk":
			if serve_milk(seat, needed, index):
				return
		elif serve_plate(seat, order, needed, food, index):
			return

# the coin payout based on how long the customer waited (3 coins = fastest, 2 = medium, 1 = slow)
func give_coins(waited: float) -> void:
	if waited < 15.0: coins += 3
	elif waited < 25.0: coins += 2
	elif waited <= max_wait: coins += 1
	update_hud()

# this is for the order rules per level
func generate_random_order() -> Dictionary:
	var picked: Array[String] = []
	if current_level == 1:
		if [true, false].pick_random(): picked.append("tuna")
		if [true, false].pick_random(): picked.append("milk")
		if picked.is_empty(): picked.append("tuna")
		return {"foods": picked, "lemon": false, "sauce": picked.has("tuna") and [true, false].pick_random()}

	var pool: Array[String] = ["milk", "tuna", "egg"]
	pool.shuffle()
	var count: int = [1, 2, 3].pick_random()
	for i in range(count): picked.append(pool[i])
	var has_food := picked.has("tuna") or picked.has("egg")
	var can_top := picked.has("tuna") or (current_level >= 3 and picked.has("egg"))
	return {
		"foods": picked,
		"lemon": has_food and can_top and [true, false].pick_random(),
		"sauce": has_food and can_top and [true, false].pick_random(),
	}

# this is main section from where everything can be change the whole game and wait time and level and sprites selction
func start_level(lvl: int) -> void:
	match lvl:
		1: setup_level(1, 10, 25, 45.0, 4)
		2: setup_level(2, 15, 30, 40.0, 6)
		3: setup_level(3, 20, 40, 35.0, 6)
		4: setup_level(4, 25, 55, 30.0, 7)

# this is for the music and sound effects in the game
var bg_player: AudioStreamPlayer
var meow_player: AudioStreamPlayer
var tuna_player: AudioStreamPlayer
var egg_player: AudioStreamPlayer
var milk_player: AudioStreamPlayer
var timer_player: AudioStreamPlayer

var meow_timer: Timer
var tuna_timer: Timer
var egg_timer: Timer
var timer_sound_timer: Timer

func setup_sound_players() -> void:
	bg_player = AudioStreamPlayer.new()
	bg_player.stream = load("res://sounds/bg.mp3")
	bg_player.volume_db = -5.0
	bg_player.finished.connect(_on_bg_finished)
	add_child(bg_player)
	if bg_player.stream != null:
		bg_player.play()

	meow_player = AudioStreamPlayer.new()
	meow_player.stream = load("res://sounds/meow.mp3")
	add_child(meow_player)

	tuna_player = AudioStreamPlayer.new()
	tuna_player.stream = load("res://sounds/tuna.mp3")
	tuna_player.volume_db = 8.0
	add_child(tuna_player)

	egg_player = AudioStreamPlayer.new()
	egg_player.stream = load("res://sounds/egg.mp3")
	egg_player.volume_db = 14.0
	add_child(egg_player)

	milk_player = AudioStreamPlayer.new()
	milk_player.stream = load("res://sounds/milk.mp3")
	milk_player.volume_db = 12.0
	add_child(milk_player)

	timer_player = AudioStreamPlayer.new()
	timer_player.stream = load("res://sounds/timer.mp3")
	timer_player.volume_db = 8.0
	add_child(timer_player)

	meow_timer = Timer.new()
	meow_timer.one_shot = true
	meow_timer.timeout.connect(_on_meow_timer_timeout)
	add_child(meow_timer)

	tuna_timer = Timer.new()
	tuna_timer.one_shot = true
	tuna_timer.timeout.connect(_on_tuna_timer_timeout)
	add_child(tuna_timer)

	egg_timer = Timer.new()
	egg_timer.one_shot = true
	egg_timer.timeout.connect(_on_egg_timer_timeout)
	add_child(egg_timer)

	timer_sound_timer = Timer.new()
	timer_sound_timer.one_shot = true
	timer_sound_timer.timeout.connect(_on_timer_sound_timeout)
	add_child(timer_sound_timer)

func play_timer_1s() -> void:
	if timer_player == null or timer_player.stream == null:
		return
	timer_player.stop()
	timer_player.play()
	timer_sound_timer.start(1.0)

func stop_timer_sound() -> void:
	if timer_sound_timer != null:
		timer_sound_timer.stop()
	if timer_player != null:
		timer_player.stop()

func play_milk_sound() -> void:
	if milk_player != null and milk_player.stream != null:
		milk_player.stop()
		milk_player.play()

func stop_milk_sound() -> void:
	if milk_player != null:
		milk_player.stop()

func _on_bg_finished() -> void:
	if bg_player.stream != null:
		bg_player.play()

func play_meow_3s() -> void:
	if meow_player.stream == null:
		return
	meow_player.stop()
	meow_player.play()
	meow_timer.start(3.0)

func _on_meow_timer_timeout() -> void:
	meow_player.stop()

func start_cooking_sound(is_tuna: bool) -> void:
	if is_tuna:
		if tuna_player.stream == null:
			return
		tuna_player.stop()
		tuna_player.play()
		tuna_timer.start(3.0)
	else:
		if egg_player.stream == null:
			return
		egg_player.stop()
		egg_player.play()
		egg_timer.start(3.0)

func stop_cooking_sound(is_tuna: bool) -> void:
	if is_tuna:
		tuna_timer.stop()
		tuna_player.stop()
	else:
		egg_timer.stop()
		egg_player.stop()

func _on_tuna_timer_timeout() -> void:
	tuna_player.stop()

func _on_egg_timer_timeout() -> void:
	egg_player.stop()

func _on_timer_sound_timeout() -> void:
	timer_player.stop()
