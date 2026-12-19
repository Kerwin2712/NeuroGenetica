#include "SpikeTrap.hpp"

#include <godot_cpp/classes/animation.hpp>
#include <godot_cpp/classes/animation_player.hpp>
#include <godot_cpp/classes/collision_object3d.hpp>
#include <godot_cpp/classes/collision_shape3d.hpp>
#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/classes/mesh_instance3d.hpp>
#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/typed_array.hpp>
#include <godot_cpp/variant/transform3d.hpp>

#include <algorithm>
#include <cmath>

using namespace godot;

// Capa física de los vehículos. Tanto el nuevo `VehicleBody3D` como el legado
// `Car3D` viven en la capa 1; la capa 2 se reserva para suelo, muros y
// obstáculos sólidos. El AreaDano sólo debe detectar la capa 1.
static constexpr int VEHICLE_COLLISION_LAYER = 1;

void SpikeTrap::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_damage_amount", "value"), &SpikeTrap::set_damage_amount);
    ClassDB::bind_method(D_METHOD("get_damage_amount"), &SpikeTrap::get_damage_amount);
    ClassDB::bind_method(D_METHOD("set_damage_cooldown", "value"), &SpikeTrap::set_damage_cooldown);
    ClassDB::bind_method(D_METHOD("get_damage_cooldown"), &SpikeTrap::get_damage_cooldown);
    ClassDB::bind_method(D_METHOD("set_active_extension_ratio", "value"), &SpikeTrap::set_active_extension_ratio);
    ClassDB::bind_method(D_METHOD("get_active_extension_ratio"), &SpikeTrap::get_active_extension_ratio);
    ClassDB::bind_method(D_METHOD("set_start_delay", "value"), &SpikeTrap::set_start_delay);
    ClassDB::bind_method(D_METHOD("get_start_delay"), &SpikeTrap::get_start_delay);
    ClassDB::bind_method(D_METHOD("set_auto_align_to_ground", "value"), &SpikeTrap::set_auto_align_to_ground);
    ClassDB::bind_method(D_METHOD("get_auto_align_to_ground"), &SpikeTrap::get_auto_align_to_ground);
    ClassDB::bind_method(D_METHOD("set_surface_protrusion", "value"), &SpikeTrap::set_surface_protrusion);
    ClassDB::bind_method(D_METHOD("get_surface_protrusion"), &SpikeTrap::get_surface_protrusion);
    ClassDB::bind_method(D_METHOD("set_disable_block_solid_collision", "value"), &SpikeTrap::set_disable_block_solid_collision);
    ClassDB::bind_method(D_METHOD("get_disable_block_solid_collision"), &SpikeTrap::get_disable_block_solid_collision);
    ClassDB::bind_method(D_METHOD("set_animation_name", "value"), &SpikeTrap::set_animation_name);
    ClassDB::bind_method(D_METHOD("get_animation_name"), &SpikeTrap::get_animation_name);
    ClassDB::bind_method(D_METHOD("set_spikes_node_path", "value"), &SpikeTrap::set_spikes_node_path);
    ClassDB::bind_method(D_METHOD("get_spikes_node_path"), &SpikeTrap::get_spikes_node_path);
    ClassDB::bind_method(D_METHOD("set_block_node_path", "value"), &SpikeTrap::set_block_node_path);
    ClassDB::bind_method(D_METHOD("get_block_node_path"), &SpikeTrap::get_block_node_path);
    ClassDB::bind_method(D_METHOD("set_damage_area_node_path", "value"), &SpikeTrap::set_damage_area_node_path);
    ClassDB::bind_method(D_METHOD("get_damage_area_node_path"), &SpikeTrap::get_damage_area_node_path);
    ClassDB::bind_method(D_METHOD("set_animation_player_node_path", "value"), &SpikeTrap::set_animation_player_node_path);
    ClassDB::bind_method(D_METHOD("get_animation_player_node_path"), &SpikeTrap::get_animation_player_node_path);

    ClassDB::bind_method(D_METHOD("align_top_to_surface", "surface_y", "protrusion"), &SpikeTrap::align_top_to_surface, DEFVAL(-1.0f));
    ClassDB::bind_method(D_METHOD("is_spikes_active"), &SpikeTrap::is_spikes_active);
    ClassDB::bind_method(D_METHOD("get_active_threshold"), &SpikeTrap::get_active_threshold);
    ClassDB::bind_method(D_METHOD("get_current_spikes_y"), &SpikeTrap::get_current_spikes_y);
    ClassDB::bind_method(D_METHOD("get_spikes_min_y"), &SpikeTrap::get_spikes_min_y);
    ClassDB::bind_method(D_METHOD("get_spikes_max_y"), &SpikeTrap::get_spikes_max_y);
    ClassDB::bind_method(D_METHOD("has_animation_range_data"), &SpikeTrap::has_animation_range_data);
    ClassDB::bind_method(D_METHOD("get_block_top_local_y"), &SpikeTrap::get_block_top_local_y);
    ClassDB::bind_method(D_METHOD("get_block_bottom_local_y"), &SpikeTrap::get_block_bottom_local_y);
    ClassDB::bind_method(D_METHOD("get_selected_animation"), &SpikeTrap::get_selected_animation);
    ClassDB::bind_method(D_METHOD("get_animation_length"), &SpikeTrap::get_animation_length);

    ClassDB::bind_method(D_METHOD("_on_body_entered", "body"), &SpikeTrap::_on_body_entered);
    ClassDB::bind_method(D_METHOD("_on_body_exited", "body"), &SpikeTrap::_on_body_exited);

    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "damage_amount", PROPERTY_HINT_RANGE, "0,200,1"), "set_damage_amount", "get_damage_amount");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "damage_cooldown", PROPERTY_HINT_RANGE, "0.05,10,0.05"), "set_damage_cooldown", "get_damage_cooldown");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "active_extension_ratio", PROPERTY_HINT_RANGE, "0,1,0.01"), "set_active_extension_ratio", "get_active_extension_ratio");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "start_delay", PROPERTY_HINT_RANGE, "0,10,0.05"), "set_start_delay", "get_start_delay");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "auto_align_to_ground"), "set_auto_align_to_ground", "get_auto_align_to_ground");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "surface_protrusion", PROPERTY_HINT_RANGE, "-1,1,0.005"), "set_surface_protrusion", "get_surface_protrusion");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "disable_block_solid_collision"), "set_disable_block_solid_collision", "get_disable_block_solid_collision");
    ADD_PROPERTY(PropertyInfo(Variant::STRING, "animation_name"), "set_animation_name", "get_animation_name");
    ADD_PROPERTY(PropertyInfo(Variant::NODE_PATH, "spikes_node_path"), "set_spikes_node_path", "get_spikes_node_path");
    ADD_PROPERTY(PropertyInfo(Variant::NODE_PATH, "block_node_path"), "set_block_node_path", "get_block_node_path");
    ADD_PROPERTY(PropertyInfo(Variant::NODE_PATH, "damage_area_node_path"), "set_damage_area_node_path", "get_damage_area_node_path");
    ADD_PROPERTY(PropertyInfo(Variant::NODE_PATH, "animation_player_node_path"), "set_animation_player_node_path", "get_animation_player_node_path");
}

