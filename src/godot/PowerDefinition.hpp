#pragma once

#include <godot_cpp/classes/resource.hpp>
#include <godot_cpp/classes/packed_scene.hpp>
#include <godot_cpp/classes/texture2d.hpp>

namespace godot {

class PowerDefinition : public Resource {
    GDCLASS(PowerDefinition, Resource)

private:
    StringName power_id;
    String display_name;
    Ref<PackedScene> pickup_model_scene;
    Ref<Texture2D> hud_icon;
    Ref<PackedScene> spawn_scene;

protected:
    static void _bind_methods();

public:
    PowerDefinition();
    ~PowerDefinition() = default;

    void set_power_id(const StringName &p_value);
    StringName get_power_id() const;
    void set_display_name(const String &p_value);
    String get_display_name() const;
    void set_pickup_model_scene(const Ref<PackedScene> &p_value);
    Ref<PackedScene> get_pickup_model_scene() const;
    void set_hud_icon(const Ref<Texture2D> &p_value);
    Ref<Texture2D> get_hud_icon() const;
    void set_spawn_scene(const Ref<PackedScene> &p_value);
    Ref<PackedScene> get_spawn_scene() const;
};

} // namespace godot
