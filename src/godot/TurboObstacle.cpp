#include "TurboObstacle.hpp"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/core/memory.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>

using namespace godot;

void TurboObstacle::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_turbo_recharge_percent", "value"), &TurboObstacle::set_turbo_recharge_percent);
    ClassDB::bind_method(D_METHOD("get_turbo_recharge_percent"), &TurboObstacle::get_turbo_recharge_percent);
    ClassDB::bind_method(D_METHOD("set_destroy_disappear_delay", "value"), &TurboObstacle::set_destroy_disappear_delay);
    ClassDB::bind_method(D_METHOD("get_destroy_disappear_delay"), &TurboObstacle::get_destroy_disappear_delay);

    ClassDB::bind_method(D_METHOD("_on_body_entered", "body"), &TurboObstacle::_on_body_entered);
    ClassDB::bind_method(D_METHOD("_on_disappear_timeout"), &TurboObstacle::_on_disappear_timeout);

    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "turbo_recharge_percent", PROPERTY_HINT_RANGE, "0,100,1"), "set_turbo_recharge_percent", "get_turbo_recharge_percent");
    ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "destroy_disappear_delay", PROPERTY_HINT_RANGE, "0,10,0.1"), "set_destroy_disappear_delay", "get_destroy_disappear_delay");
}

TurboObstacle::TurboObstacle() = default;

void TurboObstacle::_notification(int p_what) {
    if (p_what != NOTIFICATION_READY) {
        return;
    }

    area = Object::cast_to<Area3D>(get_node_or_null(NodePath("Area3D")));
    visual_intact = Object::cast_to<Node3D>(get_node_or_null(NodePath("VisualIntact")));
    visual_destroyed = Object::cast_to<Node3D>(get_node_or_null(NodePath("VisualDestroyed")));

    ERR_FAIL_NULL_MSG(area, "TurboObstacle requiere un nodo hijo Area3D.");
    ERR_FAIL_NULL_MSG(visual_intact, "TurboObstacle requiere un nodo hijo VisualIntact.");
    ERR_FAIL_NULL_MSG(visual_destroyed, "TurboObstacle requiere un nodo hijo VisualDestroyed.");

    // Estado inicial: versión sana visible y versión destruida oculta.
    visual_intact->set_visible(true);
    visual_destroyed->set_visible(false);

    // Área sólo de detección (no frena físicamente al coche).
    // Capa 1 = cuerpos de vehículos (RigidBody3D "Ball").
    area->set_collision_layer(0);
    area->set_collision_mask(1);
    area->set_monitoring(true);
    area->set_monitorable(true);
    area->connect("body_entered", callable_mp(this, &TurboObstacle::_on_body_entered));

    // Temporizador interno para retirar el obstáculo tras destruirse.
    disappear_timer = memnew(Timer);
    disappear_timer->set_one_shot(true);
    disappear_timer->set_wait_time(MAX(destroy_disappear_delay, 0.01f));
    add_child(disappear_timer);
    disappear_timer->connect("timeout", callable_mp(this, &TurboObstacle::_on_disappear_timeout));
}

void TurboObstacle::set_turbo_recharge_percent(float p_value) {
    turbo_recharge_percent = CLAMP(p_value, 0.0f, 100.0f);
}

float TurboObstacle::get_turbo_recharge_percent() const {
    return turbo_recharge_percent;
}

void TurboObstacle::set_destroy_disappear_delay(float p_value) {
    destroy_disappear_delay = MAX(p_value, 0.0f);
}

float TurboObstacle::get_destroy_disappear_delay() const {
    return destroy_disappear_delay;
}

Node *TurboObstacle::find_car(Node3D *p_body) const {
    if (!p_body) {
        return nullptr;
    }
    Node *node = p_body;
    while (node) {
        if (node->has_method("recharge_turbo")) {
            return node;
        }
        node = node->get_parent();
    }
    return nullptr;
}

void TurboObstacle::_on_body_entered(Node3D *p_body) {
    if (destroyed) {
        return;
    }

    Node *car = find_car(p_body);
    if (!car) {
        return;
    }

    destroyed = true;

    // Evitar que el mismo obstáculo se active varias veces. El cambio se difiere
    // porque este callback se ejecuta durante el flush de señales de física.
    area->set_deferred("monitoring", false);
    area->set_deferred("monitorable", false);

    // Recargar el turbo del vehículo que realizó el choque.
    car->call("recharge_turbo", turbo_recharge_percent);

    // Cambiar el estado visual prototipo.
    visual_intact->set_visible(false);
    visual_destroyed->set_visible(true);

    // Programar la desaparición del obstáculo.
    if (disappear_timer) {
        disappear_timer->set_wait_time(MAX(destroy_disappear_delay, 0.01f));
        disappear_timer->start();
    }
}

void TurboObstacle::_on_disappear_timeout() {
    queue_free();
}
