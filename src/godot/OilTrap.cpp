#include "OilTrap.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/time.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/core/memory.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>

#include <algorithm>

using namespace godot;

// Capa física de los vehículos. Tanto el nuevo `VehicleBody3D` como el legado
// `Car3D` viven en la capa 1; la capa 2 se reserva para suelo, muros y
// obstáculos sólidos. El Area3D del charco sólo debe ver la capa 1.
static constexpr int VEHICLE_COLLISION_LAYER = 1;
static constexpr uint64_t SOURCE_IMMUNITY_DURATION_MSEC = 750;

void OilTrap::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_effect_duration", "value"), &OilTrap::set_effect_duration);
    ClassDB::bind_method(D_METHOD("get_effect_duration"), &OilTrap::get_effect_duration);
    ClassDB::bind_method(D_METHOD("set_consume_on_trigger", "value"), &OilTrap::set_consume_on_trigger);
    ClassDB::bind_method(D_METHOD("get_consume_on_trigger"), &OilTrap::get_consume_on_trigger);
    ClassDB::bind_method(D_METHOD("set_disappear_delay", "value"), &OilTrap::set_disappear_delay);
    ClassDB::bind_method(D_METHOD("get_disappear_delay"), &OilTrap::get_disappear_delay);

    ClassDB::bind_method(D_METHOD("_on_body_entered", "body"), &OilTrap::_on_body_entered);
    ClassDB::bind_method(D_METHOD("_on_body_exited", "body"), &OilTrap::_on_body_exited);
    ClassDB::bind_method(D_METHOD("_on_disappear_timeout"), &OilTrap::_on_disappear_timeout);

    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "effect_duration", PROPERTY_HINT_RANGE, "0.1,20,0.1"), "set_effect_duration", "get_effect_duration");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "consume_on_trigger"), "set_consume_on_trigger", "get_consume_on_trigger");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "disappear_delay", PROPERTY_HINT_RANGE, "0,10,0.1"), "set_disappear_delay", "get_disappear_delay");
}

OilTrap::OilTrap() = default;

void OilTrap::_notification(int p_what) {
    if (p_what != NOTIFICATION_READY) {
        return;
    }

    area = Object::cast_to<Area3D>(get_node_or_null(NodePath("Area3D")));
    visual_container = Object::cast_to<Node3D>(get_node_or_null(NodePath("VisualContainer")));

    ERR_FAIL_NULL_MSG(area, "OilTrap requiere un nodo hijo Area3D.");
    ERR_FAIL_NULL_MSG(visual_container, "OilTrap requiere un nodo hijo VisualContainer.");

    // Área sólo de detección (no frena físicamente al coche): capa 0 para no
    // ser detectada por otros cuerpos y máscara de la capa física de vehículos.
    area->set_collision_layer(0);
    area->set_collision_mask(VEHICLE_COLLISION_LAYER);
    area->set_monitoring(true);
    area->set_monitorable(true);
    area->connect("body_entered", callable_mp(this, &OilTrap::_on_body_entered));
    area->connect("body_exited", callable_mp(this, &OilTrap::_on_body_exited));

    // Temporizador interno de permanencia tras el primer impacto. El efecto de
    // cada vehículo tiene su propio temporizador dentro del vehículo, así que
    // liberar este nodo al agotarse el margen no cancela efectos en curso.
    disappear_timer = memnew(Timer);
    disappear_timer->set_one_shot(true);
    disappear_timer->set_wait_time(MAX(disappear_delay, 0.01f));
    add_child(disappear_timer);
    disappear_timer->connect("timeout", callable_mp(this, &OilTrap::_on_disappear_timeout));

    const Variant source_id_value = get_meta("source_vehicle_id", 0);
    if (source_id_value.get_type() == Variant::INT && static_cast<int64_t>(source_id_value) != 0) {
        source_immunity_until_msec = Time::get_singleton()->get_ticks_msec() + SOURCE_IMMUNITY_DURATION_MSEC;
    }
}

void OilTrap::set_effect_duration(float p_value) {
    effect_duration = MAX(p_value, 0.0f);
}

float OilTrap::get_effect_duration() const {
    return effect_duration;
}

