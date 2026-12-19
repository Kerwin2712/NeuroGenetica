#include "FreezePowerBehavior.hpp"

#include <godot_cpp/variant/variant.hpp>

using namespace godot;

bool FreezePowerBehavior::can_execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) const {
    return p_vehicle != nullptr
        && p_vehicle->is_inside_tree()
        && p_definition.is_valid()
        && p_definition->get_power_id() == StringName("freeze_effect")
        && p_vehicle->has_method("execute_freeze_power");
}

bool FreezePowerBehavior::execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) {
    if (!can_execute(p_vehicle, p_definition)) {
        return false;
    }

    const Variant result = p_vehicle->call("execute_freeze_power", p_definition);
    return result.get_type() == Variant::BOOL && static_cast<bool>(result);
}
