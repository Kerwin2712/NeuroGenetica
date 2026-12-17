#include "PowerPickupBase.hpp"

#include <godot_cpp/classes/collision_shape3d.hpp>
#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/mesh_instance3d.hpp>
#include <godot_cpp/classes/resource_loader.hpp>
#include <godot_cpp/classes/sphere_mesh.hpp>
#include <godot_cpp/classes/capsule_mesh.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/core/memory.hpp>
#include <godot_cpp/classes/cylinder_shape3d.hpp>

using namespace godot;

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

    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "power_definition", PROPERTY_HINT_RESOURCE_TYPE, "PowerDefinition"), "set_power_definition", "get_power_definition");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "float_height", PROPERTY_HINT_RANGE, "0,5,0.05"), "set_float_height", "get_float_height");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "float_amplitude", PROPERTY_HINT_RANGE, "0,1,0.01"), "set_float_amplitude", "get_float_amplitude");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "float_speed", PROPERTY_HINT_RANGE, "0,10,0.1"), "set_float_speed", "get_float_speed");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "rotate_speed", PROPERTY_HINT_RANGE, "0,360,1"), "set_rotate_speed", "get_rotate_speed");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "pickup_logic_enabled"), "set_pickup_logic_enabled", "get_pickup_logic_enabled");
}

PowerPickupBase::PowerPickupBase() = default;

void PowerPickupBase::_notification(int p_what) {
    if (p_what == NOTIFICATION_READY) {
        base_visual_container = Object::cast_to<Node3D>(get_node_or_null(NodePath("BaseVisualContainer")));
        pickup_anchor = Object::cast_to<Node3D>(get_node_or_null(NodePath("PickupAnchor")));
        area = Object::cast_to<Area3D>(get_node_or_null(NodePath("Area3D")));
        ERR_FAIL_NULL_MSG(base_visual_container, "PowerPickupBase requiere BaseVisualContainer.");
        ERR_FAIL_NULL_MSG(pickup_anchor, "PowerPickupBase requiere PickupAnchor.");
        ERR_FAIL_NULL_MSG(area, "PowerPickupBase requiere Area3D.");

        area->set_collision_layer(0);
        area->set_collision_mask(1);
        area->set_monitoring(pickup_logic_enabled);
        area->set_monitorable(false);
        set_process(true);
        update_base_placeholder();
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
}

void PowerPickupBase::update_base_placeholder() {
    if (base_visual_container == nullptr) {
        return;
    }
    if (base_visual_container->get_child_count() > 0) {
        return;
    }
    MeshInstance3D *mesh_instance = memnew(MeshInstance3D);
    Ref<CylinderMesh> mesh;
    mesh.instantiate();
    mesh->set_top_radius(0.85);
    mesh->set_bottom_radius(0.85);
    mesh->set_height(0.20);
    mesh_instance->set_mesh(mesh);
    base_visual_container->add_child(mesh_instance);
}

void PowerPickupBase::refresh_pickup_model() {
    if (pickup_anchor == nullptr) {
        return;
    }
    for (int i = pickup_anchor->get_child_count() - 1; i >= 0; i--) {
        Node *child = pickup_anchor->get_child(i);
        if (child != nullptr) {
            child->queue_free();
        }
    }

    if (power_definition.is_valid() && power_definition->get_pickup_model_scene().is_valid()) {
        if (Engine::get_singleton() != nullptr && Engine::get_singleton()->is_editor_hint()) {
            return;
        }
        Node *model = power_definition->get_pickup_model_scene()->instantiate();
        if (model != nullptr) {
            pickup_anchor->add_child(model);
            return;
        }
    }

    MeshInstance3D *mesh_instance = memnew(MeshInstance3D);
    Ref<SphereMesh> mesh;
    mesh.instantiate();
    mesh->set_radius(0.32);
    mesh->set_height(0.64);
    mesh_instance->set_mesh(mesh);
    pickup_anchor->add_child(mesh_instance);
}

void PowerPickupBase::set_power_definition(const Ref<PowerDefinition> &p_value) {
    power_definition = p_value;
    if (is_inside_tree()) {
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
    if (area != nullptr) {
        area->set_monitoring(pickup_logic_enabled);
    }
}
bool PowerPickupBase::get_pickup_logic_enabled() const { return pickup_logic_enabled; }
