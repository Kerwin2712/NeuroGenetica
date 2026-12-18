#pragma once

#include "PowerDefinition.hpp"
#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/timer.hpp>
#include <cstdint>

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
    float respawn_time = 5.0f;
    bool allow_ai_pickup = false;
    bool is_available = true;
    bool respawn_rearm_pending = false;
    int respawn_rearm_physics_frames = 0;
    Node3D *pickup_anchor = nullptr;
    Area3D *area = nullptr;
    Timer *respawn_timer = nullptr;
    uint64_t pickup_model_instance_id = 0;
    float elapsed = 0.0f;

    void refresh_pickup_model();
    void sync_monitoring();
    Node *find_vehicle(Node *p_candidate) const;
    bool vehicle_is_player(Node *p_vehicle) const;
    void _on_body_entered(Node3D *p_body);
    void _on_respawn_timeout();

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
    void set_respawn_time(float p_value);
    float get_respawn_time() const;
    void set_allow_ai_pickup(bool p_value);
    bool get_allow_ai_pickup() const;
};

} // namespace godot
