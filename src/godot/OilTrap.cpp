#include "OilTrap.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>

using namespace godot;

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

    // Área sólo de detección (no frena físicamente al coche).
    // Capa 1 = cuerpos de vehículos (RigidBody3D "Ball").
    area->set_collision_layer(0);
    area->set_collision_mask(1);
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
    // Sin acoplarse a Car3D: se acepta cualquier nodo con apply_oil_effect.
    Node *node = p_body;
    while (node) {
        if (node->has_method("apply_oil_effect")) {
            return node;
        }
        node = node->get_parent();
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
