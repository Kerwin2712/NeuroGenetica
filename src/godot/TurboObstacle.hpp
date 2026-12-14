#pragma once

#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/timer.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace godot {

/**
 * Obstáculo destructible que recarga el turbo del vehículo al chocar.
 *
 * La lógica no depende de mallas ni tamaños concretos: sólo localiza los nodos
 * VisualIntact y VisualDestroyed de la escena y alterna su visibilidad. Así los
 * prototipos visuales se pueden sustituir por modelos .glb sin tocar este código.
 */
class TurboObstacle : public Node3D {
    GDCLASS(TurboObstacle, Node3D)

private:
    float turbo_recharge_percent = 25.0f;
    float destroy_disappear_delay = 3.0f;
    bool destroyed = false;

    Area3D *area = nullptr;
    Node3D *visual_intact = nullptr;
    Node3D *visual_destroyed = nullptr;
    Timer *disappear_timer = nullptr;

    Node *find_car(Node3D *p_body) const;

protected:
    static void _bind_methods();
    void _notification(int p_what);

public:
    TurboObstacle();
    ~TurboObstacle() = default;

    void set_turbo_recharge_percent(float p_value);
    float get_turbo_recharge_percent() const;

    void set_destroy_disappear_delay(float p_value);
    float get_destroy_disappear_delay() const;

    // Callbacks conectados a las señales del Area3D y del Timer interno.
    void _on_body_entered(Node3D *p_body);
    void _on_disappear_timeout();
};

} // namespace godot
