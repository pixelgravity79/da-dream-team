extends Parallax2D

@export var wind: WindSystem


func _ready() -> void:
	wind.wind_changed.connect(_on_wind_changed)
	_on_wind_changed(wind.strength, wind.level)


func _on_wind_changed(strength: float, _level: int) -> void:
	autoscroll.x = strength * 0.24
