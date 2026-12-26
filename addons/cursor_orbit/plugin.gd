# ----------------------------------------------------------------------------------------------------------------------
# CursorOrbit - Keep a picked world point fixed on screen during perspective navigation.
# ----------------------------------------------------------------------------------------------------------------------
@tool
extends EditorPlugin

# Parameters
const ENABLED    := "cursor_orbit_3d/navigation/enabled"           # Enable custom navigation
const ROTATION   := "cursor_orbit_3d/navigation/orbit_sensitivity" # [rad/px] Orbit sensitivity
const ZOOM_STEP  := "cursor_orbit_3d/navigation/zoom_step"         # [-] Distance ratio per notch
const SHOW_PIVOT := "cursor_orbit_3d/navigation/show_pivot"        # Display the pivot marker
const DEFAULTS   := {ENABLED: false, ROTATION: 0.003, ZOOM_STEP: 1.15, SHOW_PIVOT: true}

# State variables
var _dirty  := true  # Rebuild cached geometry references on the next pick

var _camera   : Camera3D              # Editor camera owning the active pivot
var _pivot    := Vector3.ZERO         # [m] World-space orbit center translated with the camera during pans
var _pose     := Transform3D.IDENTITY # [m] Last requested world pose, used to detect native navigation
var _dragging := false                # True while handling a middle-button drag

# Working buffers
var _static_candidates : Array[Node] = [] # Terrain and headless mesh references
var _candidates        : Array[Node] = [] # Broad-phase results for the current ray


# ----------------------------------------------------------------------
# _enter_tree [Godot callback] - Register navigation preferences and input forwarding.
#
# Parameters
#   None.
# State variables read
#   Editor preferences.
# State variables updated
#   Editor forwarding, preferences and signal connections.
# Returns
#   None.
# ----------------------------------------------------------------------
func _enter_tree() -> void:
    set_input_event_forwarding_always_enabled()
    set_force_draw_over_forwarding_enabled()
    var settings := EditorInterface.get_editor_settings()
    for key: String in [ENABLED, ROTATION, ZOOM_STEP, SHOW_PIVOT]:
        var value: Variant = DEFAULTS[key]
        if not settings.has_setting(key):
            settings.set_setting(key, value)
        settings.set_initial_value(key, value, false)
        if key == ROTATION or key == ZOOM_STEP:
            var limits := "0.0002,0.02,0.0001" if key == ROTATION else "1.01,2.0,0.01"
            settings.add_property_info({
                "name": key, "type": TYPE_FLOAT, "hint": PROPERTY_HINT_RANGE, "hint_string": limits
            })
    settings.settings_changed.connect(_reset_navigation)
    scene_changed.connect(_reset_navigation)
    get_tree().node_added.connect(_update_index)
    get_tree().node_removed.connect(_update_index)


# ----------------------------------------------------------------------
# _exit_tree [Godot callback] - Disconnect editor listeners.
#
# Parameters
#   None.
# State variables read
#   None.
# State variables updated
#   Signal connections.
# Returns
#   None.
# ----------------------------------------------------------------------
func _exit_tree() -> void:
    get_tree().node_added.disconnect(_update_index)
    get_tree().node_removed.disconnect(_update_index)
    EditorInterface.get_editor_settings().settings_changed.disconnect(_reset_navigation)


# ----------------------------------------------------------------------
# _reset_navigation - Release the pivot on scene or mode changes.
#
# Parameters
#   _source   Scene root, or null when editor settings change.
# State variables read
#   None.
# State variables updated
#   _camera, _dragging, _dirty and viewport overlays.
# Returns
#   None.
# ----------------------------------------------------------------------
func _reset_navigation(_source: Node = null) -> void:
    _camera   = null
    _dragging = false
    _dirty    = true
    update_overlays()


# ----------------------------------------------------------------------
# _update_index - Invalidate cached candidates when geometry enters or leaves the tree.
#
# Parameters
#   node   Added or removed node.
# State variables read
#   None.
# State variables updated
#   _dirty when a pickable node changes.
# Returns
#   None.
# ----------------------------------------------------------------------
func _update_index(node: Node) -> void:
    if node is MeshInstance3D or node.is_class("Terrain3D"):
        _dirty = true


# ----------------------------------------------------------------------
# _fill_candidates - Reuse terrain references and query the renderer's spatial index.
#
# Parameters
#   camera   Editor camera. From and to are world ray endpoints [m].
# State variables read
#   Edited scene, _dirty and cached terrain or headless geometry.
# State variables updated
#   _static_candidates, _dirty and _candidates (output buffer).
# Returns
#   None.
# ----------------------------------------------------------------------
func _fill_candidates(camera: Camera3D, from: Vector3, to: Vector3) -> void:
    var root     := EditorInterface.get_edited_scene_root()
    var headless := DisplayServer.get_name() == "headless"
    if _dirty:
        _static_candidates.clear()
        if ClassDB.class_exists("Terrain3D") or headless:
            var nodes := root.find_children("*", "Node3D", true, false)
            nodes.append(root)
            for node in nodes:
                if node.is_class("Terrain3D") or (headless and node is MeshInstance3D):
                    _static_candidates.append(node)
        _dirty = false
    _candidates.assign(_static_candidates)
    if not headless:
        for id in RenderingServer.instances_cull_ray(from, to, camera.get_world_3d().scenario):
            var node := instance_from_id(id)
            if node is MeshInstance3D and (root == node or root.is_ancestor_of(node)):
                _candidates.append(node)


