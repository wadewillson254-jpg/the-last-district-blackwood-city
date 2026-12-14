extends RigidBody3D
class_name ApexMobileCar

# Mobile-first prototype controller. Local forward is -Z.
@export var max_engine_force_n: float = 8200.0
@export var max_brake_force_n: float = 12500.0
@export var max_steer_angle_deg: float = 29.0
@export var wheel_radius_m: float = 0.34
@export var suspension_rest_m: float = 0.34
@export var spring_rate_n_m: float = 36000.0
@export var damper_rate_n_s_m: float = 4300.0
@export var downforce_coefficient: float = 2.1
@export var air_density: float = 1.225

var throttle_input := 0.0
var brake_input := 0.0
var steer_input := 0.0
var handbrake_input := 0.0
var speed_kmh := 0.0
var engine_rpm := 950.0
var current_gear := 1
var gear_ratios := [3.20, 2.15, 1.55, 1.20, 0.98, 0.82]
var final_drive := 3.60
var wheel_spin := 0.0
var _shift_cooldown := 0.0
var _wheel_points := [
    Vector3(-0.82, -0.22, -1.42),
    Vector3(0.82, -0.22, -1.42),
    Vector3(-0.82, -0.22, 1.42),
    Vector3(0.82, -0.22, 1.42)
]
var _wheel_compression := [0.0, 0.0, 0.0, 0.0]
var vehicle_id := "sprint"
var _grip_multiplier := 1.0

func _ready() -> void:
    custom_integrator = false
    contact_monitor = true
    max_contacts_reported = 8

func _physics_process(delta: float) -> void:
    throttle_input = Input.get_action_strength("throttle")
    brake_input = Input.get_action_strength("brake")
    steer_input = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
    handbrake_input = Input.get_action_strength("handbrake")
    _shift_cooldown = maxf(0.0, _shift_cooldown - delta)
    if Input.is_action_just_pressed("gear_up"):
        shift_up()
    if Input.is_action_just_pressed("gear_down"):
        shift_down()

    var local_velocity: Vector3 = global_transform.basis.inverse() * linear_velocity
    speed_kmh = linear_velocity.length() * 3.6
    _update_engine(delta, local_velocity)
    _apply_suspension_and_tyre_forces(delta)
    _apply_aero_and_drag()

func _update_engine(delta: float, local_velocity: Vector3) -> void:
    var speed_mps: float = absf(local_velocity.z)
    var ratio: float = gear_ratios[current_gear - 1]
    var wheel_rpm: float = speed_mps / maxf(0.01, wheel_radius_m) * 60.0 / TAU
    var target_rpm: float = maxf(900.0, wheel_rpm * ratio * final_drive)
    engine_rpm = move_toward(engine_rpm, clampf(target_rpm, 900.0, 7600.0), 5200.0 * delta)
    if throttle_input > 0.05:
        engine_rpm = maxf(engine_rpm, 1100.0 + throttle_input * 500.0)
    engine_rpm = minf(engine_rpm, 7400.0)

func _apply_suspension_and_tyre_forces(delta: float) -> void:
    var forward: Vector3 = -global_transform.basis.z
    var right: Vector3 = global_transform.basis.x
    var mass_per_wheel: float = mass * 9.8 / 4.0
    var steer_angle: float = deg_to_rad(max_steer_angle_deg) * steer_input
    for i in range(_wheel_points.size()):
        var local_point: Vector3 = _wheel_points[i]
        var world_point: Vector3 = global_transform * local_point
        var ray_from: Vector3 = world_point + Vector3.UP * 0.12
        var ray_to: Vector3 = world_point - Vector3.UP * 1.65
        var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to)
        query.exclude = [get_rid()]
        var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
        if hit.is_empty():
            _wheel_compression[i] = 0.0
            continue

        var distance: float = ray_from.distance_to(hit.position)
        var compression: float = clampf((suspension_rest_m + 0.12 - distance) / suspension_rest_m, 0.0, 1.0)
        var compression_velocity: float = (compression - float(_wheel_compression[i])) / maxf(delta, 0.0001)
        _wheel_compression[i] = compression
        var spring_force: float = compression * spring_rate_n_m
        var damper_force: float = compression_velocity * damper_rate_n_s_m
        var normal_force: float = clampf(spring_force + damper_force, 0.0, mass_per_wheel * 2.8)
        apply_force(hit.normal * normal_force, hit.position - global_position)

        var is_front: bool = i < 2
        var wheel_forward: Vector3 = forward
        var wheel_right: Vector3 = right
        if is_front:
            wheel_forward = (Basis(Vector3.UP, steer_angle) * forward).normalized()
            wheel_right = (Basis(Vector3.UP, steer_angle) * right).normalized()

        var point_velocity: Vector3 = linear_velocity + angular_velocity.cross(hit.position - global_position)
        var longitudinal_speed: float = point_velocity.dot(wheel_forward)
        var lateral_speed: float = point_velocity.dot(wheel_right)
        var driven: bool = i >= 2
        var drive_force: float = throttle_input * max_engine_force_n * 0.5 if driven else 0.0
        var brake_force: float = brake_input * max_brake_force_n * 0.25
        if handbrake_input > 0.1 and not is_front:
            brake_force = maxf(brake_force, handbrake_input * max_brake_force_n * 0.34)

        var traction_limit: float = normal_force * 1.45 * _grip_multiplier
        var longitudinal_force: float = clampf(drive_force - signf(longitudinal_speed) * brake_force, -traction_limit, traction_limit)
        var lateral_force: float = clampf(-lateral_speed * 1800.0, -traction_limit * 0.92, traction_limit * 0.92)
        apply_force(wheel_forward * longitudinal_force + wheel_right * lateral_force, hit.position - global_position)

func _apply_aero_and_drag() -> void:
    var speed: float = linear_velocity.length()
    if speed < 0.1:
        return
    var drag: Vector3 = -linear_velocity.normalized() * (0.5 * air_density * 0.72 * 2.15 * speed * speed)
    var downforce: Vector3 = -global_transform.basis.y * (downforce_coefficient * speed * speed)
    apply_central_force(drag + downforce)

func shift_up() -> void:
    if _shift_cooldown > 0.0 or current_gear >= gear_ratios.size():
        return
    current_gear += 1
    _shift_cooldown = 0.22
    engine_rpm *= 0.78

func shift_down() -> void:
    if _shift_cooldown > 0.0 or current_gear <= 1:
        return
    current_gear -= 1
    _shift_cooldown = 0.22
    engine_rpm *= 1.18

func apply_vehicle_settings(settings: Dictionary) -> void:
    vehicle_id = str(settings.get("id", "sprint"))
    max_engine_force_n = float(settings.get("power", max_engine_force_n))
    max_brake_force_n = float(settings.get("brakes", max_brake_force_n))
    mass = float(settings.get("weight", mass))
    var grip_multiplier: float = float(settings.get("grip", 1.45)) / 1.45
    _grip_multiplier = clampf(grip_multiplier, 0.8, 1.5)
