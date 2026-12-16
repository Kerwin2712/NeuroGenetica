#include "OilTrap.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>

using namespace godot;

// Capa física de los vehículos. Tanto el nuevo `VehicleBody3D` como el legado
// `Car3D` viven en la capa 1; la capa 2 se reserva para suelo, muros y
// obstáculos sólidos. El Area3D del charco sólo debe ver la capa 1.
static constexpr int VEHICLE_COLLISION_LAYER = 1;

void OilTrap::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_effect_duration", "value"), &OilTrap::set_effect_duration);
    ClassDB::bind_method(D_METHOD("get_effect_duration"), &OilTrap::get_effect_duration);
    ClassDB::bind_method(D_METHOD("set_consume_on_trigger", "value"), &OilTrap::set_consume_on_trigger);
    ClassDB::bind_method(D_METHOD("get_consume_on_trigger"), &OilTrap::get_consume_on_trigger);

    ClassDB::bind_method(D_METHOD("_on_body_entered", "body"), &OilTrap::_on_body_entered);

    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "effect_duration", PROPERTY_HINT_RANGE, "0.1,20,0.1"), "set_effect_duration", "get_effect_duration");
    ADD_PROPERTY(PropertyInfo(Variant::BOOL, "consume_on_trigger"), "set_consume_on_trigger", "get_consume_on_trigger");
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
    // Si el charco se consume y ya se activó, no volver a aplicarlo.
    if (triggered && consume_on_trigger) {
        return;
    }

    Node *car = find_car(p_body);
    if (!car) {
        return;
    }

    // El vehículo gestiona la inversión de controles, el temporizador y la
    // mancha en pantalla (sólo si es el jugador humano).
    car->call("apply_oil_effect", effect_duration);

    if (consume_on_trigger) {
        triggered = true;

        // Desactivar la detección de forma diferida: este callback corre
        // durante el flush de señales de física.
        area->set_deferred("monitoring", false);
        area->set_deferred("monitorable", false);

        // Ocultar el visual y liberar el charco al final del frame.
        visual_container->set_visible(false);
        queue_free();
    }
}