SpikeTrap::SpikeTrap() = default;

Node *SpikeTrap::find_node_by_name_recursive(Node *p_root, const String &p_name) {
    if (p_root == nullptr) {
        return nullptr;
    }
    const int32_t count = p_root->get_child_count();
    for (int32_t i = 0; i < count; ++i) {
        Node *child = p_root->get_child(i);
        if (child == nullptr) {
            continue;
        }
        if (String(child->get_name()) == p_name) {
            return child;
        }
        Node *found = find_node_by_name_recursive(child, p_name);
        if (found != nullptr) {
            return found;
        }
    }
    return nullptr;
}

Node *SpikeTrap::find_node_of_class_recursive(Node *p_root, const StringName &p_class_name) {
    if (p_root == nullptr) {
        return nullptr;
    }
    const int32_t count = p_root->get_child_count();
    for (int32_t i = 0; i < count; ++i) {
        Node *child = p_root->get_child(i);
        if (child == nullptr) {
            continue;
        }
        if (child->is_class(p_class_name)) {
            return child;
        }
        Node *found = find_node_of_class_recursive(child, p_class_name);
        if (found != nullptr) {
            return found;
        }
    }
    return nullptr;
}

Node *SpikeTrap::resolve_node(const NodePath &p_path, const String &p_fallback_name, const StringName &p_fallback_class) {
    if (!p_path.is_empty()) {
        Node *explicit_node = get_node_or_null(p_path);
        if (explicit_node != nullptr) {
            return explicit_node;
        }
    }
    if (!p_fallback_name.is_empty()) {
        Node *named = find_node_by_name_recursive(this, p_fallback_name);
        if (named != nullptr) {
            return named;
        }
    }
    if (!p_fallback_class.is_empty()) {
        return find_node_of_class_recursive(this, p_fallback_class);
    }
    return nullptr;
}

