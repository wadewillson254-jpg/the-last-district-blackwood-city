extends Node3D
# ApexSim front end: home, garage preview and clean race HUD.

var world: Node
var car: Node3D
var camera: Camera3D
var ui: CanvasLayer
var root_ui: Control
var screen := "home"
var race_active := false
var selected_part := "FULL CAR"
var paint_index := 0
var upgrade := {"power": 8200.0, "grip": 1.45, "brakes": 12500.0, "boost": 0.0}
var paints := [Color("#d71920"), Color("#1267c5"), Color("#e6e8ec"), Color("#111820"), Color("#f1b51c"), Color("#16845b")]
var paint_names := ["RACING RED", "OCEAN BLUE", "PEARL WHITE", "MIDNIGHT BLACK", "VOLT YELLOW", "RACING GREEN"]
var title_label: Label
var detail_label: Label
var speed_label: Label
var race_controls: Control
var home_panel: Control
var garage_panel: Control
var hud_layer: CanvasLayer
var original_camera_process := true
var race_time := 0.0
var race_distance := 0.0
var race_target_distance := 1200.0
var track_center := Vector3.ZERO
var track_y := 0.0
var track_radius_x := 72.0
var track_radius_z := 44.0
var track_width := 16.0
var track_length := 2.0 * PI * sqrt((72.0 * 72.0 + 44.0 * 44.0) * 0.5)
var track_root: Node3D
var free_drive_root: Node3D
var free_drive_time := 0.0
var race_countdown := 3.0
var race_started := false
var race_finished := false
var race_start_position := Vector3.ZERO
var race_forward := Vector3.FORWARD
var race_opponents: Array[Dictionary] = []
var race_info_label: Label
var countdown_label: Label
var results_panel: Control
var engine_audio: AudioStreamPlayer
var engine_audio_playback: AudioStreamGeneratorPlayback
var engine_audio_phase := 0.0
var garage_rotation_enabled := true
var garage_view_angle := 0.0


func _ready() -> void:
    world = preload("res://scenes/Main.tscn").instantiate()
    add_child(world)
    await get_tree().process_frame
    car = _find_car(world)
    if car == null:
        car = _create_fallback_player_car()
    if car != null:
        _install_detailed_player_car()
    _hide_original_hud()
    _ensure_render_camera()
    _ensure_world_lighting()
    _build_ui()
    _setup_engine_audio()
    show_home()


func _create_fallback_player_car() -> RigidBody3D:
    var body := RigidBody3D.new()
    body.name = "ApexSim_Fallback_Player_Car"
    body.position = Vector3(0, 1.0, 0)
    body.mass = 1250.0
    body.set_meta("apexsim_fallback", true)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.8, 0.8, 4.0)
    collision.shape = shape
    body.add_child(collision)
    var shell := MeshInstance3D.new()
    shell.name = "Fallback_Car_Shell"
    var shell_mesh := SphereMesh.new()
    shell_mesh.radius = 1.0
    shell_mesh.height = 0.72
    shell.mesh = shell_mesh
    shell.scale = Vector3(0.95, 0.42, 2.0)
    var shell_mat := StandardMaterial3D.new()
    shell_mat.albedo_color = Color("#d51d2a")
    shell_mat.metallic = 0.65
    shell_mat.roughness = 0.25
    shell.material_override = shell_mat
    body.add_child(shell)
    var cabin := MeshInstance3D.new()
    cabin.name = "Fallback_Cabin"
    var cabin_mesh := SphereMesh.new()
    cabin_mesh.radius = 1.0
    cabin_mesh.height = 0.8
    cabin.mesh = cabin_mesh
    cabin.scale = Vector3(0.62, 0.34, 0.82)
    cabin.position = Vector3(0, 0.47, -0.12)
    var glass_mat := StandardMaterial3D.new()
    glass_mat.albedo_color = Color("#183449")
    glass_mat.metallic = 0.55
    glass_mat.roughness = 0.16
    cabin.material_override = glass_mat
    body.add_child(cabin)
    for x in [-0.88, 0.88]:
        for z in [-1.28, 1.28]:
            var wheel := MeshInstance3D.new()
            wheel.name = "Fallback_Wheel"
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.39
            wheel_mesh.bottom_radius = 0.39
            wheel_mesh.height = 0.28
            wheel.mesh = wheel_mesh
            wheel.rotation.z = PI * 0.5
            wheel.position = Vector3(x, -0.22, z)
            var tyre := StandardMaterial3D.new()
            tyre.albedo_color = Color("#111316")
            wheel.material_override = tyre
            body.add_child(wheel)
    world.add_child(body)
    return body


func _ensure_render_camera() -> void:
    var old_camera := _find_camera(world)
    if old_camera != null:
        old_camera.current = false
        old_camera.set_process(false)
        old_camera.set_physics_process(false)
    camera = Camera3D.new()
    camera.name = "ApexSim_Active_Camera"
    camera.current = true
    camera.fov = 62.0
    camera.near = 0.08
    camera.far = 1800.0
    world.add_child(camera)
    var focus := car.global_position if car != null else Vector3.ZERO
    camera.global_position = focus + Vector3(5.2, 2.8, 7.2)
    camera.look_at(focus + Vector3(0, 0.65, 0), Vector3.UP)


func _ensure_world_lighting() -> void:
    var light := DirectionalLight3D.new()
    light.name = "ApexSim_Sun"
    light.rotation_degrees = Vector3(-48, -28, 0)
    light.light_energy = 1.15
    light.shadow_enabled = true
    light.directional_shadow_max_distance = 180.0
    world.add_child(light)
    var environment := WorldEnvironment.new()
    environment.name = "ApexSim_Environment"
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color("#172638")
    sky_material.sky_horizon_color = Color("#9aabb8")
    sky_material.ground_bottom_color = Color("#18232a")
    sky_material.ground_horizon_color = Color("#687984")
    sky.sky_material = sky_material
    env.sky = sky
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#b7c5d1")
    env.ambient_light_energy = 0.62
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 0.95
    env.tonemap_white = 6.0
    environment.environment = env
    world.add_child(environment)

func _find_car(node: Node) -> Node3D:
    if node is RigidBody3D:
        return node as Node3D
    for child in node.get_children():
        var found := _find_car(child)
        if found != null:
            return found
    return null

func _find_camera(node: Node) -> Camera3D:
    if node is Camera3D:
        return node as Camera3D
    for child in node.get_children():
        var found := _find_camera(child)
        if found != null:
            return found
    return null

func _hide_original_hud() -> void:
    for child in world.get_children():
        _hide_canvas_layers(child)

func _hide_canvas_layers(node: Node) -> void:
    if node is CanvasLayer:
        node.visible = false
        if hud_layer == null:
            hud_layer = node
    for child in node.get_children():
        _hide_canvas_layers(child)

func _build_ui() -> void:
    ui = CanvasLayer.new()
    ui.layer = 20
    add_child(ui)
    root_ui = Control.new()
    root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root_ui.mouse_filter = Control.MOUSE_FILTER_PASS
    ui.add_child(root_ui)
    _make_home_panel()
    _make_garage_panel()
    _make_race_controls()
    _make_results_panel()

func _panel(parent: Control, name: String, color := Color(0.025, 0.045, 0.075, 0.96)) -> PanelContainer:
    var p := PanelContainer.new()
    p.name = name
    var style := StyleBoxFlat.new()
    style.bg_color = color
    style.border_color = Color(0.22, 0.68, 0.95, 0.8)
    style.set_border_width_all(1)
    style.set_corner_radius_all(12)
    style.content_margin_left = 18
    style.content_margin_right = 18
    style.content_margin_top = 14
    style.content_margin_bottom = 14
    p.add_theme_stylebox_override("panel", style)
    parent.add_child(p)
    return p

func _label(text: String, size: int, color := Color.WHITE) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    return l

func _button(text: String, min_size := Vector2(220, 64)) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = min_size
    b.add_theme_font_size_override("font_size", 20)
    b.add_theme_color_override("font_color", Color.WHITE)
    var normal := StyleBoxFlat.new()
    normal.bg_color = Color("#12334b")
    normal.border_color = Color("#39a9e8")
    normal.set_border_width_all(1)
    normal.set_corner_radius_all(10)
    normal.content_margin_left = 14
    normal.content_margin_right = 14
    var hover := normal.duplicate()
    hover.bg_color = Color("#1b5275")
    b.add_theme_stylebox_override("normal", normal)
    b.add_theme_stylebox_override("hover", hover)
    b.add_theme_stylebox_override("pressed", hover)
    return b

func _make_home_panel() -> void:
    home_panel = Control.new()
    home_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root_ui.add_child(home_panel)
    var bg := ColorRect.new()
    bg.color = Color(0.015, 0.025, 0.045, 0.48)
    bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    home_panel.add_child(bg)
    var center := VBoxContainer.new()
    center.set_anchors_preset(Control.PRESET_CENTER)
    center.position = Vector2(-230, -250)
    center.custom_minimum_size = Vector2(460, 500)
    center.add_theme_constant_override("separation", 14)
    home_panel.add_child(center)
    var logo := _label("APEXSIM", 48, Color("#f5fbff"))
    logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(logo)
    var sub := _label("MOTORSPORT  •  DRIVE YOUR LINE", 15, Color("#63c8ff"))
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    center.add_child(sub)
    center.add_child(_label(" ", 8))
    var career := _button("CAREER MODE", Vector2(460, 68))
    career.pressed.connect(func(): _show_notice("CAREER MODE", "Career progression is being added. Quick Race is ready for the current prototype."))
    center.add_child(career)
    var quick := _button("QUICK RACE", Vector2(460, 68))
    quick.pressed.connect(show_race)
    center.add_child(quick)
    var free_drive := _button("FREE DRIVE  •  OPEN WORLD", Vector2(460, 68))
    free_drive.pressed.connect(_begin_free_drive)
    center.add_child(free_drive)
    var garage := _button("GARAGE  •  CUSTOMIZE CAR", Vector2(460, 68))
    garage.pressed.connect(show_garage)
    center.add_child(garage)
    var cars := _button("MY CARS", Vector2(460, 60))
    cars.pressed.connect(show_garage)
    center.add_child(cars)
    var settings := _button("SETTINGS", Vector2(460, 60))
    settings.pressed.connect(func(): _show_notice("SETTINGS", "Graphics and audio settings are planned for the next development pass."))
    center.add_child(settings)

func _make_garage_panel() -> void:
    garage_panel = Control.new()
    garage_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root_ui.add_child(garage_panel)
    var shade := ColorRect.new()
    shade.color = Color(0.015, 0.025, 0.045, 0.76)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    garage_panel.add_child(shade)
    var header := HBoxContainer.new()
    header.set_anchors_preset(Control.PRESET_TOP_WIDE)
    header.offset_left = 24
    header.offset_top = 18
    header.offset_right = -24
    header.offset_bottom = 88
    garage_panel.add_child(header)
    var back := _button("← HOME", Vector2(150, 58))
    back.pressed.connect(show_home)
    header.add_child(back)
    var title := _label("YOUR GARAGE", 32, Color("#ffffff"))
    title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    header.add_child(title)
    var right_spacer := Control.new()
    right_spacer.custom_minimum_size = Vector2(150, 1)
    header.add_child(right_spacer)

    var left_scroll := ScrollContainer.new()
    left_scroll.position = Vector2(24, 112)
    left_scroll.size = Vector2(245, 0)
    left_scroll.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
    left_scroll.offset_left = 24
    left_scroll.offset_top = 112
    left_scroll.offset_right = 269
    left_scroll.offset_bottom = -18
    left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    garage_panel.add_child(left_scroll)
    var left := VBoxContainer.new()
    left.custom_minimum_size = Vector2(245, 1)
    left.add_theme_constant_override("separation", 8)
    left_scroll.add_child(left)
    left.add_child(_label("UPGRADE CATEGORY", 18, Color("#6ed0ff")))
    for part in ["FULL CAR", "WHEELS", "RIMS", "ENGINE", "EXHAUST", "BOOST", "PAINT"]:
        var b := _button(part, Vector2(245, 56))
        b.pressed.connect(func(): focus_part(part))
        left.add_child(b)
    left.add_child(_label("CAMERA ANGLES", 16, Color("#6ed0ff")))
    for view in ["FRONT VIEW", "SIDE VIEW", "REAR VIEW", "CABIN VIEW"]:
        var view_button := _button(view, Vector2(245, 46))
        view_button.add_theme_font_size_override("font_size", 16)
        view_button.pressed.connect(func(): _garage_view(view))
        left.add_child(view_button)

    var right := _panel(garage_panel, "UpgradeInfo", Color(0.02, 0.05, 0.08, 0.93))
    right.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
    right.anchor_left = 1.0
    right.anchor_right = 1.0
    right.offset_left = -330
    right.offset_right = -22
    right.offset_top = 132
    right.offset_bottom = -34
    right.custom_minimum_size = Vector2(300, 1)
    var info := VBoxContainer.new()
    info.add_theme_constant_override("separation", 12)
    right.add_child(info)
    title_label = _label("FULL CAR", 26, Color("#6ed0ff"))
    info.add_child(title_label)
    detail_label = _label("Select a part to inspect and upgrade it.", 16)
    detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    info.add_child(detail_label)
    info.add_child(_label("UPGRADE LEVEL", 14, Color("#9bb3c7")))
    var power := _button("INSTALL PERFORMANCE UPGRADE", Vector2(270, 58))
    power.pressed.connect(_upgrade_selected)
    info.add_child(power)
    var paint := _button("NEXT PAINT COLOUR", Vector2(270, 58))
    paint.pressed.connect(_next_paint)
    info.add_child(paint)
    var drive := _button("DRIVE THIS CAR", Vector2(270, 68))
    drive.pressed.connect(show_race)
    info.add_child(drive)

