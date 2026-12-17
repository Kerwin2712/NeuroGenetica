#pragma once

#include "PowerDefinition.hpp"
#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/cylinder_mesh.hpp>
#include <godot_cpp/classes/box_mesh.hpp>

namespace godot {

class PowerPickupBase : public Node3D {
    GDCLASS(PowerPickupBase, Node3D)

private:
    Ref<PowerDefinition> power_definition;
    float float_height = 1.8f;
    float float_amplitude = 0.12f;
    float float_speed = 2.0f;
    float rotate_speed = 45.0f;
    bool pickup_logic_enabled = false;
    Node3D *base_visual_container = nullptr;
    Node3D *pickup_anchor = nullptr;
    Area3D *area = nullptr;
    float elapsed = 0.0f;

    void refresh_pickup_model();
    void update_base_placeholder();

protected:
    static void _bind_methods();
    void _notification(int p_what);

public:
    PowerPickupBase();
    ~PowerPickupBase() = default;

    void set_power_definition(const Ref<PowerDefinition> &p_value);
    Ref<PowerDefinition> get_power_definition() const;
    void set_float_height(float p_value);
    float get_float_height() const;
    void set_float_amplitude(float p_value);
    float get_float_amplitude() const;
    void set_float_speed(float p_value);
    float get_float_speed() const;
    void set_rotate_speed(float p_value);
    float get_rotate_speed() const;
    void set_pickup_logic_enabled(bool p_value);
    bool get_pickup_logic_enabled() const;
};

} // namespace godot