MeshInstance3D *SpikeTrap::find_mesh_recursive(Node *p_root) {
    if (p_root == nullptr) {
        return nullptr;
    }
    if (MeshInstance3D *mesh_inst = Object::cast_to<MeshInstance3D>(p_root)) {
        return mesh_inst;
    }
    const int32_t count = p_root->get_child_count();
    for (int32_t i = 0; i < count; ++i) {
        MeshInstance3D *found = find_mesh_recursive(p_root->get_child(i));
        if (found != nullptr) {
            return found;
        }
    }
    return nullptr;
}

void SpikeTrap::resolve_references() {
    spikes_node = Object::cast_to<Node3D>(resolve_node(spikes_node_path, String("Puas"), StringName()));
    if (spikes_node == nullptr) {
        // Búsqueda laxa por nombre para variantes futuras (p. ej. "Puas_Piedra").
        Node *loose = find_node_by_name_recursive(this, String("Puas"));
        spikes_node = Object::cast_to<Node3D>(loose);
    }

    block_node = Object::cast_to<Node3D>(resolve_node(block_node_path, String("Bloque"), StringName()));
    if (block_node == nullptr) {
        block_node = Object::cast_to<Node3D>(find_node_by_name_recursive(this, String("Bloque-convcol")));
    }

    damage_area = Object::cast_to<Area3D>(resolve_node(damage_area_node_path, String("AreaDano"), StringName("Area3D")));
    animation_player = Object::cast_to<AnimationPlayer>(resolve_node(animation_player_node_path, String("Ciclo_puas"), StringName("AnimationPlayer")));

    if (block_node != nullptr) {
        block_body = Object::cast_to<CollisionObject3D>(find_node_of_class_recursive(block_node, StringName("CollisionObject3D")));
        if (block_body == nullptr) {
            block_body = Object::cast_to<CollisionObject3D>(block_node);
        }
        if (block_body != nullptr) {
            block_collision_shape = Object::cast_to<CollisionShape3D>(find_node_of_class_recursive(block_body, StringName("CollisionShape3D")));
        }
    }
}

void SpikeTrap::configure_damage_area() {
    if (damage_area == nullptr) {
        ERR_PRINT("SpikeTrap requiere un nodo AreaDano (Area3D).");
        return;
    }
    damage_area->set_collision_layer(0);
    damage_area->set_collision_mask(VEHICLE_COLLISION_LAYER);
    damage_area->set_monitorable(true);
    damage_area->set_monitoring(false);
    if (!damage_area->is_connected("body_entered", callable_mp(this, &SpikeTrap::_on_body_entered))) {
        damage_area->connect("body_entered", callable_mp(this, &SpikeTrap::_on_body_entered));
    }
    if (!damage_area->is_connected("body_exited", callable_mp(this, &SpikeTrap::_on_body_exited))) {
        damage_area->connect("body_exited", callable_mp(this, &SpikeTrap::_on_body_exited));
    }
}

void SpikeTrap::configure_block_collision() {
    if (block_body == nullptr) {
        return;
    }
    if (!block_original_collision_saved) {
        block_original_layer = block_body->get_collision_layer();
        block_original_mask = block_body->get_collision_mask();
        block_original_shape_disabled = block_collision_shape != nullptr ? block_collision_shape->is_disabled() : false;
        block_original_collision_saved = true;
    }
    if (disable_block_solid_collision) {
        block_body->set_collision_layer(0);
        block_body->set_collision_mask(0);
        if (block_collision_shape != nullptr) {
            block_collision_shape->set_disabled(true);
        }
    } else {
        block_body->set_collision_layer(block_original_layer);
        block_body->set_collision_mask(block_original_mask);
        if (block_collision_shape != nullptr) {
            block_collision_shape->set_disabled(block_original_shape_disabled);
        }
    }
}

