#pragma once

#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace godot {

/**
 * Trampa de aceite (charco en el suelo).
 *
 * Es un nodo de sólo detección: su Area3D usa la capa física de los vehículos
 * (capa 1, compartida por `VehicleBody3D` y el legado `Car3D`), de modo que el
 * coche no frena ni choca contra el líquido. Al entrar un vehículo se delega el
 * efecto en el propio vehículo mediante el método `apply_oil_effect(duration)`,
 * manteniendo esta clase desacoplada del modelo concreto y de la interfaz (la
 * mancha en pantalla la gestiona el propio jugador).
 *
 * La detección es tolerante al anidamiento: se busca el vehículo subiendo por
 * los padres del cuerpo que entra y, si hiciera falta, por su propietario de
 * escena. Así funciona tanto con el nuevo `VehicleBody3D` como con vehículos
 * cuyos cuerpos físicos son nodos hijos.
 *
 * El visual vive dentro de `VisualContainer`, por lo que se puede sustituir la
 * malla temporal por cualquier modelo .glb desde el editor sin tocar C++.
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