func _make_race_controls() -> void:
    race_controls = Control.new()
    race_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root_ui.add_child(race_controls)
    speed_label = _label("000 km/h     GEAR 1", 24, Color.WHITE)
    speed_label.position = Vector2(24, 18)
    race_controls.add_child(speed_label)
    race_info_label = _label("POSITION 1/5  •  0 / 1200 m  •  00:00", 20, Color("#8fe0ff"))
    race_info_label.position = Vector2(24, 48)
    race_controls.add_child(race_info_label)
    countdown_label = _label("", 64, Color.WHITE)
    countdown_label.set_anchors_preset(Control.PRESET_CENTER)
    countdown_label.position = Vector2(-80, -90)
    countdown_label.custom_minimum_size = Vector2(160, 100)
    countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    race_controls.add_child(countdown_label)
    var steering := HBoxContainer.new()
    steering.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
    steering.offset_left = 18
    steering.offset_top = -132
    steering.offset_right = 292
    steering.offset_bottom = -16
    steering.add_theme_constant_override("separation", 14)
    race_controls.add_child(steering)
    _add_hold_button(steering, "◀", "steer_left", Vector2(132, 116))
    _add_hold_button(steering, "▶", "steer_right", Vector2(132, 116))
    var pedals := VBoxContainer.new()
    pedals.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
    pedals.offset_left = -278
    pedals.offset_top = -270
    pedals.offset_right = -16
    pedals.offset_bottom = -22
    pedals.add_theme_constant_override("separation", 12)
    race_controls.add_child(pedals)
    _add_hold_button(pedals, "HANDBRAKE", "handbrake", Vector2(260, 72))
    var gears := HBoxContainer.new()
    gears.add_theme_constant_override("separation", 10)
    pedals.add_child(gears)
    _add_hold_button(gears, "GEAR −", "gear_down", Vector2(125, 72), true)
    _add_hold_button(gears, "GEAR +", "gear_up", Vector2(125, 72), true)
    var bottom := HBoxContainer.new()
    bottom.add_theme_constant_override("separation", 10)
    pedals.add_child(bottom)
    _add_hold_button(bottom, "BRAKE", "brake", Vector2(125, 104))
    _add_hold_button(bottom, "GAS", "throttle", Vector2(125, 104))
    var exit := _button("PAUSE / MENU", Vector2(170, 56))
    exit.position = Vector2(18, 68)
    exit.pressed.connect(show_home)
    race_controls.add_child(exit)

func _add_hold_button(parent: Control, caption: String, action: String, size: Vector2, tap := false) -> void:
    var b := _button(caption, size)
    b.add_theme_font_size_override("font_size", 21)
    if tap:
        b.pressed.connect(func():
            Input.action_press(action)
            Input.action_release(action)
        )
    else:
        b.button_down.connect(func(): Input.action_press(action))
        b.button_up.connect(func(): Input.action_release(action))
        b.mouse_exited.connect(func():
            if Input.is_action_pressed(action):
                Input.action_release(action)
        )
    parent.add_child(b)

func _make_results_panel() -> void:
    results_panel = Control.new()
    results_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root_ui.add_child(results_panel)
    var shade := ColorRect.new()
    shade.color = Color(0.005, 0.015, 0.03, 0.94)
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    results_panel.add_child(shade)
    var panel := VBoxContainer.new()
    panel.set_anchors_preset(Control.PRESET_CENTER)
    panel.position = Vector2(-230, -150)
    panel.custom_minimum_size = Vector2(460, 300)
    panel.add_theme_constant_override("separation", 16)
    results_panel.add_child(panel)
    var heading := _label("RACE COMPLETE", 36, Color("#7edbff"))
    heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    panel.add_child(heading)
    var result := _label("FINISH", 24)
    result.name = "ResultText"
    result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    panel.add_child(result)
    var again := _button("RACE AGAIN", Vector2(460, 64))
    again.pressed.connect(_begin_race)
    panel.add_child(again)
    var home := _button("HOME", Vector2(460, 58))
    home.pressed.connect(show_home)
    panel.add_child(home)
    results_panel.visible = false

func _begin_race() -> void:
    results_panel.visible = false
    race_controls.visible = true
    screen = "race"
    race_time = 0.0
    race_distance = 0.0
    race_countdown = 3.0
    race_started = false
    race_finished = false
    race_opponents.clear()
    if car is RigidBody3D:
        var body := car as RigidBody3D
        body.freeze = true
        body.linear_velocity = Vector3.ZERO
        body.angular_velocity = Vector3.ZERO
        track_center = body.global_position
        track_y = track_center.y - 0.62
        _build_race_track()
        race_start_position = _track_point(0.0) + Vector3(0, 0.62, 0)
        race_forward = Vector3.RIGHT
        body.global_transform = Transform3D(Basis.looking_at(race_forward, Vector3.UP), race_start_position)
        _spawn_race_opponents()
    countdown_label.text = "3"
    _restore_camera()


func _track_point(distance: float, lane_offset: float = 0.0) -> Vector3:
    var angle := -PI * 0.5 + (distance / track_length) * TAU
    var point := Vector3(track_radius_x * cos(angle), track_y, track_radius_z * sin(angle))
    var tangent := Vector3(-track_radius_x * sin(angle), 0.0, track_radius_z * cos(angle)).normalized()
    return track_center + point + Vector3(-tangent.z, 0.0, tangent.x) * lane_offset

func _build_race_track() -> void:
    if track_root != null and is_instance_valid(track_root):
        track_root.queue_free()
    track_root = Node3D.new()
    track_root.name = "ApexSim_RaceCircuit"
    world.add_child(track_root)
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var indices := PackedInt32Array()
    var samples := 240
    for i in range(samples + 1):
        var angle := -PI * 0.5 + float(i) / float(samples) * TAU
        var c := Vector3(track_radius_x * cos(angle), track_y, track_radius_z * sin(angle))
        var tangent := Vector3(-track_radius_x * sin(angle), 0.0, track_radius_z * cos(angle)).normalized()
        var side := Vector3(-tangent.z, 0.0, tangent.x) * track_width * 0.5
        vertices.append(track_center + c - side)
        vertices.append(track_center + c + side)
        normals.append(Vector3.UP)
        normals.append(Vector3.UP)
    for i in range(samples):
        var n := i * 2
        indices.append_array(PackedInt32Array([n, n + 1, n + 2, n + 1, n + 3, n + 2]))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_INDEX] = indices
    var road_mesh := ArrayMesh.new()
    road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var asphalt := StandardMaterial3D.new()
    asphalt.albedo_color = Color("#30343a")
    asphalt.metallic = 0.04
    asphalt.roughness = 0.88
    asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED
    road_mesh.surface_set_material(0, asphalt)
    var road := StaticBody3D.new()
    road.name = "Circuit_Asphalt"
    var road_visual := MeshInstance3D.new()
    road_visual.mesh = road_mesh
    road.add_child(road_visual)
    var collision := CollisionShape3D.new()
    var shape := ConcavePolygonShape3D.new()
    shape.set_faces(road_mesh.get_faces())
    collision.shape = shape
    road.add_child(collision)
    track_root.add_child(road)
    _add_track_edges(samples)
    _add_track_markings(samples)
    _add_track_environment()

func _add_track_edges(samples: int) -> void:
    for edge in [-1.0, 1.0]:
        for i in range(samples):
            var a1 := -PI * 0.5 + float(i) / float(samples) * TAU
            var a2 := -PI * 0.5 + float(i + 1) / float(samples) * TAU
            var p1 := Vector3(track_radius_x * cos(a1), track_y + 0.52, track_radius_z * sin(a1))
            var p2 := Vector3(track_radius_x * cos(a2), track_y + 0.52, track_radius_z * sin(a2))
            var tangent := (p2 - p1).normalized()
            var barrier := StaticBody3D.new()
            var visual := MeshInstance3D.new()
            var mesh := BoxMesh.new()
            mesh.size = Vector3(1.1, 1.05, (p2 - p1).length() + 0.2)
            visual.mesh = mesh
            var mat := StandardMaterial3D.new()
            mat.albedo_color = Color("#d7dce1") if i % 2 == 0 else Color("#bd2730")
            visual.material_override = mat
            visual.position = track_center + p1 + Vector3(-tangent.z, 0, tangent.x) * edge * (track_width * 0.5 + 0.7)
            visual.rotation.y = atan2(tangent.x, tangent.z)
            barrier.add_child(visual)
            var collision := CollisionShape3D.new()
            var box_shape := BoxShape3D.new()
            box_shape.size = mesh.size
            collision.shape = box_shape
            collision.position = visual.position
            collision.rotation.y = visual.rotation.y
            barrier.add_child(collision)
            track_root.add_child(barrier)

func _add_track_markings(samples: int) -> void:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#e9edf0")
    for i in range(0, samples, 4):
        var angle := -PI * 0.5 + float(i) / float(samples) * TAU
        var center := track_center + Vector3(track_radius_x * cos(angle), track_y + 0.025, track_radius_z * sin(angle))
        var tangent := Vector3(-track_radius_x * sin(angle), 0, track_radius_z * cos(angle)).normalized()
        var dash := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(0.16, 0.025, 2.0)
        dash.mesh = mesh
        dash.material_override = mat
        dash.position = center
        dash.rotation.y = atan2(tangent.x, tangent.z)
        track_root.add_child(dash)
    var line := MeshInstance3D.new()
    var line_mesh := BoxMesh.new()
    line_mesh.size = Vector3(1.0, 0.035, track_width - 0.5)
    line.mesh = line_mesh
    var white := StandardMaterial3D.new()
    white.albedo_color = Color.WHITE
    line.material_override = white
    line.position = _track_point(0.0) + Vector3(0, 0.04, 0)
    track_root.add_child(line)

