#include "PowerPickupBase.hpp"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>
#include <godot_cpp/variant/dictionary.hpp>

using namespace godot;

namespace {

constexpr uint32_t VEHICLE_COLLISION_LAYER_MASK = 1;

bool has_property(Object *p_object, const StringName &p_name) {
    const Array properties = p_object->get_property_list();
    for (int64_t index = 0; index < properties.size(); ++index) {
        const Dictionary property = properties[index];
        const String property_name = property.get("name", String());
        if (property_name == String(p_name)) {
            return true;
        }
    }
    return false;
}

} // namespace

void PowerPickupBase::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_power_definition", "value"), &PowerPickupBase::set_power_definition);
    ClassDB::bind_method(D_METHOD("get_power_definition"), &PowerPickupBase::get_power_definition);
    ClassDB::bind_method(D_METHOD("set_float_height", "value"), &PowerPickupBase::set_float_height);
    ClassDB::bind_method(D_METHOD("get_float_height"), &PowerPickupBase::get_float_height);
    ClassDB::bind_method(D_METHOD("set_float_amplitude", "value"), &PowerPickupBase::set_float_amplitude);
    ClassDB::bind_method(D_METHOD("get_float_amplitude"), &PowerPickupBase::get_float_amplitude);
    ClassDB::bind_method(D_METHOD("set_float_speed", "value"), &PowerPickupBase::set_float_speed);
    ClassDB::bind_method(D_METHOD("get_float_speed"), &PowerPickupBase::get_float_speed);
    ClassDB::bind_method(D_METHOD("set_rotate_speed", "value"), &PowerPickupBase::set_rotate_speed);
    ClassDB::bind_method(D_METHOD("get_rotate_speed"), &PowerPickupBase::get_rotate_speed);
    ClassDB::bind_method(D_METHOD("set_pickup_logic_enabled", "value"), &PowerPickupBase::set_pickup_logic_enabled);
    ClassDB::bind_method(D_METHOD("get_pickup_logic_enabled"), &PowerPickupBase::get_pickup_logic_enabled);
    ClassDB::bind_method(D_METHOD("set_respawn_time", "value"), &PowerPickupBase::set_respawn_time);
    ClassDB::bind_method(D_METHOD("get_respawn_time"), &PowerPickupBase::get_respawn_time);
    ClassDB::bind_method(D_METHOD("set_allow_ai_pickup", "value"), &PowerPickupBase::set_allow_ai_pickup);
    ClassDB::bind_method(D_METHOD("get_allow_ai_pickup"), &PowerPickupBase::get_allow_ai_pickup);
    ClassDB::bind_method(D_METHOD("_on_body_entered", "body"), &PowerPickupBase::_on_body_entered);
    ClassDB::bind_method(D_METHOD("_on_respawn_timeout"), &PowerPickupBase::_on_respawn_timeout);

    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "power_definition", PROPERTY_HINT_RESOURCE_TYPE, "PowerDefinition"), "set_power_definition", "get_power_definition");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "float_height", PROPERTY_HINT_RANGE, "0,5,0.05"), "set_float_height", "get_float_height");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "float_amplitude", PROPERTY_HINT_RANGE, "0,1,0.01"), "set_float_amplitude", "get_float_amplitude");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "float_speed", PROPERTY_HINT_RANGE, "0,10,0.1"), "set_float_speed", "get_float_speed");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "rotate_speed", PROPERTY_HINT_RANGE, "0,360,1"), "set_rotate_speed", "get_rotate_speed");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "pickup_logic_enabled"), "set_pickup_logic_enabled", "get_pickup_logic_enabled");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "respawn_time", PROPERTY_HINT_RANGE, "-1,60,0.1"), "set_respawn_time", "get_respawn_time");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "allow_ai_pickup"), "set_allow_ai_pickup", "get_allow_ai_pickup");

    ADD_SIGNAL(MethodInfo("power_picked_up",
        PropertyInfo(Variant::OBJECT, "vehicle"),
        PropertyInfo(Variant::OBJECT, "power_definition", PROPERTY_HINT_RESOURCE_TYPE, "PowerDefinition")));
    ADD_SIGNAL(MethodInfo("power_respawned"));
}

