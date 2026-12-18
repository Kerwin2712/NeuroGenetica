#pragma once

#include "PowerBehavior.hpp"
#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <unordered_map>
#include <memory>

namespace godot {

class PowerRegistry : public Node {
    GDCLASS(PowerRegistry, Node)

private:
    static std::unordered_map<StringName, std::unique_ptr<PowerBehavior>> behaviors;

protected:
    static void _bind_methods();

public:
    static void initialize();
    static void register_behavior(const StringName &p_power_id, PowerBehavior *p_behavior);
    static bool execute_power(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition);

    static bool execute_power_variant(Node3D *p_vehicle, Ref<PowerDefinition> p_definition);
};

} // namespace godot