func _add_track_environment() -> void:
    # Lightweight trackside scenery, kept deliberately low-poly for mobile.
    var grass := MeshInstance3D.new()
    grass.name = "Circuit_Grass"
    var grass_mesh := PlaneMesh.new()
    grass_mesh.size = Vector2(260, 190)
    grass.mesh = grass_mesh
    var grass_mat := StandardMaterial3D.new()
    grass_mat.albedo_color = Color("#294331")
    grass_mat.roughness = 1.0
    grass.material_override = grass_mat
    grass.position = track_center + Vector3(0, track_y - 0.08, 0)
    track_root.add_child(grass)

    for side in [-1.0, 1.0]:
        var stand := MeshInstance3D.new()
        var mesh := BoxMesh.new()
        mesh.size = Vector3(28, 5.5, 8)
        stand.mesh = mesh
        var mat := StandardMaterial3D.new()
        mat.albedo_color = Color("#596574")
        stand.material_override = mat
        stand.position = track_center + Vector3(side * 92.0, track_y + 2.7, 0)
        track_root.add_child(stand)
        for row in range(3):
            var seats := MeshInstance3D.new()
            var seat_mesh := BoxMesh.new()
            seat_mesh.size = Vector3(26, 0.4, 1.0)
            seats.mesh = seat_mesh
            var seat_mat := StandardMaterial3D.new()
            seat_mat.albedo_color = [Color("#1769aa"), Color("#d71920"), Color("#e7e9ec")][row]
            seats.material_override = seat_mat
            seats.position = stand.position + Vector3(0, -1.2 + float(row) * 1.3, -2.0 + float(row) * 1.3)
            track_root.add_child(seats)

    # Trees placed beyond the safety barriers, not on the racing surface.
    for i in range(24):
        var angle := TAU * float(i) / 24.0
        var center := track_center + Vector3(cos(angle) * 105.0, track_y, sin(angle) * 78.0)
        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.22
        trunk_mesh.bottom_radius = 0.32
        trunk_mesh.height = 2.2
        trunk.mesh = trunk_mesh
        var trunk_mat := StandardMaterial3D.new()
        trunk_mat.albedo_color = Color("#59402d")
        trunk.material_override = trunk_mat
        trunk.position = center + Vector3(0, 1.1, 0)
        track_root.add_child(trunk)
        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 1.45
        crown_mesh.height = 2.7
        crown.mesh = crown_mesh
        var crown_mat := StandardMaterial3D.new()
        crown_mat.albedo_color = Color("#245c37") if i % 2 == 0 else Color("#316d40")
        crown.material_override = crown_mat
        crown.position = center + Vector3(0, 3.0, 0)
        track_root.add_child(crown)

    # Six simple floodlight masts frame the circuit.
    for i in range(6):
        var angle := TAU * float(i) / 6.0
        var pos := track_center + Vector3(cos(angle) * 112.0, track_y, sin(angle) * 84.0)
        var mast := MeshInstance3D.new()
        var mast_mesh := CylinderMesh.new()
        mast_mesh.top_radius = 0.10
        mast_mesh.bottom_radius = 0.16
        mast_mesh.height = 11.0
        mast.mesh = mast_mesh
        var mast_mat := StandardMaterial3D.new()
        mast_mat.albedo_color = Color("#68737d")
        mast.material_override = mast_mat
        mast.position = pos + Vector3(0, 5.5, 0)
        track_root.add_child(mast)
        var lamp := MeshInstance3D.new()
        var lamp_mesh := BoxMesh.new()
        lamp_mesh.size = Vector3(2.0, 0.35, 0.7)
        lamp.mesh = lamp_mesh
        var lamp_mat := StandardMaterial3D.new()
        lamp_mat.albedo_color = Color("#eaf4ff")
        lamp_mat.emission_enabled = true
        lamp_mat.emission = Color("#b9dfff")
        lamp_mat.emission_energy_multiplier = 1.4
        lamp.material_override = lamp_mat
        lamp.position = pos + Vector3(0, 10.8, 0)
        track_root.add_child(lamp)
        # Twin downward-facing stadium floodlights; no real-time shadows on mobile.
        for lamp_side in [-1.0, 1.0]:
            var spot := SpotLight3D.new()
            spot.name = "Circuit_Floodlight_Beam"
            spot.light_color = Color("#d9eaff")
            spot.light_energy = 2.4
            spot.spot_range = 42.0
            spot.spot_angle = 52.0
            spot.shadow_enabled = false
            spot.position = pos + Vector3(lamp_side * 0.62, 10.25, 0)
            spot.rotation_degrees = Vector3(-90, 0, 0)
            track_root.add_child(spot)
        var crossbar_mesh := BoxMesh.new()
        crossbar_mesh.size = Vector3(3.4, 0.16, 0.22)
        var crossbar := MeshInstance3D.new()
        crossbar.mesh = crossbar_mesh
        crossbar.material_override = mast_mat
        crossbar.position = pos + Vector3(0, 10.45, 0)
        track_root.add_child(crossbar)


    # Raised red/white kerbs on both edges, broken into individually shaded blocks.
    var kerb_red := StandardMaterial3D.new()
    kerb_red.albedo_color = Color("#c62832")
    kerb_red.roughness = 0.82
    var kerb_white := StandardMaterial3D.new()
    kerb_white.albedo_color = Color("#e7e9e8")
    kerb_white.roughness = 0.82
    for edge in [-1.0, 1.0]:
        for segment in range(120):
            var angle := -PI * 0.5 + float(segment) / 120.0 * TAU
            var point := track_center + Vector3(track_radius_x * cos(angle), track_y + 0.10, track_radius_z * sin(angle))
            var tangent := Vector3(-track_radius_x * sin(angle), 0, track_radius_z * cos(angle)).normalized()
            var outward := Vector3(-tangent.z, 0, tangent.x) * edge
            var kerb_mesh := BoxMesh.new()
            kerb_mesh.size = Vector3(0.92, 0.16, 1.65)
            var kerb := MeshInstance3D.new()
            kerb.mesh = kerb_mesh
            kerb.material_override = kerb_red if segment % 2 == 0 else kerb_white
            kerb.position = point + outward * (track_width * 0.5 - 0.38) + Vector3(0, 0.04, 0)
            kerb.rotation.y = atan2(tangent.x, tangent.z)
            track_root.add_child(kerb)

    # Pit complex: layered paddock building, garage bays, glazing and roof canopy.
    var concrete := StandardMaterial3D.new()
    concrete.albedo_color = Color("#69747d")
    concrete.roughness = 0.86
    var dark_glass := StandardMaterial3D.new()
    dark_glass.albedo_color = Color("#102b3b")
    dark_glass.metallic = 0.48
    dark_glass.roughness = 0.2
    var accent := StandardMaterial3D.new()
    accent.albedo_color = Color("#168dc1")
    var pit_base := Vector3(-track_radius_x - 24.0, track_y, -4.0)
    for floor_index in range(2):
        var floor_mesh := BoxMesh.new()
        floor_mesh.size = Vector3(38.0, 3.2, 9.0)
        var floor_node := MeshInstance3D.new()
        floor_node.mesh = floor_mesh
        floor_node.material_override = concrete
        floor_node.position = pit_base + Vector3(0, 2.0 + floor_index * 3.2, 0)
        track_root.add_child(floor_node)
        for window_index in range(12):
            var window_mesh := BoxMesh.new()
            window_mesh.size = Vector3(2.45, 1.55, 0.08)
            var window_node := MeshInstance3D.new()
            window_node.mesh = window_mesh
            window_node.material_override = dark_glass
            window_node.position = pit_base + Vector3(-17.0 + window_index * 3.05, 2.0 + floor_index * 3.2, -4.57)
            track_root.add_child(window_node)
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(40.0, 0.55, 11.0)
    var roof_node := MeshInstance3D.new()
    roof_node.mesh = roof_mesh
    roof_node.material_override = graphite_track_material()
    roof_node.position = pit_base + Vector3(0, 8.1, 0)
    track_root.add_child(roof_node)
    for bay in range(6):
        var door_mesh := BoxMesh.new()
        door_mesh.size = Vector3(5.2, 2.45, 0.10)
        var door_node := MeshInstance3D.new()
        door_node.mesh = door_mesh
        door_node.material_override = dark_glass
        door_node.position = pit_base + Vector3(-15.0 + bay * 6.0, 0.95, -4.62)
        track_root.add_child(door_node)
        var header_mesh := BoxMesh.new()
        header_mesh.size = Vector3(5.2, 0.32, 0.18)
        var header_node := MeshInstance3D.new()
        header_node.mesh = header_mesh
        header_node.material_override = accent
        header_node.position = pit_base + Vector3(-15.0 + bay * 6.0, 2.45, -4.62)
        track_root.add_child(header_node)

    # Start/finish gantry with supports, overhead beam and illuminated panels.
    var gantry_mat := StandardMaterial3D.new()
    gantry_mat.albedo_color = Color("#202a34")
    gantry_mat.metallic = 0.72
    var gantry_center := _track_point(0.0) + Vector3(0, 7.2, 0)
    for side in [-1.0, 1.0]:
        var support_mesh := BoxMesh.new()
        support_mesh.size = Vector3(0.38, 7.2, 0.38)
        var support := MeshInstance3D.new()
        support.mesh = support_mesh
        support.material_override = gantry_mat
        support.position = gantry_center + Vector3(side * 8.6, -3.6, 0)
        track_root.add_child(support)
    var beam_mesh := BoxMesh.new()
    beam_mesh.size = Vector3(18.0, 0.65, 0.6)
    var beam := MeshInstance3D.new()
    beam.mesh = beam_mesh
    beam.material_override = gantry_mat
    beam.position = gantry_center
    track_root.add_child(beam)
    for panel_index in range(8):
        var panel_mesh := BoxMesh.new()
        panel_mesh.size = Vector3(1.35, 0.42, 0.12)
        var panel := MeshInstance3D.new()
        panel.mesh = panel_mesh
        panel.material_override = accent if panel_index % 2 == 0 else dark_glass
        panel.position = gantry_center + Vector3(-6.0 + panel_index * 1.7, -0.05, -0.37)
        track_root.add_child(panel)

    # Trackside sponsor boards and a pit wall add depth and scale.
    var board_mat := StandardMaterial3D.new()
    board_mat.albedo_color = Color("#e4e9ed")
    var board_accent := StandardMaterial3D.new()
    board_accent.albedo_color = Color("#d51e32")
    for i in range(18):
        var angle := TAU * float(i) / 18.0
        var outward := Vector3(cos(angle), 0.0, sin(angle))
        var board := MeshInstance3D.new()
        var board_mesh := BoxMesh.new()
        board_mesh.size = Vector3(5.2, 1.05, 0.16)
        board.mesh = board_mesh
        board.material_override = board_mat if i % 2 == 0 else board_accent
        board.position = track_center + Vector3(outward.x * 88.0, track_y + 1.2, outward.z * 60.0)
        board.look_at(board.position + Vector3(-outward.x, 0, -outward.z), Vector3.UP)
        track_root.add_child(board)

    # More articulated grandstand rows, rails and vertical supports.
    for side in [-1.0, 1.0]:
        for row in range(5):
            var row_mesh := BoxMesh.new()
            row_mesh.size = Vector3(30.0, 0.22, 0.7)
            var row_node := MeshInstance3D.new()
            row_node.mesh = row_mesh
            row_node.material_override = accent if row % 2 == 0 else concrete
            row_node.position = track_center + Vector3(side * 92.0, track_y + 1.0 + row * 0.78, -4.0 + row * 1.35)
            track_root.add_child(row_node)
        for post_index in range(9):
            var post_mesh := BoxMesh.new()
            post_mesh.size = Vector3(0.22, 6.0, 0.22)
            var post := MeshInstance3D.new()
            post.mesh = post_mesh
            post.material_override = gantry_mat
            post.position = track_center + Vector3(side * 105.0, track_y + 3.0, -7.0 + post_index * 1.75)
            track_root.add_child(post)

func graphite_track_material() -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = Color("#26323c")
    material.metallic = 0.62
    material.roughness = 0.48
    return material

func _spawn_race_opponents() -> void:
    for child in world.get_children():
        if child.name.begins_with("RaceOpponent_"):
            child.queue_free()
    var colors := [Color("#1769aa"), Color("#e5e5e5"), Color("#d71920"), Color("#f0b323")]
    for i in range(4):
        var rival := Node3D.new()
        rival.name = "RaceOpponent_%d" % i
        world.add_child(rival)
        var paint := StandardMaterial3D.new()
        paint.albedo_color = colors[i]
        paint.metallic = 0.55
        _build_detailed_rival_car(rival, paint, i)
        var d := 10.0 + float(i) * 8.0
        var angle := -PI * 0.5 + (d / track_length) * TAU
        var tangent := Vector3(-track_radius_x * sin(angle), 0, track_radius_z * cos(angle)).normalized()
        rival.global_transform = Transform3D(Basis.looking_at(tangent, Vector3.UP), _track_point(d, (float(i) - 1.5) * 2.7) + Vector3(0, 0.62, 0))
        var base_speed := 42.0 + float(i) * 3.2
        var start_lane := (float(i) - 1.5) * 2.7
        race_opponents.append({
            "node": rival,
            "speed": base_speed,
            "base_speed": base_speed,
            "distance": d,
            "lane": start_lane,
            "target_lane": start_lane,
            "skill": 0.72 + float(i) * 0.065,
            "decision_timer": 0.5 + float(i) * 0.35,
            "braking": false
        })


func _make_rounded_loft(sections: Array, ring_points: int = 18) -> Mesh:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for section_index in range(sections.size() - 1):
        var a: Vector4 = sections[section_index]
        var b: Vector4 = sections[section_index + 1]
        for ring_index in range(ring_points):
            var next_ring := (ring_index + 1) % ring_points
            var angle_a := TAU * float(ring_index) / float(ring_points)
            var angle_b := TAU * float(next_ring) / float(ring_points)
            var p00 := Vector3(cos(angle_a) * a.x, a.y + sin(angle_a) * a.z, a.w)
            var p01 := Vector3(cos(angle_b) * a.x, a.y + sin(angle_b) * a.z, a.w)
            var p10 := Vector3(cos(angle_a) * b.x, b.y + sin(angle_a) * b.z, b.w)
            var p11 := Vector3(cos(angle_b) * b.x, b.y + sin(angle_b) * b.z, b.w)
            st.add_vertex(p00)
            st.add_vertex(p10)
            st.add_vertex(p01)
            st.add_vertex(p01)
            st.add_vertex(p10)
            st.add_vertex(p11)
    st.generate_normals()
    return st.commit()

func _hide_car_meshes(node: Node) -> void:
    for child in node.get_children():
        if child is MeshInstance3D:
            (child as MeshInstance3D).visible = false
        _hide_car_meshes(child)