void OilTrap::set_consume_on_trigger(bool p_value) {
    consume_on_trigger = p_value;
}

bool OilTrap::get_consume_on_trigger() const {
    return consume_on_trigger;
}

void OilTrap::set_disappear_delay(float p_value) {
    disappear_delay = MAX(p_value, 0.0f);
    if (disappear_timer && !disappear_started) {
        disappear_timer->set_wait_time(MAX(disappear_delay, 0.01f));
    }
}

float OilTrap::get_disappear_delay() const {
    return disappear_delay;
}

bool OilTrap::is_vehicle_affected(uint64_t p_instance_id) const {
    return std::find(affected_vehicles.begin(), affected_vehicles.end(), p_instance_id) != affected_vehicles.end();
}

void OilTrap::remember_vehicle(uint64_t p_instance_id) {
    if (!is_vehicle_affected(p_instance_id)) {
        affected_vehicles.push_back(p_instance_id);
    }
}

void OilTrap::forget_vehicle(uint64_t p_instance_id) {
    affected_vehicles.erase(
        std::remove(affected_vehicles.begin(), affected_vehicles.end(), p_instance_id),
        affected_vehicles.end()
    );
}

Node *OilTrap::find_car(Node3D *p_body) const {
    if (!p_body) {
        return nullptr;
    }
    // Sin acoplarse a un modelo concreto: se acepta cualquier nodo con
    // apply_oil_effect. Se sube por los padres porque el cuerpo que entra en
    // el Area3D puede ser un hijo del vehículo (p. ej. la "Ball" de Car3D).
    Node *node = p_body;
    while (node) {
        if (node->has_method("apply_oil_effect")) {
            return node;
        }
        node = node->get_parent();
    }

    // Respaldo: algunos modelos anidan el cuerpo físico dentro de una escena
    // empaquetada y el vehículo se resuelve a través del propietario de escena.
    Node *owner = p_body->get_owner();
    while (owner) {
        if (owner->has_method("apply_oil_effect")) {
            return owner;
        }
        owner = owner->get_parent();
    }
    return nullptr;
}

void OilTrap::_on_body_entered(Node3D *p_body) {
    if (released) {
        return;
    }

    Node *car = find_car(p_body);
    if (!car) {
        return;
    }

    Variant source_id_value = get_meta("source_vehicle_id", 0);
    if (source_id_value.get_type() == Variant::INT) {
        const uint64_t source_id = static_cast<uint64_t>((int64_t)source_id_value);
        if (source_id != 0 && car->get_instance_id() == source_id &&
            Time::get_singleton()->get_ticks_msec() < source_immunity_until_msec) {
            return;
        }
    }

    // Un mismo vehículo puede entrar con varias ruedas/cuerpos o rebotar: se
    // registra su ID para aplicar el efecto una sola vez por esta instancia.
    const uint64_t car_id = car->get_instance_id();
    if (is_vehicle_affected(car_id)) {
        return;
    }
    remember_vehicle(car_id);

    // El vehículo gestiona la inversión de controles, su propio temporizador y
    // la mancha en pantalla (sólo si es el jugador humano correspondiente).
    car->call("apply_oil_effect", effect_duration);

    if (consume_on_trigger && !disappear_started) {
        disappear_started = true;

        const float delay = MAX(disappear_delay, 0.0f);
        if (delay <= 0.0f) {
            _on_disappear_timeout();
            return;
        }
        if (disappear_timer) {
            disappear_timer->set_wait_time(delay);
            disappear_timer->start();
        }
    }
}

void OilTrap::_on_body_exited(Node3D *p_body) {
    // En charcos persistentes el vehículo puede volver a pisarlo en otra vuelta.
    if (consume_on_trigger) {
        return;
    }
    Node *car = find_car(p_body);
    if (!car) {
        return;
    }
    forget_vehicle(car->get_instance_id());
}

void OilTrap::_on_disappear_timeout() {
    if (released) {
        return;
    }
    released = true;

    // Desactivar la detección de forma diferida y liberar el charco. El efecto
    // de cada vehículo afectado sigue corriendo en su propio temporizador.
    if (area) {
        area->set_deferred("monitoring", false);
        area->set_deferred("monitorable", false);
    }
    queue_free();
}