void SpikeTrap::read_animation_range() {
    has_animation_range = false;
    selected_animation = String();
    animation_length = 0.0;
    if (animation_player == nullptr || spikes_node == nullptr) {
        return;
    }

    String clip = animation_name;
    if (clip.is_empty() || !animation_player->has_animation(clip)) {
        const String autoplay = animation_player->get_autoplay();
        if (!autoplay.is_empty() && animation_player->has_animation(autoplay)) {
            clip = autoplay;
        } else {
            clip = String();
            const PackedStringArray clips = animation_player->get_animation_list();
            for (int64_t i = 0; i < clips.size(); ++i) {
                const String candidate = clips[i];
                if (candidate != String("RESET")) {
                    clip = candidate;
                    break;
                }
            }
        }
    }
    if (clip.is_empty() || !animation_player->has_animation(clip)) {
        return;
    }
    selected_animation = clip;

    const Ref<Animation> anim = animation_player->get_animation(clip);
    if (anim.is_null()) {
        return;
    }
    animation_length = anim->get_length();

    const String spikes_name = String(spikes_node->get_name());
    const int32_t track_count = anim->get_track_count();
    for (int32_t t = 0; t < track_count; ++t) {
        const NodePath path = anim->track_get_path(t);
        const int64_t name_count = path.get_name_count();
        if (name_count <= 0 || path.get_subname_count() <= 0) {
            continue;
        }
        const String last_name = String(path.get_name(name_count - 1));
        const String subname = String(path.get_subname(0));
        if (last_name != spikes_name || subname != String("position")) {
            continue;
        }
        const int32_t key_count = anim->track_get_key_count(t);
        if (key_count <= 0) {
            continue;
        }
        bool found = false;
        float mn = 0.0f;
        float mx = 0.0f;
        for (int32_t k = 0; k < key_count; ++k) {
            const Variant value = anim->track_get_key_value(t, k);
            if (value.get_type() != Variant::VECTOR3) {
                continue;
            }
            const Vector3 vec = value;
            if (!found) {
                mn = vec.y;
                mx = vec.y;
                found = true;
            } else {
                mn = MIN(mn, vec.y);
                mx = MAX(mx, vec.y);
            }
        }
        if (found) {
            min_y = mn;
            max_y = mx;
            has_animation_range = true;
            break;
        }
    }
}

void SpikeTrap::apply_start_delay() {
    if (animation_player == nullptr || selected_animation.is_empty()) {
        return;
    }
    const double length = animation_length > 0.001 ? animation_length : 1.0;
    const double delay = std::fmod(static_cast<double>(MAX(start_delay, 0.0f)), length);
    if (start_delay > 0.0f || !animation_player->is_playing()) {
        animation_player->play(selected_animation);
        if (delay > 0.0) {
            animation_player->seek(delay, true);
        }
    }
}

void SpikeTrap::refresh_block_bounds() {
    has_block_bounds = false;
    block_top_local_y = 0.0f;
    block_bottom_local_y = 0.0f;
    MeshInstance3D *mesh_inst = find_mesh_recursive(block_node);
    if (mesh_inst == nullptr) {
        return;
    }
    const Ref<Mesh> mesh = mesh_inst->get_mesh();
    if (mesh.is_null()) {
        return;
    }
    const AABB mesh_aabb = mesh->get_aabb();
    const Transform3D relative = get_global_transform().affine_inverse() * mesh_inst->get_global_transform();
    const AABB relative_aabb = relative.xform(mesh_aabb);
    block_top_local_y = relative_aabb.position.y + relative_aabb.size.y;
    block_bottom_local_y = relative_aabb.position.y;
    has_block_bounds = true;
}

float SpikeTrap::compute_active_threshold() const {
    if (!has_animation_range) {
        return spikes_node != nullptr ? spikes_node->get_position().y : 0.0f;
    }
    const float ratio = CLAMP(active_extension_ratio, 0.0f, 1.0f);
    return min_y + (max_y - min_y) * ratio;
}

