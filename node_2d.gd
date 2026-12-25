extends Node2D

var current_level := 1
var customers_total := 10
var customers_spawned := 0
var customers_finished := 0
var coins := 0
var coin_goal := 15
var level_ended := false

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

func _load_assets() -> void:
	counter_texture = _load_tex("counter.png")
	bottle_texture = _load_tex("bottle.png")
	lemon_texture = _load_tex("lemon.png")
	sauce_texture = _load_tex("sauce.png")
	dustbin_texture = _load_tex("dustbin.png")

	customer_textures.clear()
	for i in range(1, 7):
		var c_tex := _load_tex("customer" + str(i) + ".png")
		if c_tex != null:
			customer_textures.append(c_tex)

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
	if station is CanvasItem:
		station.visible = true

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
	if btn is CanvasItem:
		btn.visible = true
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

func _apply_static_textures() -> void:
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

func _ready() -> void:
	_load_assets()
	_apply_static_textures()

	var dustbin_btn := _get_dustbin_button()
	if dustbin_btn != null and not dustbin_btn.pressed.is_connected(_on_dustbin_pressed):
		dustbin_btn.pressed.connect(_on_dustbin_pressed)

	for i in range(4):
		var bottle := get_node_or_null("counter/bottle" + str(i + 1))
		if bottle != null:
			if not bottle.gui_input.is_connected(_on_item_clicked):
				bottle.gui_input.connect(_on_item_clicked.bind("milk", i))
		else:
			push_warning("Missing node: counter/bottle" + str(i + 1))

	for i in range(3):
		var tuna_plate := get_node_or_null("counter/tunaplate" + str(i + 1))
		if tuna_plate != null:
			if not tuna_plate.gui_input.is_connected(_on_item_clicked):
				tuna_plate.gui_input.connect(_on_item_clicked.bind("tuna", i))
		else:
			push_warning("Missing node: counter/tunaplate" + str(i + 1))

		var egg_plate := get_node_or_null("counter/eggplate" + str(i + 1))
		if egg_plate != null:
			if not egg_plate.gui_input.is_connected(_on_item_clicked):
				egg_plate.gui_input.connect(_on_item_clicked.bind("egg", i))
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

func start_level_1() -> void:
	current_level = 1
	customers_total = 10
	customers_spawned = 0
	customers_finished = 0
	coins = 0
	level_ended = false
	orders = [{}, {}, {}]
	wait_times = [0.0, 0.0, 0.0]
	respawn_timers = [0.0, 0.0, 0.0]

	_set_win_label("", false)
	_stop_all_timers_and_stations()
	_apply_static_textures()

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
			_set_node_texture(customer_node, customer_textures.pick_random())
		customer_node.visible = true
	update_customer_label(seat, int(max_wait))

func format_order_text(order: Dictionary) -> String:
	var parts: Array[String] = []
	var foods: Array = order.get("foods", [])
	var has_lemon: bool = order.get("lemon", false)
	var has_sauce: bool = order.get("sauce", false)

	for f in foods:
		var item_name := str(f).to_lower()
		if item_name == "tuna" or item_name == "egg":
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
			_set_win_label("Hurriyee!! Level 1 Complete (" + str(coins) + "/" + str(coin_goal) + ")", true)
		else:
			_set_win_label("Not enough coins (" + str(coins) + "/" + str(coin_goal) + ") :(", true)
		return

	if customers_spawned < customers_total:
		respawn_timers[seat] = respawn_delay

func update_hud() -> void:
	var left: int = maxi(0, customers_total - customers_finished)
	_set_coin_label("Lvl 1 | Coins: " + str(coins) + "/" + str(coin_goal) + " | Left: " + str(left))

func _on_prep_tuna_button_pressed() -> void:
	_handle_food_click("tuna")

func _on_prep_egg_button_pressed() -> void:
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
	_add_topping("lemon")

func _on_sauce_pressed() -> void:
	_add_topping("sauce")

func _add_topping(topping: String) -> void:
	if level_ended:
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

	for i in range(3):
		var plate := get_node_or_null("counter/" + prefix + str(i + 1))
		if plate == null:
			continue
		var has_l: bool = plates[i] and lemons[i]
		_apply_lemon_child_texture(plate, has_l)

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
			var wants_lemon: bool = order.get("lemon", false)
			var wants_sauce: bool = order.get("sauce", false)

			if not plates[index]:
				continue

			var exact_toppings: bool = (lemons[index] == wants_lemon) and (sauces[index] == wants_sauce)
			if not exact_toppings:
				continue

			plates[index] = false
			lemons[index] = false
			sauces[index] = false
			_update_food_ui(food)
			_update_toppings_ui(food)
			needed_foods.erase(food)
			if not needed_foods.has("tuna") and not needed_foods.has("egg"):
				order["lemon"] = false
				order["sauce"] = false
			if needed_foods.is_empty():
				_complete_order_for_seat(seat)
			else:
				var time_left := int(max(0.0, ceil(max_wait - wait_times[seat])))
				update_customer_label(seat, time_left)
			return

func give_coins(waited: float) -> void:
	if waited < 30.0:
		coins += 3
	elif waited < 45.0:
		coins += 2
	elif waited <= 60.0:
		coins += 1
	update_hud()

func generate_random_order() -> Dictionary:
	var pool: Array[String] = ["milk", "tuna", "egg"]
	pool.shuffle()
	var count: int = [1, 2, 3].pick_random()
	var picked_foods: Array[String] = []
	for i in range(count):
		picked_foods.append(pool[i])

	var has_plate_food := picked_foods.has("tuna") or picked_foods.has("egg")
	return {
		"foods": picked_foods,
		"lemon": has_plate_food and [true, false].pick_random(),
		"sauce": has_plate_food and [true, false].pick_random()
	}