# ----------------------------------------------------------------------
# _forward_3d_force_draw_over_viewport [Godot callback] - Mark the active pivot in its own viewport.
#
# Parameters
#   overlay   Editor drawing surface.
# State variables read
#   _camera, _pose, _pivot and marker preference.
# State variables updated
#   Overlay draw commands only.
# Returns
#   None.
# ----------------------------------------------------------------------
func _forward_3d_force_draw_over_viewport(overlay: Control) -> void:
    var settings := EditorInterface.get_editor_settings()
    if not is_instance_valid(_camera) or not settings.get_setting(ENABLED) or not settings.get_setting(SHOW_PIVOT):
        return
    var viewport := _camera.get_viewport()
    if not viewport.get_parent().get_parent().is_ancestor_of(overlay):
        return
    if _camera.projection != Camera3D.PROJECTION_PERSPECTIVE or not _camera.global_transform.is_equal_approx(_pose):
        return
    var center := _camera.unproject_position(_pivot) * overlay.size / viewport.get_visible_rect().size
    var scale  := EditorInterface.get_editor_scale()
    overlay.draw_circle(center, 7.0 * scale, Color(0.03, 0.06, 0.09, 0.8), false, 4.0 * scale, true)
    overlay.draw_circle(center, 7.0 * scale, Color("50e5da"), false, 2.0 * scale, true)
    overlay.draw_circle(center, 2.0 * scale, Color.WHITE, true, -1.0, true)