bool SpikeTrap::compute_spikes_active() const {
    if (spikes_node == nullptr) {
        return false;
    }
    if (!has_animation_range) {
        return true;
    }
    const float current_y = spikes_node->get_position().y;
    return current_y >= compute_active_threshold() - 0.0005f;
}

void SpikeTrap::set_spikes_active(bool p_active) {
    if (spikes_active == p_active) {
        return;
    }
    spikes_active = p_active;
    if (damage_area != nullptr) {
        // El estado se actualiza desde _notification(PHYSICS_PROCESS); cambiar
        // `monitoring` de forma diferida evita romper el seguimiento del
        // broadphase (cuerpos que entran después dejarían de detectarse).
        damage_area->set_deferred("monitoring", p_active);
    }
}

Node *SpikeTrap::find_vehicle(Node3D *p_body) const {
    if (p_body == nullptr) {
        return nullptr;
    }
    // Se acepta cualquier nodo con take_damage subiendo por los padres, igual
    // que OilTrap, para cubrir tanto VehicleBody3D (raíz) como Car3D (Ball).
    Node *node = p_body;
    while (node != nullptr) {
        if (node->has_method("take_damage")) {
            return node;
        }
        node = node->get_parent();
    }
    Node *owner = p_body->get_owner();
    while (owner != nullptr) {
        if (owner->has_method("take_damage")) {
            return owner;
        }
        owner = owner->get_parent();
    }
    return nullptr;
}

bool SpikeTrap::try_damage_vehicle(Node *p_vehicle) {
    if (p_vehicle == nullptr || damage_amount <= 0.0f) {
        return false;
    }
    const uint64_t vehicle_id = p_vehicle->get_instance_id();
    if (cooldowns.find(vehicle_id) != cooldowns.end()) {
        return false;
    }
    p_vehicle->call("take_damage", damage_amount);
    cooldowns[vehicle_id] = static_cast<double>(MAX(damage_cooldown, 0.0f));
    return true;
}

void SpikeTrap::cleanup_cooldowns(double p_delta) {
    for (auto it = cooldowns.begin(); it != cooldowns.end();) {
        it->second -= p_delta;
        const bool expired = it->second <= 0.0;
        const bool object_gone = ObjectDB::get_instance(it->first) == nullptr;
        if (expired || object_gone) {
            it = cooldowns.erase(it);
        } else {
            ++it;
        }
    }
}

void SpikeTrap::_notification(int p_what) {
    if (p_what == NOTIFICATION_READY) {
        resolve_references();
        configure_damage_area();
        configure_block_collision();
        read_animation_range();
        refresh_block_bounds();
        if (auto_align_to_ground) {
            const float surface_y = get_global_position().y;
            align_top_to_surface(surface_y, surface_protrusion);
        }
        apply_start_delay();
        spikes_active = compute_spikes_active();
        if (damage_area != nullptr) {
            damage_area->set_monitoring(spikes_active);
        }
        set_physics_process(true);
        return;
    }

    if (p_what == NOTIFICATION_PHYSICS_PROCESS) {
        if (spikes_node == nullptr) {
            return;
        }
        const double delta = get_physics_process_delta_time();
        cleanup_cooldowns(delta);

        const bool active_now = compute_spikes_active();
        set_spikes_active(active_now);

        if (spikes_active && damage_area != nullptr && damage_area->is_monitoring()) {
            const TypedArray<Node3D> overlapping = damage_area->get_overlapping_bodies();
            for (int64_t i = 0; i < overlapping.size(); ++i) {
                Node3D *body = Object::cast_to<Node3D>(overlapping[i]);
                if (body == nullptr) {
                    continue;
                }
                Node *vehicle = find_vehicle(body);
                if (vehicle != nullptr) {
                    try_damage_vehicle(vehicle);
                }
            }
        }
    }
}

// ---------------------------------------------------------------- Propiedades

void SpikeTrap::set_damage_amount(float p_value) {
    damage_amount = MAX(p_value, 0.0f);
}

float SpikeTrap::get_damage_amount() const {
    return damage_amount;
}

void SpikeTrap::set_damage_cooldown(float p_value) {
    damage_cooldown = MAX(p_value, 0.05f);
}

float SpikeTrap::get_damage_cooldown() const {
    return damage_cooldown;
}

void SpikeTrap::set_active_extension_ratio(float p_value) {
    active_extension_ratio = CLAMP(p_value, 0.0f, 1.0f);
}

