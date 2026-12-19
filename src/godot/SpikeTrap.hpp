#pragma once

#include <godot_cpp/classes/area3d.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/variant/node_path.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <cstdint>
#include <unordered_map>

namespace godot {

class AnimationPlayer;
class CollisionObject3D;
class CollisionShape3D;
class MeshInstance3D;
class Node;

/**
 * Trampa de púas (SpikeTrap).
 *
 * Nodo raíz reutilizable para cualquier modelo de trampa de púas. Respeta la
 * animación existente del `AnimationPlayer` (por defecto `Ciclo_puas` con el
 * clip `ciclo_puas`): lee de sus keyframes el rango real de movimiento vertical
 * de `Puas` (`min_y` retraída -> `max_y` extendida) y calcula un umbral de
 * activación a partir de `active_extension_ratio`. Sólo cuando `Puas` supera
 * ese umbral (púas realmente fuera) se activa `AreaDano` y se aplica daño.
 *
 * El daño es sólo por área (capa 0, máscara de la capa física de vehículos),
 * igual que `OilTrap`: no frena ni choca contra el vehículo. Al impactar se
 * invoca `take_damage(amount)` en el vehículo, por lo que funciona igual para
 * Jugador 1, Jugador 2 (pantalla dividida) e IAs, con su HUD, muerte y
 * resultados intactos.
 *
 * Detección doble: `body_entered` mientras las púas están activas y, además,
 * consulta de `get_overlapping_bodies()` en el flanco de subida y mientras
 * siga activa, para alcanzar también a vehículos que ya estaban encima.
 * Un mapa de enfriamiento por `get_instance_id()` evita daño por frame pero
 * permite golpes periódicos cada `damage_cooldown` si el auto se queda encima.
 *
 * Alineación al ras: `align_top_to_surface(surface_y)` calcula el punto más
 * alto de la malla `Bloque` respecto al nodo raíz y entierra el cubo de modo
 * que sólo la salida de las púas quede al ras del asfalto, dejando las púas
 * emergiendo verticalmente cuando la animación las sube.
 */
class SpikeTrap : public Node3D {
    GDCLASS(SpikeTrap, Node3D)

private:
    // Daño aplicado a cada impacto (vida máxima del vehículo = 100).
    float damage_amount = 25.0f;
    // Segundos mínimos entre impactos sobre un mismo vehículo.
    float damage_cooldown = 0.9f;
    // Porcentaje de extensión (0..1) a partir del cual las púas dañan.
    float active_extension_ratio = 0.70f;
    // Desfase inicial opcional dentro del ciclo de animación.
    float start_delay = 0.0f;
    // Si es true, la trampa se alinea sola al entrar en escena usando su Y actual como superficie.
    bool auto_align_to_ground = true;
    // Metros que la tapa de `Bloque` sobresale de la superficie al alinear.
    float surface_protrusion = 0.01f;
    // Desactiva la colisión sólida del cuerpo de `Bloque` cuando la trampa está empotrada.
    bool disable_block_solid_collision = true;

    // Nombre del clip de animación a leer (vacío = autoplay/primer clip no RESET).
    String animation_name = String("ciclo_puas");

    // Rutas opcionales; si están vacías se busca por nombre/clase de forma segura.
    NodePath spikes_node_path;
    NodePath block_node_path;
    NodePath damage_area_node_path;
    NodePath animation_player_node_path;

    Area3D *damage_area = nullptr;
    Node3D *spikes_node = nullptr;
    Node3D *block_node = nullptr;
    AnimationPlayer *animation_player = nullptr;
    CollisionObject3D *block_body = nullptr;
    CollisionShape3D *block_collision_shape = nullptr;

    uint32_t block_original_layer = 0;
    uint32_t block_original_mask = 0;
    bool block_original_collision_saved = false;
    bool block_original_shape_disabled = false;

    // Rango vertical de Puas leído del clip y estado de activación.
    bool has_animation_range = false;
    float min_y = 0.0f;
    float max_y = 0.0f;
    double animation_length = 0.0;
    String selected_animation;
    bool spikes_active = false;

    // Límites verticales de la malla Bloque en coordenadas locales de esta raíz.
    bool has_block_bounds = false;
    float block_top_local_y = 0.0f;
    float block_bottom_local_y = 0.0f;

    // Enfriamiento restante por ID de instancia de vehículo.
    std::unordered_map<uint64_t, double> cooldowns;

    Node *find_node_by_name_recursive(Node *p_root, const String &p_name);
    Node *find_node_of_class_recursive(Node *p_root, const StringName &p_class_name);
    Node *resolve_node(const NodePath &p_path, const String &p_fallback_name, const StringName &p_fallback_class);

    MeshInstance3D *find_mesh_recursive(Node *p_root);
    void resolve_references();
    void configure_damage_area();
    void configure_block_collision();
    void read_animation_range();
    void apply_start_delay();
    void refresh_block_bounds();

    float compute_active_threshold() const;
    bool compute_spikes_active() const;
    void set_spikes_active(bool p_active);

    Node *find_vehicle(Node3D *p_body) const;
    bool try_damage_vehicle(Node *p_vehicle);
    void cleanup_cooldowns(double p_delta);

protected:
    static void _bind_methods();
    void _notification(int p_what);

public:
    SpikeTrap();
    ~SpikeTrap() = default;

    void set_damage_amount(float p_value);
    float get_damage_amount() const;

    void set_damage_cooldown(float p_value);
    float get_damage_cooldown() const;

    void set_active_extension_ratio(float p_value);
    float get_active_extension_ratio() const;

    void set_start_delay(float p_value);
    float get_start_delay() const;

    void set_auto_align_to_ground(bool p_value);
    bool get_auto_align_to_ground() const;

    void set_surface_protrusion(float p_value);
    float get_surface_protrusion() const;

    void set_disable_block_solid_collision(bool p_value);
    bool get_disable_block_solid_collision() const;

    void set_animation_name(const String &p_value);
    String get_animation_name() const;

    void set_spikes_node_path(const NodePath &p_value);
    NodePath get_spikes_node_path() const;

    void set_block_node_path(const NodePath &p_value);
    NodePath get_block_node_path() const;

    void set_damage_area_node_path(const NodePath &p_value);
    NodePath get_damage_area_node_path() const;

    void set_animation_player_node_path(const NodePath &p_value);
    NodePath get_animation_player_node_path() const;

    // Coloca la raíz para que el punto más alto de Bloque quede en surface_y + protrusion.
    float align_top_to_surface(float p_surface_y, float p_protrusion = -1.0f);

    bool is_spikes_active() const;
    float get_active_threshold() const;
    float get_current_spikes_y() const;
    float get_spikes_min_y() const;
    float get_spikes_max_y() const;
    bool has_animation_range_data() const;
    float get_block_top_local_y() const;
    float get_block_bottom_local_y() const;
    String get_selected_animation() const;
    double get_animation_length() const;

    void _on_body_entered(Node3D *p_body);
    void _on_body_exited(Node3D *p_body);
};

} // namespace godot
