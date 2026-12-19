#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

#include "EvolutionEngine.hpp"
#include "GodotBrain.hpp"

namespace godot {

// Wrapper GDExtension de EvolutionEngine para exponer selección elitista con
// DeSiGNAR (DynHeap), cálculo de fitness, generación de semillas y evolución
// generacional directamente a RaceVehicle3D, SimulationManager3D y train_teams.gd.
class GodotEvolution : public RefCounted {
    GDCLASS(GodotEvolution, RefCounted)

protected:
    static void _bind_methods();

public:
    GodotEvolution() = default;
    ~GodotEvolution() = default;

    PackedInt32Array select_top_k_indices(const PackedFloat32Array& scores, int k) const;

    Array evolve_cup_round(
        const Array& brains,
        const PackedFloat32Array& fitnesses,
        float elite_ratio = 0.25f,
        float mutation_rate = 0.10f,
        float mutation_magnitude = 0.20f
    ) const;

    Array evolve_training_generation(
        const Array& weights_list,
        const PackedFloat32Array& scores,
        int elite_count,
        float mutation_rate,
        float mutation_magnitude,
        bool rescue_historical_elites = false,
        const Array& historical_weights = Array(),
        bool shuffle_result = true
    ) const;

    PackedFloat32Array build_seeded_weights(
        float steer_gain,
        float brake_gain,
        float speed_weight,
        float speed_bias,
        float throttle_bias,
        float jitter
    ) const;

    float compute_training_fitness(
        float race_progress,
        float health,
        bool is_alive,
        int total_collisions,
        float avg_kmh,
        float best_lap_time,
        float min_kmh,
        float target_kmh,
        float max_kmh,
        float collision_weight
    ) const;

    float compute_grid_score(
        const PackedFloat32Array& scores,
        int alive_count,
        int total_collisions
    ) const;

    float compute_race_fitness(float race_progress, float health, int total_collisions) const;
    int compute_training_level(float fitness) const;
};

} // namespace godot
