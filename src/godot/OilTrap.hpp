#pragma once

#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/timer.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <cstdint>
#include <vector>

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
 * Si `consume_on_trigger` es true, el charco sigue visible y detectando durante
 * `disappear_delay` segundos desde el primer impacto válido, de modo que otros
 * vehículos que lo pisen en ese margen también reciben el efecto completo; al
 * agotarse el margen se desactiva el área y se libera el nodo. Cada vehículo se
 * registra por su `get_instance_id()` para no repetir el efecto por rebotes o
 * ruedas del mismo coche.
 *
 * El visual vive dentro de `VisualContainer`, por lo que se puede sustituir la
 * malla temporal por cualquier modelo .glb desde el editor sin tocar C++.
 */
class OilTrap : public Node3D {
    GDCLASS(OilTrap, Node3D)

private:
    // Duración por defecto del efecto (inversión de controles + mancha).
    float effect_duration = 5.0f;
    // Si es true, el charco desaparece tras `disappear_delay` segundos.
    bool consume_on_trigger = true;
    // Segundos que el charco permanece activo desde el primer impacto válido.
    float disappear_delay = 1.5f;

    // La cuenta regresiva de desaparición ya se inició.
    bool disappear_started = false;
    // El charco ya pidió su liberación (evita activaciones posteriores).
    bool released = false;
    // Margen breve para que el emisor pueda alejarse antes de que el charco lo afecte.
    uint64_t source_immunity_until_msec = 0;

    Area3D *area = nullptr;
    Node3D *visual_container = nullptr;
    Timer *disappear_timer = nullptr;

    // IDs de instancia de vehículos afectados por esta instancia de OilTrap.
    std::vector<uint64_t> affected_vehicles;

    bool is_vehicle_affected(uint64_t p_instance_id) const;
    void remember_vehicle(uint64_t p_instance_id);
    void forget_vehicle(uint64_t p_instance_id);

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

    void set_disappear_delay(float p_value);
    float get_disappear_delay() const;

    // Callbacks conectados a las señales del Area3D y del Timer interno.
    void _on_body_entered(Node3D *p_body);
    void _on_body_exited(Node3D *p_body);
    void _on_disappear_timeout();
};

} // namespace godot
