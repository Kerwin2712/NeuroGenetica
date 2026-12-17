#include "PowerDefinition.hpp"

using namespace godot;

void PowerDefinition::_bind_methods() {
    ClassDB::bind_method(D_METHOD("set_power_id", "value"), &PowerDefinition::set_power_id);
    ClassDB::bind_method(D_METHOD("get_power_id"), &PowerDefinition::get_power_id);
    ClassDB::bind_method(D_METHOD("set_display_name", "value"), &PowerDefinition::set_display_name);
    ClassDB::bind_method(D_METHOD("get_display_name"), &PowerDefinition::get_display_name);
    ClassDB::bind_method(D_METHOD("set_pickup_model_scene", "value"), &PowerDefinition::set_pickup_model_scene);
    ClassDB::bind_method(D_METHOD("get_pickup_model_scene"), &PowerDefinition::get_pickup_model_scene);
    ClassDB::bind_method(D_METHOD("set_hud_icon", "value"), &PowerDefinition::set_hud_icon);
    ClassDB::bind_method(D_METHOD("get_hud_icon"), &PowerDefinition::get_hud_icon);
    ClassDB::bind_method(D_METHOD("set_spawn_scene", "value"), &PowerDefinition::set_spawn_scene);
    ClassDB::bind_method(D_METHOD("get_spawn_scene"), &PowerDefinition::get_spawn_scene);

    ADD_PROPERTY(PropertyInfo(Variant::STRING_NAME, "power_id"), "set_power_id", "get_power_id");
    ADD_PROPERTY(PropertyInfo(Variant::STRING, "display_name"), "set_display_name", "get_display_name");
    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "pickup_model_scene", PROPERTY_HINT_RESOURCE_TYPE, "PackedScene"), "set_pickup_model_scene", "get_pickup_model_scene");
    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "hud_icon", PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_hud_icon", "get_hud_icon");
    ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "spawn_scene", PROPERTY_HINT_RESOURCE_TYPE, "PackedScene"), "set_spawn_scene", "get_spawn_scene");
}

PowerDefinition::PowerDefinition() = default;

void PowerDefinition::set_power_id(const StringName &p_value) { power_id = p_value; }
StringName PowerDefinition::get_power_id() const { return power_id; }
void PowerDefinition::set_display_name(const String &p_value) { display_name = p_value; }
String PowerDefinition::get_display_name() const { return display_name; }
void PowerDefinition::set_pickup_model_scene(const Ref<PackedScene> &p_value) { pickup_model_scene = p_value; }
Ref<PackedScene> PowerDefinition::get_pickup_model_scene() const { return pickup_model_scene; }
void PowerDefinition::set_hud_icon(const Ref<Texture2D> &p_value) { hud_icon = p_value; }
Ref<Texture2D> PowerDefinition::get_hud_icon() const { return hud_icon; }
void PowerDefinition::set_spawn_scene(const Ref<PackedScene> &p_value) { spawn_scene = p_value; }
Ref<PackedScene> PowerDefinition::get_spawn_scene() const { return spawn_scene; }
