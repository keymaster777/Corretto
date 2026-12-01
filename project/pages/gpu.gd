extends "res://pages/page.gd"
## The GPU's busy % and temperature, where the device exposes them (see
## sys_reader.gd's gpu_busy_file / gpu_temp_files). main.gd drops the page on
## devices with neither, and set_sources() drops a graph the device has no
## source for.


func set_sources(has_busy: bool, has_temp: bool) -> void:
	%BusyGraph.visible = has_busy
	%TempGraph.visible = has_temp
