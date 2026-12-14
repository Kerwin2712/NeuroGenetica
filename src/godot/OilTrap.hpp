#pragma once

#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace godot {

/**
 * Trampa de aceite (charco en el suelo).
 *
 * Es un nodo de sólo detección: su Area3D usa las máscaras de los cuerpos de
 * los vehículos, de modo que el coche no frena ni choca contra el líquido.
 * Al entrar un vehículo se delega el efecto en el propio vehículo mediante el
 * método `apply_oil_effect(duration)`, manteniendo esta clase desacoplada de
 * Car3D y de la interfaz (la mancha en pantalla la gestiona el jugador).
 *
 * El visual vive dentro de `VisualContainer`, por lo que se puede sustituir el
 * cilindro temporal por cualquier modelo .glb desde el editor sin tocar C++.
 */
class OilTrap : public Node3D {
    GDCLASS(OilTrap, Node3D)

private:
    // Duración por defecto del efecto (inversión de controles + mancha).
    float effect_duration = 5.0f;
    // Si es true, el charco desaparece en cuanto lo pisa un vehículo.
    bool consume_on_trigger = true;
    // Evita activaciones repetidas cuando el charco se consume.
    bool triggered = false;

    Area3D *area = nullptr;
    Node3D *visual_container = nullptr;

    Node *find_car(Node3D *p_body) const;

protected:
    static void _bind_methods();
    void _notification(int p_what);

public:
    OilTrap();
    ~OilTrap() = default;

    void set_effect_duration(float p_value);
    float get_effect_duration() const;

    void set_consume_on_trigger(bool p_value);
    bool get_consume_on_trigger() const;

    // Callback conectado a la señal body_entered del Area3D.
    void _on_body_entered(Node3D *p_body);
};

} // namespace godot
