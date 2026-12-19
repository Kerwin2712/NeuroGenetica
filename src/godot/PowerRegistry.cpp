#include "PowerRegistry.hpp"
#include "FreezePowerBehavior.hpp"
#include "OilTrapPowerBehavior.hpp"

using namespace godot;

std::unordered_map<StringName, std::unique_ptr<PowerBehavior>> PowerRegistry::behaviors;

void PowerRegistry::_bind_methods() {
    ClassDB::bind_static_method("PowerRegistry", D_METHOD("execute_power_variant", "vehicle", "definition"), &PowerRegistry::execute_power_variant);
}

void PowerRegistry::initialize() {
    static bool initialized = false;
    if (initialized) {
        return;
    }
    initialized = true;
    register_behavior(StringName("oil_trap"), new OilTrapPowerBehavior());
    register_behavior(StringName("freeze_effect"), new FreezePowerBehavior());
}

void PowerRegistry::register_behavior(const StringName &p_power_id, PowerBehavior *p_behavior) {
    if (p_behavior == nullptr) {
        return;
    }
    behaviors[p_power_id] = std::unique_ptr<PowerBehavior>(p_behavior);
}

bool PowerRegistry::execute_power(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) {
    if (p_vehicle == nullptr || p_definition.is_null()) {
        return false;
    }
    const StringName power_id = p_definition->get_power_id();
    auto it = behaviors.find(power_id);
    if (it == behaviors.end() || it->second == nullptr) {
        return false;
    }
    if (!it->second->can_execute(p_vehicle, p_definition)) {
        return false;
    }
    return it->second->execute(p_vehicle, p_definition);
}

bool PowerRegistry::execute_power_variant(Node3D *p_vehicle, Ref<PowerDefinition> p_definition) {
    return execute_power(p_vehicle, p_definition);
}