func _install_detailed_player_car() -> void:
    if car == null:
        return
    _hide_car_meshes(car)
    var model := Node3D.new()
    model.name = "ApexSim_Detailed_Player_Car"
    car.add_child(model)
    var paint := StandardMaterial3D.new()
    paint.albedo_color = Color("#c91f2b")
    paint.metallic = 0.72
    paint.roughness = 0.24
    var dark := StandardMaterial3D.new()
    dark.albedo_color = Color("#10151b")
    dark.metallic = 0.25
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color("#142b3c")
    glass.metallic = 0.55
    glass.roughness = 0.12
    var chrome := StandardMaterial3D.new()
    chrome.albedo_color = Color("#c5cbd0")
    chrome.metallic = 0.92
    var rubber := StandardMaterial3D.new()
    rubber.albedo_color = Color("#111214")
    rubber.roughness = 0.94
    var headlamp := StandardMaterial3D.new()
    headlamp.albedo_color = Color("#eaf5ff")
    headlamp.emission_enabled = true
    headlamp.emission = Color("#c5e5ff")
    headlamp.emission_energy_multiplier = 1.6
    var taillamp := StandardMaterial3D.new()
    taillamp.albedo_color = Color("#c20b18")
    taillamp.emission_enabled = true
    taillamp.emission = Color("#e10b20")
    taillamp.emission_energy_multiplier = 1.4
    var body := _make_rounded_loft([
        Vector4(0.72, 0.62, 0.22, -1.98),
        Vector4(0.91, 0.63, 0.29, -1.72),
        Vector4(0.97, 0.65, 0.31, -1.20),
        Vector4(0.94, 0.66, 0.31, -0.55),
        Vector4(0.94, 0.66, 0.31, 0.65),
        Vector4(0.97, 0.65, 0.30, 1.35),
        Vector4(0.88, 0.63, 0.27, 1.78),
        Vector4(0.68, 0.61, 0.20, 1.98)
    ], 24)
    _car_piece(model, "Sculpted_Continuous_Body", body, paint, Vector3.ZERO)
    var hood := _make_rounded_loft([
        Vector4(0.62, 0.87, 0.045, -1.82),
        Vector4(0.79, 0.89, 0.055, -1.48),
        Vector4(0.78, 0.90, 0.055, -1.05),
        Vector4(0.70, 0.89, 0.045, -0.72)
    ], 20)
    _car_piece(model, "Curved_Bonnet", hood, paint, Vector3.ZERO)
    var bonnet_line := BoxMesh.new()
    bonnet_line.size = Vector3(0.025, 0.012, 0.95)
    var trim := StandardMaterial3D.new()
    trim.albedo_color = Color("#8b111b")
    _car_piece(model, "Bonnet_Center_Detail", bonnet_line, trim, Vector3(0, 1.0, -1.2))
    for side in [-1.0, 1.0]:
        var fender := SphereMesh.new()
        fender.radius = 0.53
        fender.height = 0.48
        _car_piece(model, "Rounded_Front_Fender", fender, paint, Vector3(side * 0.80, 0.70, -1.24), Vector3.ZERO)
        var rear_fender := SphereMesh.new()
        rear_fender.radius = 0.53
        rear_fender.height = 0.48
        _car_piece(model, "Rounded_Rear_Fender", rear_fender, paint, Vector3(side * 0.80, 0.70, 1.24), Vector3.ZERO)
        var side_skirt := BoxMesh.new()
        side_skirt.size = Vector3(0.13, 0.19, 2.55)
        _car_piece(model, "Side_Skirt", side_skirt, dark, Vector3(side * 0.96, 0.43, 0))
        var mirror := BoxMesh.new()
        mirror.size = Vector3(0.22, 0.13, 0.28)
        _car_piece(model, "Wing_Mirror", mirror, paint, Vector3(side * 0.86, 1.12, -0.68))
        var side_glass := BoxMesh.new()
        side_glass.size = Vector3(0.035, 0.39, 1.05)
        _car_piece(model, "Side_Window", side_glass, glass, Vector3(side * 0.69, 1.2, 0.0))
    var cabin := _make_rounded_loft([
        Vector4(0.58, 1.12, 0.08, -0.94),
        Vector4(0.68, 1.22, 0.28, -0.62),
        Vector4(0.70, 1.28, 0.36, -0.22),
        Vector4(0.69, 1.28, 0.36, 0.38),
        Vector4(0.58, 1.16, 0.20, 0.82)
    ], 20)
    _car_piece(model, "Curved_Glass_Cabin", cabin, glass, Vector3.ZERO)
    var roof := _make_rounded_loft([
        Vector4(0.52, 1.48, 0.045, -0.42),
        Vector4(0.58, 1.50, 0.055, -0.12),
        Vector4(0.56, 1.50, 0.055, 0.22),
        Vector4(0.49, 1.46, 0.04, 0.45)
    ], 20)
    _car_piece(model, "Curved_Roof_Panel", roof, paint, Vector3.ZERO)
    var rear_deck := BoxMesh.new()
    rear_deck.size = Vector3(1.7, 0.16, 0.62)
    _car_piece(model, "Rear_Deck", rear_deck, paint, Vector3(0, 0.91, 1.5))
    var front_glass := BoxMesh.new()
    front_glass.size = Vector3(1.3, 0.43, 0.045)
    _car_piece(model, "Front_Windscreen", front_glass, glass, Vector3(0, 1.22, -0.91), Vector3(deg_to_rad(-22), 0, 0))
    var rear_glass := BoxMesh.new()
    rear_glass.size = Vector3(1.3, 0.38, 0.045)
    _car_piece(model, "Rear_Windscreen", rear_glass, glass, Vector3(0, 1.2, 0.87), Vector3(deg_to_rad(22), 0, 0))
    var front_bumper := BoxMesh.new()
    front_bumper.size = Vector3(1.98, 0.19, 0.24)
    _car_piece(model, "Front_Bumper", front_bumper, dark, Vector3(0, 0.43, -1.91))
    var splitter := BoxMesh.new()
    splitter.size = Vector3(2.04, 0.07, 0.38)
    _car_piece(model, "Front_Aero_Splitter", splitter, dark, Vector3(0, 0.34, -1.98))
    var grille := BoxMesh.new()
    grille.size = Vector3(0.76, 0.15, 0.035)
    _car_piece(model, "Front_Grille", grille, dark, Vector3(0, 0.62, -1.95))
    var rear_bumper := BoxMesh.new()
    rear_bumper.size = Vector3(1.96, 0.2, 0.2)
    _car_piece(model, "Rear_Bumper", rear_bumper, dark, Vector3(0, 0.43, 1.91))
    for side in [-1.0, 1.0]:
        var lamp := BoxMesh.new()
        lamp.size = Vector3(0.42, 0.13, 0.06)
        _car_piece(model, "LED_Headlight", lamp, headlamp, Vector3(side * 0.64, 0.76, -1.94))
        var rear_light := BoxMesh.new()
        rear_light.size = Vector3(0.5, 0.13, 0.06)
        _car_piece(model, "LED_Tail_Light", rear_light, taillamp, Vector3(side * 0.62, 0.75, 1.94))
        var exhaust := CylinderMesh.new()
        exhaust.top_radius = 0.075
        exhaust.bottom_radius = 0.075
        exhaust.height = 0.16
        _car_piece(model, "Exhaust_Tip", exhaust, chrome, Vector3(side * 0.62, 0.39, 1.99), Vector3(PI * 0.5, 0, 0))
    for z in [-1.28, 1.28]:
        for side in [-1.0, 1.0]:
            var tyre := CylinderMesh.new()
            tyre.top_radius = 0.39
            tyre.bottom_radius = 0.39
            tyre.height = 0.29
            _car_piece(model, "Wide_Performance_Tyre", tyre, rubber, Vector3(side * 0.99, 0.4, z), Vector3(0, 0, PI * 0.5))
            var rim := CylinderMesh.new()
            rim.top_radius = 0.265
            rim.bottom_radius = 0.265
            rim.height = 0.305
            _car_piece(model, "Machined_Alloy_Rim", rim, chrome, Vector3(side * 1.015, 0.4, z), Vector3(0, 0, PI * 0.5))
            var hub := CylinderMesh.new()
            hub.top_radius = 0.085
            hub.bottom_radius = 0.085
            hub.height = 0.32
            _car_piece(model, "Wheel_Hub", hub, dark, Vector3(side * 1.025, 0.4, z), Vector3(0, 0, PI * 0.5))
            for spoke_index in range(5):
                var spoke := BoxMesh.new()
                spoke.size = Vector3(0.055, 0.22, 0.035)
                var angle := float(spoke_index) * TAU / 5.0
                _car_piece(model, "Alloy_Spoke", spoke, chrome, Vector3(side * 1.035, 0.4 + cos(angle) * 0.13, z + sin(angle) * 0.13), Vector3(angle, 0, 0))
    var wing := BoxMesh.new()
    wing.size = Vector3(1.48, 0.09, 0.2)
    _car_piece(model, "Rear_Spoiler", wing, dark, Vector3(0, 1.15, 1.78))
    var diffuser := BoxMesh.new()
    diffuser.size = Vector3(1.55, 0.14, 0.26)
    _car_piece(model, "Rear_Diffuser", diffuser, dark, Vector3(0, 0.34, 1.86))
    var interior := BoxMesh.new()
    interior.size = Vector3(1.18, 0.1, 0.72)
    _car_piece(model, "Dashboard", interior, dark, Vector3(0, 0.98, -0.58))
    for side in [-1.0, 1.0]:
        var seat := BoxMesh.new()
        seat.size = Vector3(0.42, 0.42, 0.42)
        _car_piece(model, "Sport_Seat", seat, dark, Vector3(side * 0.34, 0.98, 0.28))

    _add_precision_details(model)
    _add_player_cockpit_and_trim(model, dark, glass, chrome)
    _add_player_exterior_finish(model, paint, dark, chrome)

func _add_player_exterior_finish(parent: Node3D, paint: StandardMaterial3D, dark: StandardMaterial3D, chrome: StandardMaterial3D) -> void:
    # Clear-coated metallic finish with subtle sculpted body highlights.
    paint.clearcoat_enabled = true
    paint.clearcoat = 0.72
    paint.clearcoat_roughness = 0.18
    var carbon := StandardMaterial3D.new()
    carbon.albedo_color = Color("#171d24")
    carbon.metallic = 0.62
    carbon.roughness = 0.34
    var edge_metal := StandardMaterial3D.new()
    edge_metal.albedo_color = Color("#89949d")
    edge_metal.metallic = 0.94
    edge_metal.roughness = 0.26
    var shadow := StandardMaterial3D.new()
    shadow.albedo_color = Color("#080b0f")
    shadow.roughness = 0.82

    # Raised, machined wheel-arch edging follows the tyre circumference.
    for side in [-1.0, 1.0]:
        for z in [-1.28, 1.28]:
            var arch_bead := TorusMesh.new()
            arch_bead.inner_radius = 0.397
            arch_bead.outer_radius = 0.423
            arch_bead.rings = 8
            arch_bead.ring_segments = 48
            _car_piece(parent, "Sculpted_Wheel_Arch_Edge", arch_bead, carbon, Vector3(side * 1.005, 0.4, z), Vector3(0, deg_to_rad(90), 0))
        # Sculpted side aero blade with tapered rounded ends.
        var aero_blade := _make_rounded_loft([
            Vector4(0.055, 0.43, 0.055, -0.62),
            Vector4(0.075, 0.45, 0.075, -0.28),
            Vector4(0.078, 0.46, 0.072, 0.30),
            Vector4(0.05, 0.44, 0.045, 0.68)
        ], 12)
        _car_piece(parent, "Sculpted_Carbon_Side_Aero", aero_blade, carbon, Vector3(side * 0.99, 0, 0.0))
        # Fine metallic sill highlight.
        var sill_edge := BoxMesh.new()
        sill_edge.size = Vector3(0.025, 0.018, 2.08)
        _car_piece(parent, "Machined_Sill_Highlight", sill_edge, edge_metal, Vector3(side * 1.025, 0.365, 0.0))
        # Rear quarter cooling outlet with recessed dark backing.
        var outlet := BoxMesh.new()
        outlet.size = Vector3(0.028, 0.16, 0.36)
        _car_piece(parent, "Rear_Quarter_Outlet_Recess", outlet, shadow, Vector3(side * 0.965, 0.66, 1.03))
        for slot in range(3):
            var outlet_slot := BoxMesh.new()
            outlet_slot.size = Vector3(0.018, 0.018, 0.27)
            _car_piece(parent, "Rear_Quarter_Outlet_Slat", outlet_slot, edge_metal, Vector3(side * 0.985, 0.62 + float(slot) * 0.045, 1.03))

    # Bonnet character lines are narrow and follow the long front profile.
    for side in [-1.0, 1.0]:
        var bonnet_crease := _make_rounded_loft([
            Vector4(0.012, 0.012, 0.012, -1.78),
            Vector4(0.018, 0.018, 0.018, -1.48),
            Vector4(0.016, 0.016, 0.016, -1.08),
            Vector4(0.008, 0.008, 0.008, -0.78)
        ], 8)
        _car_piece(parent, "Bonnet_Sculpted_Crease", bonnet_crease, chrome, Vector3(side * 0.48, 0.925, 0.0))
    # Carbon front-corner canards and rear diffuser surround.
    for side in [-1.0, 1.0]:
        var canard := _make_rounded_loft([
            Vector4(0.035, 0.035, 0.035, -0.20),
            Vector4(0.075, 0.045, 0.04, 0.02),
            Vector4(0.035, 0.025, 0.025, 0.20)
        ], 10)
        _car_piece(parent, "Front_Corner_Carbon_Canard", canard, carbon, Vector3(side * 0.78, 0.39, -1.91))
    var rear_surround := BoxMesh.new()
    rear_surround.size = Vector3(1.72, 0.035, 0.045)
    _car_piece(parent, "Rear_Diffuser_Machined_Edge", rear_surround, edge_metal, Vector3(0, 0.285, 1.91))
    # Small flush fuel door and hood washer details.
    var fuel_door := CylinderMesh.new()
    fuel_door.top_radius = 0.075
    fuel_door.bottom_radius = 0.075
    fuel_door.height = 0.012
    _car_piece(parent, "Flush_Fuel_Filler_Cap", fuel_door, edge_metal, Vector3(0.84, 0.72, 0.94), Vector3(0, 0, deg_to_rad(90)))
    for side in [-1.0, 1.0]:
        var washer := SphereMesh.new()
        washer.radius = 0.018
        washer.height = 0.012
        _car_piece(parent, "Bonnet_Washer", washer, edge_metal, Vector3(side * 0.48, 0.94, -1.57))


