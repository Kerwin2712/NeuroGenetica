#pragma once

#include "PowerBehavior.hpp"

namespace godot {

class OilTrapPowerBehavior : public PowerBehavior {
public:
    bool can_execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) const override;
    bool execute(Node3D *p_vehicle, const Ref<PowerDefinition> &p_definition) override;
};

} // namespace godot
