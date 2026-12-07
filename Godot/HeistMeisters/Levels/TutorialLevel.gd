extends Node2D

var destination_pos: Vector2

func _ready() -> void:
	yield(get_tree(), "idle_frame")
	update_pointer_position(0)
	

func update_pointer_position(objective_number):
	var pointer = $ObjectivePointer
	var objective_place = $ObjectiveAreas.get_child(objective_number)
	var message = $ObjectivesMessages.get_child(objective_number)
	destination_pos = objective_place.position
	$Tween.interpolate_property(pointer, "position", pointer.position, 
		destination_pos, 1.0,  Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	$Tween.start()
	$TutorialGui/AnimationPlayer.play("MessageChange")
	$TutorialGui/Control/NinePatchRect/Label.text = message.message 
	
	
	pass

func _on_NightVisionObjective_body_entered(body: Node) -> void:
	update_pointer_position(1)

func _on_DoorObjective_body_entered(body: Node) -> void:
	update_pointer_position(2)

func _on_CameraObjecitve_body_entered(body: Node) -> void:
	update_pointer_position(3)

func _on_GuardObjective_body_entered(body: Node) -> void:
	update_pointer_position(4)

func _on_BriefcaseObjective_body_entered(body: Node) -> void:
	update_pointer_position(5)

func _on_ExitObjective_body_entered(body: Node) -> void:
	get_tree().change_scene("res://Levels/Looby.tscn")