func _add_player_cockpit_and_trim(parent: Node3D, dark: StandardMaterial3D, glass: StandardMaterial3D, chrome: StandardMaterial3D) -> void:
    var rubber := StandardMaterial3D.new()
    rubber.albedo_color = Color("#090b0e")
    rubber.roughness = 0.88
    var carbon := StandardMaterial3D.new()
    carbon.albedo_color = Color("#202a33")
    carbon.metallic = 0.42
    carbon.roughness = 0.48
    var screen := StandardMaterial3D.new()
    screen.albedo_color = Color("#43bfff")
    screen.emission_enabled = true
    screen.emission = Color("#167fc4")
    screen.emission_energy_multiplier = 0.9
    var belt := StandardMaterial3D.new()
    belt.albedo_color = Color("#b51f2b")
    # Windscreen framing and paired wiper blades.
    for side in [-1.0, 1.0]:
        var a_pillar := BoxMesh.new()
        a_pillar.size = Vector3(0.065, 0.48, 0.075)
        _car_piece(parent, "Reinforced_A_Pillar", a_pillar, carbon, Vector3(side * 0.62, 1.25, -0.88), Vector3(deg_to_rad(-22), 0, side * deg_to_rad(-8)))
        var c_pillar := BoxMesh.new()
        c_pillar.size = Vector3(0.07, 0.43, 0.075)
        _car_piece(parent, "Rear_C_Pillar", c_pillar, carbon, Vector3(side * 0.58, 1.24, 0.77), Vector3(deg_to_rad(22), 0, side * deg_to_rad(8)))
        var wiper := BoxMesh.new()
        wiper.size = Vector3(0.56, 0.018, 0.025)
        _car_piece(parent, "Windscreen_Wiper", wiper, rubber, Vector3(side * 0.27, 1.015, -1.02), Vector3(0, 0, side * deg_to_rad(9)))
        var belt_mesh := BoxMesh.new()
        belt_mesh.size = Vector3(0.035, 0.37, 0.025)
        _car_piece(parent, "Racing_Seat_Harness", belt_mesh, belt, Vector3(side * 0.31, 1.13, 0.28), Vector3(0, 0, side * deg_to_rad(17)))
        var door_trim := BoxMesh.new()
        door_trim.size = Vector3(0.035, 0.06, 0.88)
        _car_piece(parent, "Interior_Door_Trim", door_trim, carbon, Vector3(side * 0.61, 0.98, 0.13))
        var mirror_mount := BoxMesh.new()
        mirror_mount.size = Vector3(0.24, 0.045, 0.06)
        _car_piece(parent, "Mirror_Mount", mirror_mount, carbon, Vector3(side * 0.85, 1.12, -0.69), Vector3(0, 0, side * deg_to_rad(12)))
    # Racing seat headrests and raised side bolsters.
    for side in [-1.0, 1.0]:
        var headrest := SphereMesh.new()
        headrest.radius = 0.16
        headrest.height = 0.22
        _car_piece(parent, "Bucket_Seat_Headrest", headrest, rubber, Vector3(side * 0.34, 1.28, 0.48))
    # Centre display, selector, handbrake and metallic pedal faces.
    var display := BoxMesh.new()
    display.size = Vector3(0.34, 0.19, 0.025)
    _car_piece(parent, "Infotainment_Display", display, screen, Vector3(0, 1.13, -0.10), Vector3(deg_to_rad(-12), 0, 0))
    var selector := BoxMesh.new()
    selector.size = Vector3(0.07, 0.17, 0.08)
    _car_piece(parent, "Gear_Selector", selector, chrome, Vector3(0.13, 1.12, 0.35))
    var handbrake := BoxMesh.new()
    handbrake.size = Vector3(0.045, 0.14, 0.19)
    _car_piece(parent, "Handbrake_Lever", handbrake, carbon, Vector3(-0.16, 1.1, 0.35), Vector3(deg_to_rad(-18), 0, 0))
    for pedal_index in range(3):
        var pedal := BoxMesh.new()
        pedal.size = Vector3(0.075, 0.11, 0.025)
        _car_piece(parent, "Metal_Pedal", pedal, chrome, Vector3(-0.18 + float(pedal_index) * 0.16, 0.91, -0.48), Vector3(deg_to_rad(-12), 0, 0))
    # Rear-view mirror and subtle roof antenna.
    var mirror := BoxMesh.new()
    mirror.size = Vector3(0.24, 0.055, 0.045)
    _car_piece(parent, "Interior_Rear_View_Mirror", mirror, dark, Vector3(0, 1.43, -0.73))
    var antenna := CylinderMesh.new()
    antenna.top_radius = 0.012
    antenna.bottom_radius = 0.025
    antenna.height = 0.16
    _car_piece(parent, "Roof_Antenna", antenna, carbon, Vector3(0, 1.58, 0.68), Vector3(deg_to_rad(-12), 0, 0))


func _add_precision_details(parent: Node3D) -> void:
    # Extra geometry for brake hardware, vents, panel gaps, trim and cockpit detail.
    var graphite := StandardMaterial3D.new()
    graphite.albedo_color = Color("#20262c")
    graphite.metallic = 0.58
    graphite.roughness = 0.38
    var rotor_mat := StandardMaterial3D.new()
    rotor_mat.albedo_color = Color("#89939c")
    rotor_mat.metallic = 0.88
    rotor_mat.roughness = 0.3
    var caliper_mat := StandardMaterial3D.new()
    caliper_mat.albedo_color = Color("#c52a32")
    caliper_mat.metallic = 0.42
    var rubber_detail := StandardMaterial3D.new()
    rubber_detail.albedo_color = Color("#080a0c")
    var chrome_detail := StandardMaterial3D.new()
    chrome_detail.albedo_color = Color("#d6dde2")
    chrome_detail.metallic = 0.95
    var cabin_dark := StandardMaterial3D.new()
    cabin_dark.albedo_color = Color("#171b20")
    cabin_dark.roughness = 0.82

    # Visible disc rotors, drilled rotor dots and performance calipers.
    for side in [-1.0, 1.0]:
        for z in [-1.28, 1.28]:
            var disc := CylinderMesh.new()
            disc.top_radius = 0.285
            disc.bottom_radius = 0.285
            disc.height = 0.055
            _car_piece(parent, "Ventilated_Brake_Rotor", disc, rotor_mat, Vector3(side * 1.075, 0.4, z), Vector3(0, 0, PI * 0.5))
            var caliper := BoxMesh.new()
            caliper.size = Vector3(0.105, 0.29, 0.16)
            _car_piece(parent, "Performance_Brake_Caliper", caliper, caliper_mat, Vector3(side * 1.12, 0.47, z + 0.17))
            for hole in range(8):
                var angle := TAU * float(hole) / 8.0
                var drill := SphereMesh.new()
                drill.radius = 0.018
                drill.height = 0.018
                _car_piece(parent, "Rotor_Drill_Detail", drill, graphite, Vector3(side * 1.11, 0.4 + cos(angle) * 0.235, z + sin(angle) * 0.235))
            # Ten forged-alloy spokes and five visible wheel fasteners per corner.
            for spoke_index in range(10):
                var spoke_angle := TAU * float(spoke_index) / 10.0
                var spoke_mesh := BoxMesh.new()
                spoke_mesh.size = Vector3(0.045, 0.245, 0.052)
                _car_piece(parent, "Forged_Alloy_Spoke", spoke_mesh, chrome_detail, Vector3(side * 1.145, 0.4 + cos(spoke_angle) * 0.125, z + sin(spoke_angle) * 0.125), Vector3(spoke_angle, 0, 0))
            for bolt_index in range(5):
                var bolt_angle := TAU * float(bolt_index) / 5.0
                var bolt_mesh := SphereMesh.new()
                bolt_mesh.radius = 0.027
                bolt_mesh.height = 0.027
                _car_piece(parent, "Wheel_Lug_Nut", bolt_mesh, chrome_detail, Vector3(side * 1.17, 0.4 + cos(bolt_angle) * 0.072, z + sin(bolt_angle) * 0.072))
            # Raised circumferential tread blocks and molded sidewall rings.
            for tread_index in range(24):
                var tread_angle := TAU * float(tread_index) / 24.0
                var tread := BoxMesh.new()
                tread.size = Vector3(0.285, 0.072, 0.043)
                _car_piece(parent, "Directional_Tyre_Tread_Block", tread, rubber_detail, Vector3(side * 0.99, 0.4 + cos(tread_angle) * 0.386, z + sin(tread_angle) * 0.386), Vector3(tread_angle + PI * 0.5, 0, 0))
            var sidewall_ring := TorusMesh.new()
            sidewall_ring.inner_radius = 0.305
            sidewall_ring.outer_radius = 0.322
            sidewall_ring.rings = 8
            sidewall_ring.ring_segments = 32
            _car_piece(parent, "Molded_Tyre_Sidewall_Ring", sidewall_ring, rubber_detail, Vector3(side * 1.14, 0.4, z), Vector3(0, deg_to_rad(90), 0))
            var bead_ring := TorusMesh.new()
            bead_ring.inner_radius = 0.267
            bead_ring.outer_radius = 0.276
            bead_ring.rings = 6
            bead_ring.ring_segments = 28
            _car_piece(parent, "Tyre_Rim_Protection_Bead", bead_ring, graphite, Vector3(side * 1.145, 0.4, z), Vector3(0, deg_to_rad(90), 0))
        # Door handles and side air outlets.
        var handle := BoxMesh.new()
        handle.size = Vector3(0.025, 0.045, 0.19)
        _car_piece(parent, "Flush_Door_Handle", handle, chrome_detail, Vector3(side * 0.947, 0.76, 0.28))
        var vent := BoxMesh.new()
        vent.size = Vector3(0.035, 0.19, 0.42)
        _car_piece(parent, "Side_Air_Outlet", vent, graphite, Vector3(side * 0.955, 0.61, 0.92))
        for slat in range(3):
            var vent_slat := BoxMesh.new()
            vent_slat.size = Vector3(0.045, 0.018, 0.31)
            _car_piece(parent, "Side_Vent_Slat", vent_slat, chrome_detail, Vector3(side * 0.98, 0.57 + float(slat) * 0.055, 0.92))
        var mirror_glass := SphereMesh.new()
        mirror_glass.radius = 0.07
        mirror_glass.height = 0.07
        _car_piece(parent, "Mirror_Reflector", mirror_glass, chrome_detail, Vector3(side * 0.99, 1.12, -0.68))
        # Slim door shut-lines and rocker trim.
        var door_line := BoxMesh.new()
        door_line.size = Vector3(0.012, 0.012, 1.05)
        _car_piece(parent, "Door_Panel_Gap", door_line, graphite, Vector3(side * 0.951, 0.69, 0.12))
        var sill := BoxMesh.new()
        sill.size = Vector3(0.045, 0.07, 2.3)
        _car_piece(parent, "Lower_Sill_Trim", sill, chrome_detail, Vector3(side * 0.99, 0.34, 0.0))

    # Front grille texture, lower intakes, hood washers and rear diffuser fins.
    for x in [-0.28, -0.14, 0.0, 0.14, 0.28]:
        var grille_bar := BoxMesh.new()
        grille_bar.size = Vector3(0.025, 0.11, 0.018)
        _car_piece(parent, "Front_Grille_Vertical_Slat", grille_bar, chrome_detail, Vector3(x, 0.62, -1.982))
    for side in [-1.0, 1.0]:
        var intake := BoxMesh.new()
        intake.size = Vector3(0.42, 0.11, 0.025)
        _car_piece(parent, "Front_Bumper_Intake", intake, rubber_detail, Vector3(side * 0.68, 0.48, -1.965))
        var rear_fin := BoxMesh.new()
        rear_fin.size = Vector3(0.055, 0.14, 0.28)
        _car_piece(parent, "Diffuser_Vertical_Fin", rear_fin, graphite, Vector3(side * 0.48, 0.31, 1.89))
    for i in range(4):
        var hood_vent := BoxMesh.new()
        hood_vent.size = Vector3(0.055, 0.018, 0.25)
        _car_piece(parent, "Bonnet_Heat_Extractor", hood_vent, graphite, Vector3(-0.34 + float(i) * 0.22, 0.94, -1.16))
    for x in [-0.52, -0.26, 0.0, 0.26, 0.52]:
        var rear_grille := BoxMesh.new()
        rear_grille.size = Vector3(0.025, 0.12, 0.02)
        _car_piece(parent, "Rear_Diffuser_Fin", rear_grille, chrome_detail, Vector3(x, 0.36, 1.995))

    # Twin brushed-metal exhaust tips, rear undertray and aerodynamic strakes.
    var exhaust_mat := StandardMaterial3D.new()
    exhaust_mat.albedo_color = Color("#8e9aa4")
    exhaust_mat.metallic = 0.96
    exhaust_mat.roughness = 0.22
    for side in [-1.0, 1.0]:
        var exhaust := CylinderMesh.new()
        exhaust.top_radius = 0.085
        exhaust.bottom_radius = 0.085
        exhaust.height = 0.22
        _car_piece(parent, "Polished_Exhaust_Tip", exhaust, exhaust_mat, Vector3(side * 0.48, 0.43, 2.02), Vector3(PI * 0.5, 0, 0))
        var inner_pipe := CylinderMesh.new()
        inner_pipe.top_radius = 0.052
        inner_pipe.bottom_radius = 0.052
        inner_pipe.height = 0.018
        _car_piece(parent, "Exhaust_Inner_Dark_Core", inner_pipe, graphite, Vector3(side * 0.48, 0.43, 2.135), Vector3(PI * 0.5, 0, 0))
    var undertray := BoxMesh.new()
    undertray.size = Vector3(1.55, 0.055, 2.7)
    _car_piece(parent, "Flat_Aerodynamic_Undertray", undertray, graphite, Vector3(0, 0.32, 0.05))
    for fin_index in range(7):
        var strake := BoxMesh.new()
        strake.size = Vector3(0.035, 0.10, 0.55)
        _car_piece(parent, "Underfloor_Aero_Strake", strake, graphite, Vector3(-0.72 + fin_index * 0.24, 0.28, 0.92))

    # Cockpit: steering wheel, centre console, instrument cluster and seat bolsters.
    var steering_ring := TorusMesh.new()
    steering_ring.inner_radius = 0.025
    steering_ring.outer_radius = 0.17
    _car_piece(parent, "Cockpit_Steering_Wheel", steering_ring, cabin_dark, Vector3(0.0, 1.13, -0.54), Vector3(PI * 0.5, 0, 0))
    var steering_column := CylinderMesh.new()
    steering_column.top_radius = 0.035
    steering_column.bottom_radius = 0.035
    steering_column.height = 0.22
    _car_piece(parent, "Steering_Column", steering_column, graphite, Vector3(0.0, 1.05, -0.54), Vector3(PI * 0.5, 0, 0))
    var centre_console := BoxMesh.new()
    centre_console.size = Vector3(0.22, 0.12, 0.65)
    _car_piece(parent, "Centre_Console", centre_console, cabin_dark, Vector3(0, 1.02, 0.03))
    var instrument := BoxMesh.new()
    instrument.size = Vector3(0.46, 0.12, 0.035)
    _car_piece(parent, "Digital_Instrument_Cluster", instrument, graphite, Vector3(0, 1.19, -0.76))
    for side in [-1.0, 1.0]:
        var bolster := BoxMesh.new()
        bolster.size = Vector3(0.09, 0.42, 0.48)
        _car_piece(parent, "Seat_Side_Bolster", bolster, cabin_dark, Vector3(side * 0.34, 1.0, 0.28))