float SpikeTrap::get_active_extension_ratio() const {
    return active_extension_ratio;
}

void SpikeTrap::set_start_delay(float p_value) {
    start_delay = MAX(p_value, 0.0f);
    if (animation_player != nullptr) {
        apply_start_delay();
    }
}

float SpikeTrap::get_start_delay() const {
    return start_delay;
}

void SpikeTrap::set_auto_align_to_ground(bool p_value) {
    auto_align_to_ground = p_value;
}

bool SpikeTrap::get_auto_align_to_ground() const {
    return auto_align_to_ground;
}

void SpikeTrap::set_surface_protrusion(float p_value) {
    surface_protrusion = p_value;
}

float SpikeTrap::get_surface_protrusion() const {
    return surface_protrusion;
}

void SpikeTrap::set_disable_block_solid_collision(bool p_value) {
    disable_block_solid_collision = p_value;
    if (block_body != nullptr) {
        configure_block_collision();
    }
}

bool SpikeTrap::get_disable_block_solid_collision() const {
    return disable_block_solid_collision;
}

void SpikeTrap::set_animation_name(const String &p_value) {
    animation_name = p_value;
    if (animation_player != nullptr) {
        read_animation_range();
        apply_start_delay();
    }
}

String SpikeTrap::get_animation_name() const {
    return animation_name;
}

void SpikeTrap::set_spikes_node_path(const NodePath &p_value) {
    spikes_node_path = p_value;
}

NodePath SpikeTrap::get_spikes_node_path() const {
    return spikes_node_path;
}

void SpikeTrap::set_block_node_path(const NodePath &p_value) {
    block_node_path = p_value;
}

NodePath SpikeTrap::get_block_node_path() const {
    return block_node_path;
}

void SpikeTrap::set_damage_area_node_path(const NodePath &p_value) {
    damage_area_node_path = p_value;
}

NodePath SpikeTrap::get_damage_area_node_path() const {
    return damage_area_node_path;
}

void SpikeTrap::set_animation_player_node_path(const NodePath &p_value) {
    animation_player_node_path = p_value;
}

NodePath SpikeTrap::get_animation_player_node_path() const {
    return animation_player_node_path;
}

// -------------------------------------------------------------- API pública

float SpikeTrap::align_top_to_surface(float p_surface_y, float p_protrusion) {
    if (!has_block_bounds) {
        refresh_block_bounds();
    }
    const float protrusion = p_protrusion < 0.0f ? surface_protrusion : p_protrusion;
    Vector3 current = get_global_position();
    if (has_block_bounds) {
        current.y = p_surface_y - block_top_local_y + protrusion;
    } else {
        // Sin malla de bloque: se deja la raíz exactamente sobre la superficie.
        current.y = p_surface_y + protrusion;
    }
    set_global_position(current);
    return current.y;
}

bool SpikeTrap::is_spikes_active() const {
    return spikes_active;
}

float SpikeTrap::get_active_threshold() const {
    return compute_active_threshold();
}

float SpikeTrap::get_current_spikes_y() const {
    return spikes_node != nullptr ? spikes_node->get_position().y : 0.0f;
}

float SpikeTrap::get_spikes_min_y() const {
    return min_y;
}

float SpikeTrap::get_spikes_max_y() const {
    return max_y;
}

bool SpikeTrap::has_animation_range_data() const {
    return has_animation_range;
}

float SpikeTrap::get_block_top_local_y() const {
    return block_top_local_y;
}

float SpikeTrap::get_block_bottom_local_y() const {
    return block_bottom_local_y;
}

String SpikeTrap::get_selected_animation() const {
    return selected_animation;
}

double SpikeTrap::get_animation_length() const {
    return animation_length;
}

void SpikeTrap::_on_body_entered(Node3D *p_body) {
    if (!spikes_active) {
        return;
    }
    Node *vehicle = find_vehicle(p_body);
    if (vehicle == nullptr) {
        return;
    }
    try_damage_vehicle(vehicle);
}

void SpikeTrap::_on_body_exited(Node3D *p_body) {
    // El enfriamiento se conserva hasta agotarse aunque el vehículo salga,
    // para evitar daño duplicado por rebotes; cleanup_cooldowns lo libera.
    (void)p_body;
}
