extends Node2D

var fish_ready := 0
var tuna_ready := 0
var milk_ready := 0

func _on_prep_fish_button_pressed() -> void:
	fish_ready += 1
	print("Fish ready: ", fish_ready)
	$fishstation/FishCountLabel.text = "Fish: " + str(fish_ready)

func _on_prep_tuna_button_pressed() -> void:
	tuna_ready += 1
	print("Tuna ready: ", tuna_ready)
	$tunastation/TunaCountLabel.text = "Tuna: " + str(tuna_ready)


func _on_prep_milk_button_pressed() -> void:
	milk_ready +=1
	print("Milk ready: ", milk_ready)