func _car_piece(parent: Node3D, label: String, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> void:
    var p := MeshInstance3D.new()
    p.name = label
    p.mesh = mesh
    p.material_override = mat
    p.position = pos
    p.rotation = rot
    parent.add_child(p)

func _build_detailed_rival_car(rival: Node3D, paint: StandardMaterial3D, style: int) -> void:
    var dark := StandardMaterial3D.new()
    dark.albedo_color = Color("#101820")
    dark.metallic = 0.35
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color("#172d3b")
    glass.metallic = 0.5
    glass.roughness = 0.12
    var chrome := StandardMaterial3D.new()
    chrome.albedo_color = Color("#b8c2ca")
    chrome.metallic = 0.9
    var head := StandardMaterial3D.new()
    head.albedo_color = Color("#eaf4ff")
    head.emission_enabled = true
    head.emission = Color("#cce6ff")
    head.emission_energy_multiplier = 1.2
    var tail := StandardMaterial3D.new()
    tail.albedo_color = Color("#c51f2b")
    tail.emission_enabled = true
    tail.emission = Color("#9b0710")
    tail.emission_energy_multiplier = 0.8

    var body := _make_rounded_loft([
        Vector4(0.70, 0.62, 0.22, -1.98),
        Vector4(0.90, 0.63, 0.29, -1.70),
        Vector4(0.97, 0.65, 0.31, -1.18),
        Vector4(0.94, 0.66, 0.31, -0.52),
        Vector4(0.94, 0.66, 0.31, 0.68),
        Vector4(0.96, 0.65, 0.30, 1.36),
        Vector4(0.86, 0.63, 0.26, 1.78),
        Vector4(0.67, 0.61, 0.19, 1.98)
    ], 24)
    _car_piece(rival, "Sculpted_Continuous_Body", body, paint, Vector3.ZERO)
    var hood := _make_rounded_loft([
        Vector4(0.62, 0.87, 0.045, -1.82),
        Vector4(0.79, 0.89, 0.055, -1.45),
        Vector4(0.78, 0.90, 0.055, -1.02),
        Vector4(0.70, 0.89, 0.045, -0.72)
    ], 20)
    _car_piece(rival, "Curved_Bonnet", hood, paint, Vector3.ZERO)
    var deck := _make_rounded_loft([
        Vector4(0.65, 0.87, 0.045, 1.12),
        Vector4(0.79, 0.89, 0.055, 1.48),
        Vector4(0.69, 0.87, 0.045, 1.82)
    ], 20)
    _car_piece(rival, "Rounded_Rear_Deck", deck, paint, Vector3.ZERO)
    var cabin := _make_rounded_loft([
        Vector4(0.58, 1.12, 0.08, -0.94),
        Vector4(0.68, 1.22, 0.28, -0.62),
        Vector4(0.70, 1.28, 0.36, -0.22),
        Vector4(0.69, 1.28, 0.36, 0.38),
        Vector4(0.58, 1.16, 0.20, 0.82)
    ], 20)
    _car_piece(rival, "Curved_Glass_Cabin", cabin, glass, Vector3.ZERO)
    var roof := _make_rounded_loft([
        Vector4(0.52, 1.48, 0.045, -0.42),
        Vector4(0.58, 1.50, 0.055, -0.12),
        Vector4(0.56, 1.50, 0.055, 0.22),
        Vector4(0.49, 1.46, 0.04, 0.45)
    ], 20)
    _car_piece(rival, "Curved_Roof", roof, paint, Vector3.ZERO)
    var splitter := BoxMesh.new()
    splitter.size = Vector3(1.98, 0.1, 0.34)
    _car_piece(rival, "Front_Splitter", splitter, dark, Vector3(0, 0.39, -1.91))
    var grille := BoxMesh.new()
    grille.size = Vector3(0.82, 0.16, 0.05)
    _car_piece(rival, "Front_Grille", grille, dark, Vector3(0, 0.61, -1.95))
    var diffuser := BoxMesh.new()
    diffuser.size = Vector3(1.75, 0.16, 0.3)
    _car_piece(rival, "Rear_Diffuser", diffuser, dark, Vector3(0, 0.38, 1.91))
    for side in [-1.0, 1.0]:
        var lamp := BoxMesh.new()
        lamp.size = Vector3(0.42, 0.13, 0.07)
        _car_piece(rival, "LED_Headlamp", lamp, head, Vector3(side * 0.62, 0.76, -1.94))
        var rear := BoxMesh.new()
        rear.size = Vector3(0.48, 0.13, 0.07)
        _car_piece(rival, "LED_Tail_Lamp", rear, tail, Vector3(side * 0.61, 0.76, 1.94))
        var skirt := BoxMesh.new()
        skirt.size = Vector3(0.12, 0.2, 2.7)
        _car_piece(rival, "Side_Skirt", skirt, dark, Vector3(side * 0.94, 0.42, 0))
        var mirror := BoxMesh.new()
        mirror.size = Vector3(0.2, 0.13, 0.25)
        _car_piece(rival, "Wing_Mirror", mirror, paint, Vector3(side * 0.79, 1.12, -0.69))
        for z in [-1.28, 1.28]:
            var tyre := CylinderMesh.new()
            tyre.top_radius = 0.39
            tyre.bottom_radius = 0.39
            tyre.height = 0.28
            _car_piece(rival, "Performance_Tyre", tyre, dark, Vector3(side * 0.96, 0.4, z), Vector3(0, 0, PI * 0.5))
            var rim := CylinderMesh.new()
            rim.top_radius = 0.235
            rim.bottom_radius = 0.235
            rim.height = 0.3
            _car_piece(rival, "Alloy_Rim", rim, chrome, Vector3(side * 1.0, 0.4, z), Vector3(0, 0, PI * 0.5))
            var hub := CylinderMesh.new()
            hub.top_radius = 0.075
            hub.bottom_radius = 0.075
            hub.height = 0.315
            _car_piece(rival, "Wheel_Hub", hub, dark, Vector3(side * 1.01, 0.4, z), Vector3(0, 0, PI * 0.5))
    var spoiler := BoxMesh.new()
    spoiler.size = Vector3(1.45, 0.08, 0.18)
    _car_piece(rival, "Rear_Spoiler", spoiler, dark, Vector3(0, 1.25, 1.83))
    var stripe := BoxMesh.new()
    stripe.size = Vector3(0.13, 0.025, 1.45)
    var stripe_mat := StandardMaterial3D.new()
    stripe_mat.albedo_color = [Color("#f4f4f4"), Color("#111111"), Color("#f0b323"), Color("#36b7d9")][style % 4]
    _car_piece(rival, "Roof_Stripe", stripe, stripe_mat, Vector3(0, 1.56, 0))

    # Distinct aerodynamic silhouettes per rival: not merely different paint.
    if style % 4 == 0:
        var wing_blade := BoxMesh.new()
        wing_blade.size = Vector3(1.82, 0.13, 0.30)
        _car_piece(rival, "GT_Wide_Aero_Wing", wing_blade, dark, Vector3(0, 1.31, 1.86))
        for side in [-1.0, 1.0]:
            var endplate := BoxMesh.new()
            endplate.size = Vector3(0.08, 0.25, 0.32)
            _car_piece(rival, "GT_Wing_Endplate", endplate, dark, Vector3(side * 0.88, 1.25, 1.86))
    elif style % 4 == 1:
        var scoop := _make_rounded_loft([
            Vector4(0.16, 1.54, 0.035, -0.35),
            Vector4(0.22, 1.66, 0.06, -0.05),
            Vector4(0.20, 1.64, 0.05, 0.28)
        ], 12)
        _car_piece(rival, "Raised_Roof_Air_Scoop", scoop, dark, Vector3.ZERO)
        var front_lip := BoxMesh.new()
        front_lip.size = Vector3(2.08, 0.08, 0.44)
        _car_piece(rival, "Extended_Front_Lip", front_lip, dark, Vector3(0, 0.32, -2.02))
    elif style % 4 == 2:
        for side in [-1.0, 1.0]:
            var vent := BoxMesh.new()
            vent.size = Vector3(0.36, 0.045, 0.52)
            _car_piece(rival, "Bonnet_Heat_Extractor", vent, dark, Vector3(side * 0.43, 0.925, -1.18), Vector3(deg_to_rad(-8), 0, 0))
            var flare := _make_rounded_loft([
                Vector4(0.12, 0.58, 0.08, -0.48),
                Vector4(0.16, 0.68, 0.10, 0.0),
                Vector4(0.12, 0.58, 0.08, 0.48)
            ], 12)
            _car_piece(rival, "Widebody_Fender_Flare", flare, paint, Vector3(side * 0.92, 0, 1.25))
    else:
        for side in [-1.0, 1.0]:
            var blade := BoxMesh.new()
            blade.size = Vector3(0.10, 0.32, 1.12)
            _car_piece(rival, "Carbon_Side_Aero_Blade", blade, dark, Vector3(side * 0.99, 0.48, 0.35), Vector3(deg_to_rad(-8), 0, 0))
        var diffuser_fin := BoxMesh.new()
        diffuser_fin.size = Vector3(0.06, 0.22, 0.38)
        for fin in range(5):
            _car_piece(rival, "Rear_Diffuser_Vertical_Fin", diffuser_fin, dark, Vector3(-0.62 + fin * 0.31, 0.31, 1.98))

    _add_precision_details(rival)
    _add_signature_lighting(rival)

func _add_signature_lighting(parent: Node3D) -> void:
    var led_white := StandardMaterial3D.new()
    led_white.albedo_color = Color("#e9f5ff")
    led_white.emission_enabled = true
    led_white.emission = Color("#b9e2ff")
    led_white.emission_energy_multiplier = 2.1
    var led_red := StandardMaterial3D.new()
    led_red.albedo_color = Color("#ff2638")
    led_red.emission_enabled = true
    led_red.emission = Color("#ff071c")
    led_red.emission_energy_multiplier = 2.4
    var amber := StandardMaterial3D.new()
    amber.albedo_color = Color("#ffad35")
    amber.emission_enabled = true
    amber.emission = Color("#ff8a16")
    amber.emission_energy_multiplier = 1.4
    var dark := StandardMaterial3D.new()
    dark.albedo_color = Color("#10151a")
    dark.metallic = 0.42
    # Layered front light signatures and separate amber indicator strips.
    for side in [-1.0, 1.0]:
        var main_lamp := BoxMesh.new()
        main_lamp.size = Vector3(0.34, 0.045, 0.035)
        _car_piece(parent, "Front_LED_Signature", main_lamp, led_white, Vector3(side * 0.63, 0.79, -1.975), Vector3(0, 0, side * deg_to_rad(-7)))
        var lower_lamp := BoxMesh.new()
        lower_lamp.size = Vector3(0.23, 0.025, 0.025)
        _car_piece(parent, "Lower_DRL_Strip", lower_lamp, led_white, Vector3(side * 0.72, 0.53, -1.982))
        var indicator := BoxMesh.new()
        indicator.size = Vector3(0.12, 0.035, 0.025)
        _car_piece(parent, "Amber_Front_Indicator", indicator, amber, Vector3(side * 0.86, 0.72, -1.91))
        var rear_outer := BoxMesh.new()
        rear_outer.size = Vector3(0.47, 0.12, 0.045)
        _car_piece(parent, "Rear_Lamp_Housing", rear_outer, dark, Vector3(side * 0.62, 0.77, 1.96))
        var rear_led := BoxMesh.new()
        rear_led.size = Vector3(0.43, 0.055, 0.052)
        _car_piece(parent, "Rear_LED_Light_Bar", rear_led, led_red, Vector3(side * 0.62, 0.78, 1.985))
        var rear_indicator := BoxMesh.new()
        rear_indicator.size = Vector3(0.13, 0.035, 0.03)
        _car_piece(parent, "Amber_Rear_Indicator", rear_indicator, amber, Vector3(side * 0.88, 0.77, 1.965))
    var center_bar := BoxMesh.new()
    center_bar.size = Vector3(0.72, 0.035, 0.035)
    _car_piece(parent, "Continuous_Centre_Brake_Light", center_bar, led_red, Vector3(0, 0.78, 1.985))

func _race_position() -> int:
    var place := 1
    for rival in race_opponents:
        if float(rival.distance) > race_distance:
            place += 1
    return place

func _finish_race() -> void:
    race_finished = true
    race_started = false
    if car is RigidBody3D:
        (car as RigidBody3D).freeze = true
    var result := results_panel.find_child("ResultText", true, false) as Label
    if result != null:
        result.text = "POSITION %d / 5\nTIME %02d:%05.2f\nDISTANCE 1,200 m" % [_race_position(), int(race_time / 60.0), fmod(race_time, 60.0)]
    results_panel.visible = true
    race_controls.visible = false

func _show_notice(heading: String, message: String) -> void:
    var dialog := AcceptDialog.new()
    dialog.title = heading
    dialog.dialog_text = message
    dialog.ok_button_text = "GOT IT"
    root_ui.add_child(dialog)
    dialog.confirmed.connect(dialog.queue_free)
    dialog.canceled.connect(dialog.queue_free)
    dialog.popup_centered(Vector2i(520, 220))

func show_home() -> void:
    screen = "home"
    race_active = false
    race_started = false
    race_finished = false
    if results_panel != null:
        results_panel.visible = false
    if car is RigidBody3D:
        (car as RigidBody3D).freeze = true
    home_panel.visible = true
    garage_panel.visible = false
    race_controls.visible = false
    _show_world_hud(false)
    _restore_camera()

func show_garage() -> void:
    screen = "garage"
    garage_rotation_enabled = true
    race_active = false
    if car is RigidBody3D:
        (car as RigidBody3D).freeze = true
    home_panel.visible = false
    garage_panel.visible = true
    race_controls.visible = false
    _show_world_hud(false)
    focus_part("FULL CAR")


func _begin_free_drive() -> void:
    screen = "free_drive"
    home_panel.visible = false
    garage_panel.visible = false
    race_controls.visible = true
    results_panel.visible = false
    _show_world_hud(false)
    if free_drive_root == null or not is_instance_valid(free_drive_root):
        _build_open_world()
    free_drive_time = 0.0
    race_countdown = 3.0
    race_started = false
    race_finished = false
    if car is RigidBody3D:
        var body := car as RigidBody3D
        body.freeze = true
        body.linear_velocity = Vector3.ZERO
        body.angular_velocity = Vector3.ZERO
        body.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, track_y + 0.64, 0))
    countdown_label.text = "3"
    _restore_camera()


