#pragma once

#include "PowerDefinition.hpp"
#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/input_event.hpp>
#include <godot_cpp/variant/array.hpp>

namespace godot {

class VehiclePowerSystem : public Node {
    GDCLASS(VehiclePowerSystem, Node)

private:
    Array powers;

protected:
    static void _bind_methods();
    void _notification(int p_what);

public:
    VehiclePowerSystem();
    ~VehiclePowerSystem() = default;

    bool try_add_power(const Variant &p_power);
    bool try_use_power();
    bool has_free_slot() const;
    Ref<PowerDefinition> get_power_in_slot(int p_index) const;
    int get_power_count() const;
    void clear_powers();

    void _input(const Ref<InputEvent> &p_event) override;
};

} // namespace godot