PowerPickupBase::PowerPickupBase() = default;

void PowerPickupBase::_notification(int p_what) {
    if (p_what == NOTIFICATION_READY) {
        pickup_anchor = Object::cast_to<Node3D>(get_node_or_null(NodePath("PickupAnchor")));
        area = Object::cast_to<Area3D>(get_node_or_null(NodePath("Area3D")));
        ERR_FAIL_NULL_MSG(pickup_anchor, "PowerPickupBase requiere PickupAnchor.");
        ERR_FAIL_NULL_MSG(area, "PowerPickupBase requiere Area3D.");

        area->set_collision_layer(0);
        area->set_collision_mask(VEHICLE_COLLISION_LAYER_MASK);
        area->set_monitoring(false);
        area->set_monitorable(false);
        if (!area->is_connected("body_entered", callable_mp(this, &PowerPickupBase::_on_body_entered))) {
            area->connect("body_entered", callable_mp(this, &PowerPickupBase::_on_body_entered));
        }

        respawn_timer = memnew(Timer);
        respawn_timer->set_name("RespawnTimer");
        respawn_timer->set_one_shot(true);
        add_child(respawn_timer);
        respawn_timer->connect("timeout", callable_mp(this, &PowerPickupBase::_on_respawn_timeout));

        set_physics_process(true);
        sync_monitoring();
        set_process(true);
        refresh_pickup_model();
        return;
    }

    if (p_what == NOTIFICATION_PROCESS) {
        if (pickup_anchor == nullptr) {
            return;
        }
        elapsed += get_process_delta_time();
        pickup_anchor->set_position(Vector3(
            0.0,
            float_height + sin(elapsed * float_speed) * float_amplitude,
            0.0
        ));
        pickup_anchor->rotate_y(Math::deg_to_rad(rotate_speed) * get_process_delta_time());
    }

    if (p_what == NOTIFICATION_PHYSICS_PROCESS && respawn_rearm_pending && area != nullptr && area->is_monitoring()) {
        if (respawn_rearm_physics_frames > 0) {
            --respawn_rearm_physics_frames;
            return;
        }
        if (area->get_overlapping_bodies().is_empty()) {
            respawn_rearm_pending = false;
        }
    }
}

void PowerPickupBase::sync_monitoring() {
    if (area == nullptr) {
        return;
    }
    const bool should_monitor = pickup_logic_enabled && is_available &&
        (respawn_timer == nullptr || respawn_timer->is_stopped());
    area->set_monitoring(should_monitor);
}

Node *PowerPickupBase::find_vehicle(Node *p_candidate) const {
    Node *current = p_candidate;
    while (current != nullptr) {
        if (current->has_method("try_add_power")) {
            return current;
        }
        Node *owner = current->get_owner();
        if (owner != nullptr && owner->has_method("try_add_power")) {
            return owner;
        }
        current = current->get_parent();
    }
    return nullptr;
}

bool PowerPickupBase::vehicle_is_player(Node *p_vehicle) const {
    if (p_vehicle == nullptr || !has_property(p_vehicle, "is_player")) {
        return false;
    }
    const Variant player_value = p_vehicle->get("is_player");
    return player_value.get_type() == Variant::BOOL && player_value.booleanize();
}