func _build_open_world() -> void:
    free_drive_root = Node3D.new()
    free_drive_root.name = "ApexSim_Open_World"
    world.add_child(free_drive_root)
    var ground_body := StaticBody3D.new()
    var ground_collision := CollisionShape3D.new()
    var ground_shape := BoxShape3D.new()
    ground_shape.size = Vector3(420, 1.0, 420)
    ground_collision.shape = ground_shape
    ground_collision.position.y = -0.5
    ground_body.add_child(ground_collision)
    free_drive_root.add_child(ground_body)
    var ground := MeshInstance3D.new()
    var ground_mesh := PlaneMesh.new()
    ground_mesh.size = Vector2(420, 420)
    ground.mesh = ground_mesh
    var grass := StandardMaterial3D.new()
    grass.albedo_color = Color("#456747")
    grass.roughness = 1.0
    ground.material_override = grass
    ground.position.y = -0.02
    free_drive_root.add_child(ground)

    var asphalt := StandardMaterial3D.new()
    asphalt.albedo_color = Color("#34383d")
    asphalt.roughness = 0.94
    var pavement_mat := StandardMaterial3D.new()
    pavement_mat.albedo_color = Color("#9da3a4")
    var marking := StandardMaterial3D.new()
    marking.albedo_color = Color("#eee8d4")
    var streets := [-90.0, -45.0, 0.0, 45.0, 90.0]
    for axis in ["x", "z"]:
        for offset in streets:
            var road := StaticBody3D.new()
            var visual := MeshInstance3D.new()
            var mesh := BoxMesh.new()
            mesh.size = Vector3(420, 0.12, 13) if axis == "x" else Vector3(13, 0.12, 420)
            visual.mesh = mesh
            visual.material_override = asphalt
            visual.position = Vector3(0, 0.02, offset) if axis == "x" else Vector3(offset, 0.02, 0)
            road.add_child(visual)
            var collision := CollisionShape3D.new()
            var shape := BoxShape3D.new()
            shape.size = mesh.size
            collision.shape = shape
            collision.position = visual.position
            road.add_child(collision)
            free_drive_root.add_child(road)
            for side in [-1.0, 1.0]:
                var sidewalk := MeshInstance3D.new()
                var walk_mesh := BoxMesh.new()
                walk_mesh.size = Vector3(420, 0.2, 1.8) if axis == "x" else Vector3(1.8, 0.2, 420)
                sidewalk.mesh = walk_mesh
                sidewalk.material_override = pavement_mat
                sidewalk.position = Vector3(0, 0.12, offset + side * 7.4) if axis == "x" else Vector3(offset + side * 7.4, 0.12, 0)
                free_drive_root.add_child(sidewalk)
            for d in range(0, 20):
                var dash := MeshInstance3D.new()
                var dash_mesh := BoxMesh.new()
                dash_mesh.size = Vector3(4.2, 0.025, 0.15) if axis == "x" else Vector3(0.15, 0.025, 4.2)
                dash.mesh = dash_mesh
                dash.material_override = marking
                var along := -190.0 + float(d) * 20.0
                dash.position = Vector3(along, 0.095, offset) if axis == "x" else Vector3(offset, 0.095, along)
                free_drive_root.add_child(dash)

    # Neighbourhood blocks with varied building heights and window strips.
    var wall_colors := [Color("#c5b69d"), Color("#9aa8ae"), Color("#b59a83"), Color("#d0c9b8")]
    var glass := StandardMaterial3D.new()
    glass.albedo_color = Color("#45677a")
    glass.metallic = 0.25
    glass.roughness = 0.2
    for bx in range(-2, 3):
        for bz in range(-2, 3):
            if bx == 0 and bz == 0:
                continue
            var center := Vector3(float(bx) * 45.0 + 22.5, 0, float(bz) * 45.0 + 22.5)
            var w := 15.0 + float((bx * 3 + bz * 5 + 30) % 6) * 1.5
            var dep := 15.0 + float((bx * 7 + bz * 2 + 30) % 5) * 1.8
            var h := 5.0 + float((bx * 11 + bz * 7 + 60) % 4) * 2.0
            var building := MeshInstance3D.new()
            var bm := BoxMesh.new()
            bm.size = Vector3(w, h, dep)
            building.mesh = bm
            var wall := StandardMaterial3D.new()
            wall.albedo_color = wall_colors[abs(bx + bz * 2) % wall_colors.size()]
            wall.roughness = 0.9
            building.material_override = wall
            building.position = center + Vector3(0, h * 0.5, 0)
            free_drive_root.add_child(building)
            var roof := MeshInstance3D.new()
            var rm := BoxMesh.new()
            rm.size = Vector3(w + 0.5, 0.3, dep + 0.5)
            roof.mesh = rm
            var roofmat := StandardMaterial3D.new()
            roofmat.albedo_color = Color("#41484d")
            roof.material_override = roofmat
            roof.position = center + Vector3(0, h + 0.15, 0)
            free_drive_root.add_child(roof)
            for side in [-1.0, 1.0]:
                for floor_no in range(1, max(2, int(h / 2.0))):
                    var windows := MeshInstance3D.new()
                    var winmesh := BoxMesh.new()
                    winmesh.size = Vector3(0.08, 0.72, dep * 0.56)
                    windows.mesh = winmesh
                    windows.material_override = glass
                    windows.position = center + Vector3(side * (w * 0.5 + 0.05), float(floor_no) * 1.65, 0)
                    free_drive_root.add_child(windows)

    # Trees and lamp posts give the roads a recognisable open-world streetscape.
    for i in range(28):
        var angle := float(i) * 2.39996
        var radius := 18.0 + float((i * 17) % 135)
        var p := Vector3(cos(angle) * radius, 0, sin(angle) * radius)
        if absf(p.x) < 9.0 or absf(p.z) < 9.0:
            continue
        var trunk := MeshInstance3D.new()
        var tm := CylinderMesh.new()
        tm.top_radius = 0.14
        tm.bottom_radius = 0.22
        tm.height = 2.0
        trunk.mesh = tm
        var bark := StandardMaterial3D.new()
        bark.albedo_color = Color("#60452f")
        trunk.material_override = bark
        trunk.position = p + Vector3(0, 1.0, 0)
        free_drive_root.add_child(trunk)
        var crown := MeshInstance3D.new()
        var cm := SphereMesh.new()
        cm.radius = 1.3
        cm.height = 2.4
        crown.mesh = cm
        var leaves := StandardMaterial3D.new()
        leaves.albedo_color = Color("#28613a")
        crown.material_override = leaves
        crown.position = p + Vector3(0, 2.65, 0)
        free_drive_root.add_child(crown)

    for street_z in streets:
        for side in [-1.0, 1.0]:
            var pole := MeshInstance3D.new()
            var pm := CylinderMesh.new()
            pm.top_radius = 0.05
            pm.bottom_radius = 0.08
            pm.height = 6.5
            pole.mesh = pm
            var metal := StandardMaterial3D.new()
            metal.albedo_color = Color("#59636b")
            pole.material_override = metal
            pole.position = Vector3(side * 8.5, 3.25, street_z + 15.0)
            free_drive_root.add_child(pole)
            var lamp := MeshInstance3D.new()
            var lm := SphereMesh.new()
            lm.radius = 0.2
            lamp.mesh = lm
            var glow := StandardMaterial3D.new()
            glow.albedo_color = Color("#fff0ce")
            glow.emission_enabled = true
            glow.emission = Color("#ffdfa0")
            glow.emission_energy_multiplier = 1.0
            lamp.material_override = glow
            lamp.position = pole.position + Vector3(side * 0.8, 3.0, 0)
            free_drive_root.add_child(lamp)

func show_race() -> void:
    screen = "race"
    home_panel.visible = false
    garage_panel.visible = false
    race_controls.visible = true
    results_panel.visible = false
    _show_world_hud(false)
    _begin_race()