# ----------------------------------------------------------------------
# _forward_3d_gui_input [Godot callback] - Zoom along the pick ray and orbit around its hit.
#
# Parameters
#   camera   Editor viewport camera
#   event    Viewport input in local pixels
# State variables read
#   Active camera, pose, pivot, drag flag and edited scene.
# State variables updated
#   Wheel steps and plain middle presses pick a new pivot. Orbit keeps it fixed.
#   Shift pans translate the camera and pivot together at the last picked depth.
#   Native navigation or a miss releases the pivot.
# Returns
#   int   Consume only handled navigation events.
# ----------------------------------------------------------------------
func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
    if not event is InputEventMouse or not EditorInterface.get_editor_settings().get_setting(ENABLED):
        return AFTER_GUI_INPUT_PASS
    # Preview cameras belong to the scene, unlike the editor viewport's own child.
    if (camera.get_parent() != camera.get_viewport()
            or camera.projection != Camera3D.PROJECTION_PERSPECTIVE
            or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
        _camera   = null
        _dragging = false
        return AFTER_GUI_INPUT_PASS

    if _camera != null and (camera != _camera or not camera.global_transform.is_equal_approx(_pose)):
        update_overlays()
        _camera   = null
        _dragging = false

    if event is InputEventMouseButton:
        var button := event as InputEventMouseButton
        if button.button_index == MOUSE_BUTTON_MIDDLE and _dragging and not button.pressed:
            _dragging = false
            return AFTER_GUI_INPUT_STOP
        if not button.pressed:
            return AFTER_GUI_INPUT_PASS
        if button.button_index == MOUSE_BUTTON_MIDDLE and button.get_modifiers_mask() == KEY_MASK_SHIFT:
            if _camera != camera:
                return AFTER_GUI_INPUT_PASS
            _dragging = true
            return AFTER_GUI_INPUT_STOP
        if button.get_modifiers_mask() != 0:
            return AFTER_GUI_INPUT_PASS
        var orbit := button.button_index == MOUSE_BUTTON_MIDDLE
        if not orbit and button.button_index != MOUSE_BUTTON_WHEEL_UP and button.button_index != MOUSE_BUTTON_WHEEL_DOWN:
            return AFTER_GUI_INPUT_PASS

        var pixel := button.position
        if DisplayServer.get_name() != "headless":
            pixel /= camera.get_viewport().get_parent().stretch_shrink
        var hit := _solve_hit(camera, pixel)  # в†’ _static_candidates, _dirty, _candidates
        update_overlays()
        if not hit.is_finite():
            _camera   = null
            _dragging = false
            return AFTER_GUI_INPUT_PASS

        _camera = camera
        _pivot  = hit
        _pose   = camera.global_transform
        if orbit:
            _dragging = true
            return AFTER_GUI_INPUT_STOP

        var steps := button.factor if button.factor > 0.0 else 1.0
        var zoom: float = EditorInterface.get_editor_settings().get_setting(ZOOM_STEP)
        var ratio := pow(zoom, -steps if button.button_index == MOUSE_BUTTON_WHEEL_UP else steps)
        var depth := _pose.basis.z.dot(_pose.origin - hit) # [m] Positive in front of camera
        ratio = clampf(ratio, camera.near * 1.01 / depth, camera.far * 0.99 / depth)
        _pose.origin = hit + (_pose.origin - hit) * ratio
        camera.global_transform = _pose
        return AFTER_GUI_INPUT_STOP

    if event is InputEventMouseMotion and _dragging:
        var motion := event as InputEventMouseMotion
        if not (motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE):
            _dragging = false
            return AFTER_GUI_INPUT_PASS

        if motion.shift_pressed:
            var depth := _pose.basis.z.dot(_pose.origin - _pivot) # [m] Distance to the pivot plane
            var start := camera.project_position(motion.position - motion.relative, depth)
            var end   := camera.project_position(motion.position, depth)
            var pan   := start - end # [m] World translation opposite the pointer motion
            _pivot       += pan
            _pose.origin += pan
            camera.global_transform = _pose
            return AFTER_GUI_INPUT_STOP

        var sensitivity: float = EditorInterface.get_editor_settings().get_setting(ROTATION)
        var pitch := asin(clampf(-_pose.basis.z.y, -1.0, 1.0))
        var limit := PI * 0.5 - 0.001
        var tilt  := clampf(pitch - motion.relative.y * sensitivity, -limit, limit) - pitch
        var turn  := Basis(Vector3.UP, -motion.relative.x * sensitivity) * Basis(_pose.basis.x.normalized(), tilt)
        _pose.origin = _pivot + turn * (_pose.origin - _pivot)
        _pose.basis  = (turn * _pose.basis).orthonormalized()
        camera.global_transform = _pose
        return AFTER_GUI_INPUT_STOP

    return AFTER_GUI_INPUT_PASS


# ----------------------------------------------------------------------
# _solve_hit - Find the nearest visible mesh triangle or Terrain3D surface.
#
# Parameters
#   camera   Perspective editor camera
#   pixel    [px] Viewport-local mouse position
# State variables read
#   Edited scene geometry, visibility and camera clipping planes.
# State variables updated
#   _static_candidates, _dirty and _candidates.
# Returns
#   Vector3   [m] World-space hit or Vector3.INF on a miss.
# ----------------------------------------------------------------------
func _solve_hit(camera: Camera3D, pixel: Vector2) -> Vector3:
    var root := EditorInterface.get_edited_scene_root()
    if not root:
        return Vector3.INF

    var origin    := camera.project_position(pixel, camera.near)
    var end       := camera.project_position(pixel, camera.far)
    var direction := camera.project_ray_normal(pixel)
    var closest   := Vector3.INF
    _fill_candidates(camera, origin, end)  # в†’ _static_candidates, _dirty, _candidates
    for node in _candidates:
        if not is_instance_valid(node) or not node is Node3D or not node.is_visible_in_tree() or node.get_world_3d() != camera.get_world_3d():
            continue
        var point := Vector3.INF
        if node is MeshInstance3D:
            var instance := node as MeshInstance3D
            if not instance.mesh or not (instance.layers & camera.cull_mask):
                continue
            var transform := instance.global_transform
            if transform.basis.determinant() == 0.0:
                continue
            var inverse := transform.affine_inverse()
            var start   := inverse * origin
            var finish  := inverse * end
            if instance.get_aabb().intersects_segment(start, finish) == null:
                continue
            var triangles := instance.mesh.generate_triangle_mesh()
            if not triangles:
                continue
            var result := triangles.intersect_segment(start, finish)
            if result.is_empty():
                continue
            point = transform * Vector3(result.position)
        elif node.is_class("Terrain3D"):
            # CPU picking is synchronous. GPU results lag by one frame.
            point = _compute_terrain_hit(node, origin, direction)
        else:
            continue
        if (point.is_finite() and direction.dot(point - origin) > 0.0
                and origin.distance_squared_to(point) < origin.distance_squared_to(end)):
            closest = point
            end     = point
    return closest


# ----------------------------------------------------------------------
# _compute_terrain_hit - Refine the first terrain crossing along the pick ray.
#
# Parameters
#   terrain   Terrain3D node. Origin [m] and unit direction [-] in world space.
# State variables read
#   Terrain height samples.
# State variables updated
#   None.
# Returns
#   Vector3   [m] World hit, coarse hit near holes or Vector3.INF on a miss.
# ----------------------------------------------------------------------
func _compute_terrain_hit(terrain: Node, origin: Vector3, direction: Vector3) -> Vector3:
    var hit: Vector3 = terrain.call("get_intersection", origin, direction, false)
    if not hit.is_finite() or hit.z > 3.4e38:
        return Vector3.INF
    var data: Object = terrain.get("data")
    if not data:
        return hit
    var distance := origin.distance_to(hit)
    var low      := origin + direction * maxf(0.0, distance - 1.0)
    var high     := hit + direction
    var above: float = data.call("get_height", low)
    var below: float = data.call("get_height", high)
    if not is_finite(above) or not is_finite(below) or low.y < above or high.y > below:
        return hit
    for step in 12:
        var sample := low.lerp(high, 0.5)
        var height: float = data.call("get_height", sample)
        if not is_finite(height):
            return hit
        if sample.y > height:
            low = sample
        else:
            high = sample
    return low.lerp(high, 0.5)
