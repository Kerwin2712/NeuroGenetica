#include "OilTrapPowerBehavior.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/resource_loader.hpp>
#include <godot_cpp/classes/packed_scene.hpp>
#include <godot_cpp/variant/transform3d.hpp>

using namespace godot;

bool OilTrapPowerBehavior::can_execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) const {
    return p_vehicle != nullptr && p_vehicle->is_inside_tree() && p_definition.is_valid();
}

bool OilTrapPowerBehavior::execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) {
    if (!can_execute(p_vehicle, p_definition)) {
        return false;
    }

    Ref<PackedScene> spawn_scene = p_definition->get_spawn_scene();
    if (spawn_scene.is_null()) {
        spawn_scene = ResourceLoader::get_singleton()->load("res://scenes/Trampas/oil_trap.tscn");
    }
    if (spawn_scene.is_null()) {
        ERR_FAIL_V_MSG(false, "No se pudo cargar la escena de la trampa de aceite.");
    }

    Node *spawn_root = p_vehicle->get_parent();
    if (spawn_root == nullptr) {
        return false;
    }

    Node *instance = spawn_scene->instantiate();
    Node3D *trap = Object::cast_to<Node3D>(instance);
    if (trap == nullptr) {
        if (instance != nullptr) {
            instance->queue_free();
        }
        return false;
    }

    Vector3 forward = p_vehicle->get_global_transform().basis.get_column(2).normalized();
    forward.y = 0.0;
    if (forward.length_squared() < 0.0001) {
        forward = Vector3(0.0, 0.0, 1.0);
    }
    Vector3 spawn_position = p_vehicle->get_global_position() - forward.normalized() * 3.0;
    spawn_position.y = p_vehicle->get_global_position().y - 0.25;

    trap->set_meta("source_vehicle_id", (int64_t)p_vehicle->get_instance_id());
    spawn_root->add_child(trap);
    trap->set_global_position(spawn_position);
    return true;
}
