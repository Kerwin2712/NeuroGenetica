#include "VehiclePowerSystem.hpp"
#include "PowerRegistry.hpp"

#include <godot_cpp/classes/input_event_key.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/resource_loader.hpp>
#include <godot_cpp/core/error_macros.hpp>

using namespace godot;

static const char *POWER_RESOURCE_PATH = "res://resources/powers/oil_trap_power.tres";

void VehiclePowerSystem::_bind_methods() {
    ClassDB::bind_method(D_METHOD("try_add_power", "power"), &VehiclePowerSystem::try_add_power);
    ClassDB::bind_method(D_METHOD("try_use_power"), &VehiclePowerSystem::try_use_power);
    ClassDB::bind_method(D_METHOD("has_free_slot"), &VehiclePowerSystem::has_free_slot);
    ClassDB::bind_method(D_METHOD("get_power_in_slot", "index"), &VehiclePowerSystem::get_power_in_slot);
    ClassDB::bind_method(D_METHOD("get_power_count"), &VehiclePowerSystem::get_power_count);
    ClassDB::bind_method(D_METHOD("clear_powers"), &VehiclePowerSystem::clear_powers);

    ADD_SIGNAL(MethodInfo("powers_changed"));
}

VehiclePowerSystem::VehiclePowerSystem() {
    powers.resize(2);
}

void VehiclePowerSystem::_notification(int p_what) {
    if (p_what == NOTIFICATION_READY) {
        set_process_input(true);
    }
}

bool VehiclePowerSystem::try_add_power(const Variant &p_power) {
    Ref<PowerDefinition> def;
    if (p_power.get_type() == Variant::OBJECT) {
        Object *object = p_power;
        def = Ref<PowerDefinition>(Object::cast_to<PowerDefinition>(object));
    } else if (p_power.get_type() == Variant::STRING || p_power.get_type() == Variant::STRING_NAME) {
        const String id = p_power.operator String();
        if (id == "oil_trap") {
            Ref<Resource> loaded = ResourceLoader::get_singleton()->load(POWER_RESOURCE_PATH);
            if (loaded.is_valid()) {
                def = Ref<PowerDefinition>(Object::cast_to<PowerDefinition>(loaded.ptr()));
            }
        }
    }
    if (def.is_null() || !has_free_slot()) {
        return false;
    }
    for (int i = 0; i < 2; i++) {
        Variant value = powers[i];
        if (value.get_type() == Variant::NIL) {
            powers[i] = def;
            emit_signal("powers_changed");
            return true;
        }
    }
    return false;
}

bool VehiclePowerSystem::try_use_power() {
    if (powers.size() < 1) {
        return false;
    }
    Ref<PowerDefinition> def = get_power_in_slot(0);
    if (def.is_null()) {
        return false;
    }
    Node3D *vehicle = Object::cast_to<Node3D>(get_parent());
    if (vehicle == nullptr) {
        vehicle = Object::cast_to<Node3D>(get_owner());
    }
    if (vehicle == nullptr) {
        ERR_PRINT("VehiclePowerSystem: no se pudo resolver el vehículo propietario del inventario.");
        return false;
    }
    if (!PowerRegistry::execute_power(vehicle, def)) {
        return false;
    }
    powers[0] = powers[1];
    powers[1] = Variant();
    emit_signal("powers_changed");
    return true;
}

bool VehiclePowerSystem::has_free_slot() const {
    for (int i = 0; i < 2; i++) {
        if (powers[i].get_type() == Variant::NIL) {
            return true;
        }
    }
    return false;
}

Ref<PowerDefinition> VehiclePowerSystem::get_power_in_slot(int p_index) const {
    if (p_index < 0 || p_index >= 2) {
        return Ref<PowerDefinition>();
    }
    Variant value = powers[p_index];
    if (value.get_type() != Variant::OBJECT) {
        return Ref<PowerDefinition>();
    }
    Object *object = value;
    return Ref<PowerDefinition>(Object::cast_to<PowerDefinition>(object));
}

int VehiclePowerSystem::get_power_count() const {
    int count = 0;
    for (int i = 0; i < 2; i++) {
        if (powers[i].get_type() != Variant::NIL) {
            count++;
        }
    }
    return count;
}

void VehiclePowerSystem::clear_powers() {
    if (get_power_count() == 0) {
        return;
    }
    powers[0] = Variant();
    powers[1] = Variant();
    emit_signal("powers_changed");
}

void VehiclePowerSystem::_input(const Ref<InputEvent> &p_event) {
    InputEventKey *key_event = Object::cast_to<InputEventKey>(p_event.ptr());
    if (key_event == nullptr || !key_event->is_pressed() || key_event->is_echo()) {
        return;
    }

    Node *vehicle = get_parent();
    if (vehicle == nullptr || !vehicle->has_method("try_use_power")) {
        vehicle = get_owner();
    }
    if (vehicle == nullptr) {
        return;
    }

    const Variant slot_value = vehicle->get("manual_control_slot");
    if (slot_value.get_type() != Variant::INT) {
        return;
    }

    const int slot = (int)slot_value;
    if ((slot == 0 && p_event->is_action_pressed(StringName("usar_poder_j1"))) ||
        (slot == 1 && p_event->is_action_pressed(StringName("usar_poder_j2")))) {
        try_use_power();
    }
}