void PowerPickupBase::_on_body_entered(Node3D *p_body) {
    if (!pickup_logic_enabled || !is_available || respawn_rearm_pending ||
        (respawn_timer != nullptr && !respawn_timer->is_stopped()) ||
        power_definition.is_null() || p_body == nullptr) {
        return;
    }

    Node *vehicle = find_vehicle(p_body);
    if (vehicle == nullptr || (!allow_ai_pickup && !vehicle_is_player(vehicle))) {
        return;
    }

    const Variant result = vehicle->call("try_add_power", Variant(power_definition));
    if (result.get_type() != Variant::BOOL) {
        ERR_PRINT("PowerPickupBase: try_add_power debe devolver un bool.");
        return;
    }
    if (!result.booleanize()) {
        return;
    }

    is_available = false;
    respawn_rearm_pending = false;
    if (pickup_anchor != nullptr) {
        pickup_anchor->hide();
    }
    if (area != nullptr) {
        area->set_deferred("monitoring", false);
    }
    emit_signal("power_picked_up", vehicle, power_definition);

    if (respawn_time > 0.0f && respawn_timer != nullptr) {
        respawn_timer->set_wait_time(respawn_time);
        respawn_timer->start();
    }
}

void PowerPickupBase::_on_respawn_timeout() {
    if (respawn_time <= 0.0f || pickup_anchor == nullptr || area == nullptr) {
        return;
    }

    pickup_anchor->show();
    is_available = true;
    respawn_rearm_pending = true;
    respawn_rearm_physics_frames = 1;
    area->set_deferred("monitoring", pickup_logic_enabled);
    emit_signal("power_respawned");
}

void PowerPickupBase::refresh_pickup_model() {
    if (pickup_anchor == nullptr) {
        return;
    }

    if (pickup_model_instance_id != 0) {
        Object *object = ObjectDB::get_instance(pickup_model_instance_id);
        Node *previous_model = Object::cast_to<Node>(object);
        if (previous_model != nullptr && !previous_model->is_queued_for_deletion()) {
            previous_model->queue_free();
        }
        pickup_model_instance_id = 0;
    }

    if (power_definition.is_valid() && power_definition->get_pickup_model_scene().is_valid()) {
        if (Engine::get_singleton() != nullptr && Engine::get_singleton()->is_editor_hint()) {
            return;
        }
        Node *model = power_definition->get_pickup_model_scene()->instantiate();
        if (model != nullptr) {
            pickup_anchor->add_child(model);
            pickup_model_instance_id = model->get_instance_id();
        }
    }
}

void PowerPickupBase::set_power_definition(const Ref<PowerDefinition> &p_value) {
    power_definition = p_value;
    if (is_inside_tree() && pickup_anchor != nullptr) {
        refresh_pickup_model();
    }
}
Ref<PowerDefinition> PowerPickupBase::get_power_definition() const { return power_definition; }
void PowerPickupBase::set_float_height(float p_value) { float_height = MAX(p_value, 0.0f); }
float PowerPickupBase::get_float_height() const { return float_height; }
void PowerPickupBase::set_float_amplitude(float p_value) { float_amplitude = MAX(p_value, 0.0f); }
float PowerPickupBase::get_float_amplitude() const { return float_amplitude; }
void PowerPickupBase::set_float_speed(float p_value) { float_speed = MAX(p_value, 0.0f); }
float PowerPickupBase::get_float_speed() const { return float_speed; }
void PowerPickupBase::set_rotate_speed(float p_value) { rotate_speed = MAX(p_value, 0.0f); }
float PowerPickupBase::get_rotate_speed() const { return rotate_speed; }
void PowerPickupBase::set_pickup_logic_enabled(bool p_value) {
    pickup_logic_enabled = p_value;
    sync_monitoring();
}
bool PowerPickupBase::get_pickup_logic_enabled() const { return pickup_logic_enabled; }
void PowerPickupBase::set_respawn_time(float p_value) { respawn_time = p_value; }
float PowerPickupBase::get_respawn_time() const { return respawn_time; }
void PowerPickupBase::set_allow_ai_pickup(bool p_value) { allow_ai_pickup = p_value; }
bool PowerPickupBase::get_allow_ai_pickup() const { return allow_ai_pickup; }
