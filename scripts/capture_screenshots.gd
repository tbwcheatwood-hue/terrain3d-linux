extends SceneTree

const OUT_DIR := "/home/livingroom/JAWBS/terrain3d-linux/docs/images"


func _init() -> void:
	RenderingServer.set_debug_generate_wireframes(true)


func _initialize() -> void:
	call_deferred("_run_captures")


func _wait_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _save_viewport(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := OUT_DIR.path_join(filename)
	var err := img.save_png(path)
	print("Saved ", path, " (", img.get_width(), "x", img.get_height(), ") err=", err)


func _run_captures() -> void:
	# 1. Main Demo.tscn
	var demo_scene: Node = load("res://demo/Demo.tscn").instantiate()
	root.add_child(demo_scene)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var player: Node = demo_scene.get_node_or_null("Player")
	if player:
		player.set("gravity_enabled", false)
		player.set_physics_process(false)

	await _wait_frames(60)
	await _save_viewport("terrain3d-demo-hero.png")

	# 2. Elevated coastal/ocean vista from Demo.tscn (UI hidden)
	var ui: CanvasItem = demo_scene.get_node_or_null("UI")
	if ui:
		ui.visible = false

	var terrain: Terrain3D = demo_scene.get_node_or_null("Terrain3D")
	var cam := Camera3D.new()
	cam.fov = 65.0
	cam.far = 12000.0
	demo_scene.add_child(cam)

	var vista_pos := Vector3(140.0, 210.0, -1620.0)
	var look_target := Vector3(520.0, 20.0, -2120.0)
	if terrain and terrain.data:
		var h := terrain.data.get_height(Vector3(vista_pos.x, 0.0, vista_pos.z))
		if not is_nan(h):
			vista_pos.y = max(vista_pos.y, h + 95.0)
	if player:
		player.global_position = vista_pos
	cam.global_position = vista_pos
	cam.look_at(look_target, Vector3.UP)
	cam.make_current()

	await _wait_frames(45)
	await _save_viewport("terrain3d-demo-ocean-vista.png")

	# 3. Wireframe clipmap LOD view from the same vantage point
	root.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
	await _wait_frames(15)
	await _save_viewport("terrain3d-demo-wireframe.png")
	root.debug_draw = Viewport.DEBUG_DRAW_DISABLED

	demo_scene.queue_free()
	await _wait_frames(10)

	# 4. CodeGeneratedDemo.tscn
	var code_scene: Node = load("res://demo/CodeGeneratedDemo.tscn").instantiate()
	root.add_child(code_scene)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var code_player: Node = code_scene.get_node_or_null("Player")
	if code_player:
		code_player.set("gravity_enabled", false)
		code_player.set_physics_process(false)

	# Wait for async create_terrain() to finish
	for _i in range(240):
		if code_scene.get("terrain") != null:
			break
		await process_frame

	var code_ui: CanvasItem = code_scene.get_node_or_null("UI")
	if code_ui:
		code_ui.visible = false

	var code_cam := Camera3D.new()
	code_cam.fov = 65.0
	code_cam.far = 8000.0
	code_scene.add_child(code_cam)
	var cg_terrain: Terrain3D = code_scene.get("terrain")
	var cg_pos := Vector3(-40.0, 65.0, 55.0)
	if cg_terrain and cg_terrain.data:
		var h2 := cg_terrain.data.get_height(Vector3(cg_pos.x, 0.0, cg_pos.z))
		if not is_nan(h2):
			cg_pos.y = h2 + 24.0
	if code_player:
		code_player.global_position = cg_pos
	code_cam.global_position = cg_pos
	code_cam.look_at(Vector3(10.0, cg_pos.y - 18.0, -25.0), Vector3.UP)
	code_cam.make_current()

	await _wait_frames(45)
	await _save_viewport("terrain3d-code-generated.png")

	code_scene.queue_free()
	await _wait_frames(10)

	# 5. NavigationDemo.tscn
	var nav_scene: Node = load("res://demo/NavigationDemo.tscn").instantiate()
	root.add_child(nav_scene)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var nav_player: Node = nav_scene.get_node_or_null("Player")
	if nav_player:
		nav_player.set("gravity_enabled", false)
		nav_player.set_physics_process(false)
	var nav_enemy: Node = nav_scene.get_node_or_null("Enemy")
	if nav_enemy:
		nav_enemy.set_physics_process(false)

	var nav_ui: CanvasItem = nav_scene.get_node_or_null("UI")
	if nav_ui:
		nav_ui.visible = false

	var nav_cam := Camera3D.new()
	nav_cam.fov = 60.0
	nav_cam.far = 8000.0
	nav_scene.add_child(nav_cam)
	nav_cam.global_position = Vector3(172.0, 118.0, -1776.0)
	nav_cam.look_at(Vector3(222.0, 104.0, -1826.0), Vector3.UP)
	nav_cam.make_current()

	await _wait_frames(45)
	await _save_viewport("terrain3d-navigation-demo.png")

	nav_scene.queue_free()
	quit(0)
