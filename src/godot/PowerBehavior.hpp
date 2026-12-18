#pragma once

#include "PowerDefinition.hpp"
#include <godot_cpp/classes/node3d.hpp>

namespace godot {

class PowerBehavior {
public:
    virtual ~PowerBehavior() = default;
    virtual bool can_execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) const = 0;
    virtual bool execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) = 0;
};

} // namespace godot
