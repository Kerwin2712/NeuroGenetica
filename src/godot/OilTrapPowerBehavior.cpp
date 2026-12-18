#include "OilTrapPowerBehavior.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/resource_loader.hpp>
#include <godot_cpp/classes/packed_scene.hpp>
#include <godot_cpp/classes/world3d.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/transform3d.hpp>

using namespace godot;

bool OilTrapPowerBehavior::can_execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) const {
    return p_vehicle != nullptr && p_vehicle->is_inside_tree() && p_definition.is_valid() &&
        p_vehicle->get_parent() != nullptr;
}

bool OilTrapPowerBehavior::execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) {
    if (!can_execute(p_vehicle, p_definition)) {
        ERR_PRINT("OilTrapPowerBehavior: el vehículo, su padre o la definición no están disponibles.");
        return false;
    }

    Ref<PackedScene> spawn_scene = p_definition->get_spawn_scene();
    if (spawn_scene.is_null()) {
        Ref<Resource> loaded_scene = ResourceLoader::get_singleton()->load(
            "res://scenes/Trampas/oil_trap.tscn"
        );
        spawn_scene = Ref<PackedScene>(Object::cast_to<PackedScene>(loaded_scene.ptr()));
    }
    if (spawn_scene.is_null()) {
        ERR_FAIL_V_MSG(false, "No se pudo cargar la escena de la trampa de aceite.");
    }

    Node *spawn_root = p_vehicle->get_parent();
    if (spawn_root == nullptr) {
        ERR_PRINT("OilTrapPowerBehavior: el vehículo no tiene un contenedor de mundo para la trampa.");
        return false;
    }
    Node3D *spawn_root_3d = Object::cast_to<Node3D>(spawn_root);
    if (spawn_root_3d == nullptr) {
        ERR_PRINT("OilTrapPowerBehavior: el padre del vehículo no es un Node3D del mundo compartido.");
        return false;
    }

    Node *instance = spawn_scene->instantiate();
    Node3D *trap = Object::cast_to<Node3D>(instance);
    if (trap == nullptr) {
        if (instance != nullptr) {
            instance->queue_free();
        }
        ERR_PRINT("OilTrapPowerBehavior: spawn_scene no produjo una escena raíz Node3D.");
        return false;
    }

    Vector3 forward = p_vehicle->get_global_transform().basis.get_column(2).normalized();
    forward.y = 0.0;
    if (forward.length_squared() < 0.0001) {
        forward = Vector3(0.0, 0.0, 1.0);
    }
    Vector3 spawn_position = p_vehicle->get_global_position() - forward.normalized() * 3.0;
    spawn_position.y = p_vehicle->get_global_position().y + 5.0;

    Ref<World3D> world = p_vehicle->get_world_3d();
    if (world.is_valid()) {
        PhysicsDirectSpaceState3D *space = world->get_direct_space_state();
        if (space != nullptr) {
            Ref<PhysicsRayQueryParameters3D> query = PhysicsRayQueryParameters3D::create(
                spawn_position,
                spawn_position - Vector3(0.0, 15.0, 0.0),
                2
            );
            query->set_collide_with_areas(false);
            Dictionary hit = space->intersect_ray(query);
            const Variant hit_position = hit.get("position", Variant());
            if (hit_position.get_type() == Variant::VECTOR3) {
                spawn_position.y = Vector3(hit_position).y + 0.005;
            } else {
                WARN_PRINT("OilTrapPowerBehavior: no se encontró el asfalto bajo el punto de lanzamiento; se usa altura de respaldo.");
                spawn_position.y = p_vehicle->get_global_position().y - 0.25;
            }
        } else {
            WARN_PRINT("OilTrapPowerBehavior: el estado físico 3D no está disponible; se usa altura de respaldo.");
            spawn_position.y = p_vehicle->get_global_position().y - 0.25;
        }
    } else {
        WARN_PRINT("OilTrapPowerBehavior: el vehículo no tiene World3D; se usa altura de respaldo.");
        spawn_position.y = p_vehicle->get_global_position().y - 0.25;
    }

    trap->set_meta("source_vehicle_id", (int64_t)p_vehicle->get_instance_id());
    Transform3D trap_global_transform = trap->get_global_transform();
    trap_global_transform.origin = spawn_position;
    trap->set_transform(spawn_root_3d->get_global_transform().affine_inverse() * trap_global_transform);
    spawn_root->add_child(trap);
    return true;
}