func _show_world_hud(show: bool) -> void:
    if hud_layer != null:
        hud_layer.visible = show

func _restore_camera() -> void:
    if camera == null or car == null:
        return
    camera.current = true
    camera.set_process(false)
    camera.set_physics_process(false)
    var destination := car.to_global(Vector3(5.2, 2.8, 7.2))
    var target := car.global_position + Vector3(0, 0.72, 0)
    camera.global_position = destination
    camera.look_at(target, Vector3.UP)

func focus_part(part: String) -> void:
    selected_part = part
    garage_rotation_enabled = false
    title_label.text = part
    var descriptions := {
        "FULL CAR": "360° overview of your current car. Choose a part to inspect it up close.",
        "WHEELS": "Inspect the tyre and wheel assembly. Better tyres improve grip and cornering.",
        "RIMS": "Inspect the rims. Choose a new rim style in the next customization pass.",
        "ENGINE": "Engine upgrades increase acceleration and power delivery.",
        "EXHAUST": "Exhaust upgrades change the rear appearance and are planned for the next pass.",
        "BOOST": "Boost upgrades add extra acceleration potential and are planned for the next pass.",
        "PAINT": "Choose a body colour while viewing the complete car."
    }
    detail_label.text = descriptions.get(part, "Select an upgrade.")
    _move_camera_to_part(part)

func _garage_view(view: String) -> void:
    if car == null or camera == null:
        return
    garage_rotation_enabled = false
    var target := car.global_position + Vector3(0, 0.85, 0)
    var offset := Vector3(0, 2.4, 6.8)
    match view:
        "FRONT VIEW":
            offset = Vector3(0, 2.0, -6.8)
        "SIDE VIEW":
            offset = Vector3(6.8, 2.0, 0)
        "REAR VIEW":
            offset = Vector3(0, 2.0, 6.8)
        "CABIN VIEW":
            target = car.to_global(Vector3(0, 1.18, -0.1))
            offset = Vector3(0.0, 1.45, -2.1)
    var destination := car.to_global(offset) if view != "SIDE VIEW" else car.to_global(offset)
    var tween := create_tween()
    tween.set_parallel(true)
    tween.tween_property(camera, "global_position", destination, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    tween.tween_callback(func(): camera.look_at(target, Vector3.UP)).set_delay(0.48)

func _move_camera_to_part(part: String) -> void:
    if camera == null or car == null:
        return
    camera.set_process(false)
    camera.set_physics_process(false)
    var target := car.global_position + Vector3(0, 1.0, 0)
    var local_camera := Vector3(4.8, 2.4, 5.8)
    match part:
        "WHEELS", "RIMS":
            target = car.to_global(Vector3(-0.82, -0.12, 1.42))
            local_camera = Vector3(2.0, 0.9, 2.1)
        "ENGINE":
            target = car.to_global(Vector3(0, 0.55, -0.75))
            local_camera = Vector3(1.8, 1.1, -2.6)
        "EXHAUST":
            target = car.to_global(Vector3(0, 0.0, 1.6))
            local_camera = Vector3(1.8, 0.8, 2.5)
        "BOOST":
            target = car.to_global(Vector3(0, 0.45, 0.0))
            local_camera = Vector3(2.5, 1.1, 2.8)
        "PAINT":
            target = car.global_position + Vector3(0, 0.8, 0)
            local_camera = Vector3(4.8, 2.4, 5.8)
        _:
            target = car.global_position + Vector3(0, 0.65, 0)
            local_camera = Vector3(5.8, 2.6, 6.5)
    var destination := car.to_global(local_camera)
    var tween := create_tween()
    tween.set_parallel(true)
    tween.tween_property(camera, "global_position", destination, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    tween.tween_callback(func(): camera.look_at(target, Vector3.UP)).set_delay(0.52)

func _upgrade_selected() -> void:
    match selected_part:
        "WHEELS", "RIMS":
            upgrade["grip"] = minf(float(upgrade.grip) + 0.08, 2.0)
        "ENGINE":
            upgrade["power"] = minf(float(upgrade.power) + 900.0, 15000.0)
        "BOOST":
            upgrade["boost"] = minf(float(upgrade.boost) + 1.0, 5.0)
        _:
            upgrade["brakes"] = minf(float(upgrade.brakes) + 500.0, 18000.0)
    if car != null and car.has_method("apply_vehicle_settings"):
        car.apply_vehicle_settings({"id":"apex_custom", "power":upgrade.power, "grip":upgrade.grip, "brakes":upgrade.brakes})
    detail_label.text = "UPGRADE INSTALLED\nPower: %d N\nGrip: %.2f\nBrakes: %d N" % [int(upgrade.power), upgrade.grip, int(upgrade.brakes)]

func _next_paint() -> void:
    paint_index = (paint_index + 1) % paints.size()
    if car == null:
        return
    _paint_car(car, paints[paint_index])
    detail_label.text = "BODY PAINT: " + paint_names[paint_index]

func _paint_car(node: Node, color: Color) -> void:
    if node is MeshInstance3D:
        var mesh_node := node as MeshInstance3D
        var mesh_name := mesh_node.name.to_lower()
        if not (mesh_name.contains("wheel") or mesh_name.contains("tyre") or mesh_name.contains("tire") or mesh_name.contains("rim")):
            var material := StandardMaterial3D.new()
            material.albedo_color = color
            material.metallic = 0.62
            material.roughness = 0.28
            mesh_node.material_override = material
    for child in node.get_children():
        _paint_car(child, color)


func _track_curvature(distance: float) -> float:
    var angle := -PI * 0.5 + (distance / track_length) * TAU
    var a2 := track_radius_x * track_radius_x
    var b2 := track_radius_z * track_radius_z
    var denominator := pow(a2 * sin(angle) * sin(angle) + b2 * cos(angle) * cos(angle), 1.5)
    return (track_radius_x * track_radius_z) / maxf(denominator, 0.001)

func _player_lane_offset() -> float:
    if car == null:
        return 0.0
    var center := _track_point(race_distance)
    var angle := -PI * 0.5 + (race_distance / track_length) * TAU
    var tangent := Vector3(-track_radius_x * sin(angle), 0.0, track_radius_z * cos(angle)).normalized()
    var lateral := Vector3(-tangent.z, 0.0, tangent.x)
    return clampf((car.global_position - center).dot(lateral), -5.5, 5.5)

func _pick_ai_lane(rival_index: int, rival: Dictionary) -> float:
    var choices := [-4.6, 0.0, 4.6]
    var best_lane := float(rival.lane)
    var best_score := -INF
    var gap_to_player := absf(float(rival.distance) - race_distance)
    var player_lane := _player_lane_offset()
    for candidate in choices:
        var score := randf_range(-0.35, 0.35)
        if gap_to_player < 38.0:
            score += absf(candidate - player_lane) * 0.85
            if absf(candidate - player_lane) < 2.1:
                score -= 8.0
        for other_index in range(race_opponents.size()):
            if other_index == rival_index:
                continue
            var other: Dictionary = race_opponents[other_index]
            if absf(float(other.distance) - float(rival.distance)) < 13.0:
                score += minf(absf(candidate - float(other.lane)), 5.0) * 0.7
                if absf(candidate - float(other.lane)) < 1.9:
                    score -= 7.0
        if score > best_score:
            best_score = score
            best_lane = candidate
    return best_lane

func _update_rival_ai(delta: float) -> void:
    for i in range(race_opponents.size()):
        var rival: Dictionary = race_opponents[i]
        var distance := float(rival.distance)
        var curve := _track_curvature(distance)
        var base_speed := float(rival.base_speed)
        var skill := float(rival.skill)
        # AI eases off in tighter corners, then accelerates on exit.
        var corner_factor := clampf(1.0 - curve * (4.8 - skill * 1.2), 0.68, 0.96)
        var target_speed := base_speed * corner_factor
        var gap := distance - race_distance
        var near_player := absf(gap) < 34.0
        if near_player:
            rival.decision_timer = float(rival.decision_timer) - delta
            if float(rival.decision_timer) <= 0.0:
                rival.target_lane = _pick_ai_lane(i, rival)
                rival.decision_timer = 1.0 + (1.0 - skill) * 1.4
            # Defend when ahead; seek a clear passing lane when behind.
            if gap > 0.0 and gap < 18.0:
                target_speed *= 0.96
            elif gap < 0.0 and gap > -24.0:
                target_speed *= 1.035
        else:
            rival.decision_timer = maxf(0.0, float(rival.decision_timer) - delta)
            if float(rival.decision_timer) <= 0.0:
                rival.target_lane = choices_lane_for_index(i)
                rival.decision_timer = 2.5
        rival.speed = move_toward(float(rival.speed), target_speed, (5.0 + skill * 3.0) * delta)
        rival.lane = move_toward(float(rival.lane), float(rival.target_lane), (1.4 + skill * 0.8) * delta)
        rival.braking = curve > 0.026
        rival.distance = distance + float(rival.speed) * delta
        race_opponents[i] = rival

func choices_lane_for_index(index: int) -> float:
    return [-4.6, 0.0, 4.6][index % 3]

func _setup_engine_audio() -> void:
    engine_audio = AudioStreamPlayer.new()
    engine_audio.name = "ApexSim_Procedural_Engine_Audio"
    engine_audio.bus = "Master"
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = 22050.0
    generator.buffer_length = 0.18
    engine_audio.stream = generator
    add_child(engine_audio)
    engine_audio.play()
    engine_audio_playback = engine_audio.get_stream_playback() as AudioStreamGeneratorPlayback

func _update_engine_audio(delta: float) -> void:
    if engine_audio_playback == null or car == null:
        return
    var rpm := float(car.get("engine_rpm")) if "engine_rpm" in car else 950.0
    var throttle := float(car.get("throttle_input")) if "throttle_input" in car else 0.0
    var frames := mini(engine_audio_playback.get_frames_available(), int(22050.0 * delta) + 180)
    for i in range(frames):
        var fundamental := clampf(rpm / 60.0 * 2.0, 28.0, 250.0)
        var amplitude := 0.035 + throttle * 0.095
        if screen == "garage":
            amplitude = 0.025
        var sample := sin(engine_audio_phase) * 0.62 + sin(engine_audio_phase * 2.0) * 0.24 + sin(engine_audio_phase * 3.0) * 0.10
        sample += sin(engine_audio_phase * 0.5) * 0.08
        var value := clampf(sample * amplitude, -0.22, 0.22)
        engine_audio_playback.push_frame(Vector2(value, value))
        engine_audio_phase = fmod(engine_audio_phase + TAU * fundamental / 22050.0, TAU)

func _process(delta: float) -> void:
    if screen == "garage" and car != null and garage_rotation_enabled:
        car.rotate_y(delta * 0.24)
    _update_engine_audio(delta)
    if camera != null and car != null and (screen == "race" or screen == "free_drive") and race_started and not race_finished:
        var chase_position := car.to_global(Vector3(0.0, 3.8, 8.6))
        camera.global_position = camera.global_position.lerp(chase_position, 1.0 - exp(-5.0 * delta))
        var look_target := car.global_position + car.global_basis * Vector3(0.0, 0.72, -4.8)
        camera.look_at(look_target, Vector3.UP)
    if (screen != "race" and screen != "free_drive") or race_finished:
        return
    if not race_started:
        race_countdown -= delta
        var count := ceili(race_countdown)
        countdown_label.text = "GO!" if count <= 0 else str(count)
        if race_countdown <= 0.0:
            race_started = true
            countdown_label.text = ""
            if car is RigidBody3D:
                (car as RigidBody3D).freeze = false
        return
    if car == null:
        return
    race_time += delta
    var speed := float(car.get("speed_kmh")) if "speed_kmh" in car else 0.0
    if screen == "free_drive":
        free_drive_time += delta
        speed_label.text = "%03d km/h     FREE DRIVE" % int(speed)
        race_info_label.text = "OPEN WORLD  •  %02d:%05.2f" % [int(free_drive_time / 60.0), fmod(free_drive_time, 60.0)]
        return
    race_distance += maxf(0.0, speed / 3.6) * delta
    _update_rival_ai(delta)
    for rival in race_opponents:
        var rival_node := rival.node as Node3D
        if is_instance_valid(rival_node):
            var rival_distance := float(rival.distance)
            var angle := -PI * 0.5 + (rival_distance / track_length) * TAU
            var tangent := Vector3(-track_radius_x * sin(angle), 0, track_radius_z * cos(angle)).normalized()
            rival_node.global_position = _track_point(rival_distance, float(rival.lane)) + Vector3(0, 0.62, 0)
            rival_node.global_basis = Basis.looking_at(tangent, Vector3.UP)
    speed_label.text = "%03d km/h     GEAR %d" % [int(speed), int(car.get("current_gear")) if "current_gear" in car else 1]
    race_info_label.text = "POSITION %d/5  •  %d / 1200 m  •  %02d:%05.2f" % [_race_position(), int(race_distance), int(race_time / 60.0), fmod(race_time, 60.0)]
    if race_distance >= race_target_distance:
        _finish_race()
