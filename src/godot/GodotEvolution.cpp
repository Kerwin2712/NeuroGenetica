#include "GodotEvolution.hpp"
#include <algorithm>
#include <vector>

using namespace godot;

namespace {

std::vector<float> to_std_weights(const PackedFloat32Array& packed) {
    std::vector<float> out(static_cast<size_t>(packed.size()));
    for (int64_t i = 0; i < packed.size(); ++i) {
        out[static_cast<size_t>(i)] = packed[i];
    }
    return out;
}

PackedFloat32Array to_packed_weights(const std::vector<float>& vec) {
    PackedFloat32Array out;
    out.resize(static_cast<int64_t>(vec.size()));
    for (size_t i = 0; i < vec.size(); ++i) {
        out.set(static_cast<int64_t>(i), vec[i]);
    }
    return out;
}

} // namespace

void GodotEvolution::_bind_methods() {
    ClassDB::bind_method(D_METHOD("select_top_k_indices", "scores", "k"), &GodotEvolution::select_top_k_indices);
    ClassDB::bind_method(
        D_METHOD("evolve_cup_round", "brains", "fitnesses", "elite_ratio", "mutation_rate", "mutation_magnitude"),
        &GodotEvolution::evolve_cup_round,
        DEFVAL(0.25f),
        DEFVAL(0.10f),
        DEFVAL(0.20f)
    );
    ClassDB::bind_method(
        D_METHOD(
            "evolve_training_generation",
            "weights_list",
            "scores",
            "elite_count",
            "mutation_rate",
            "mutation_magnitude",
            "rescue_historical_elites",
            "historical_weights",
            "shuffle_result"
        ),
        &GodotEvolution::evolve_training_generation,
        DEFVAL(false),
        DEFVAL(Array()),
        DEFVAL(true)
    );
    ClassDB::bind_method(
        D_METHOD("build_seeded_weights", "steer_gain", "brake_gain", "speed_weight", "speed_bias", "throttle_bias", "jitter"),
        &GodotEvolution::build_seeded_weights
    );
    ClassDB::bind_method(
        D_METHOD(
            "compute_training_fitness",
            "race_progress",
            "health",
            "is_alive",
            "total_collisions",
            "avg_kmh",
            "best_lap_time",
            "min_kmh",
            "target_kmh",
            "max_kmh",
            "collision_weight"
        ),
        &GodotEvolution::compute_training_fitness
    );
    ClassDB::bind_method(
        D_METHOD("compute_grid_score", "scores", "alive_count", "total_collisions"),
        &GodotEvolution::compute_grid_score
    );
    ClassDB::bind_method(
        D_METHOD("compute_race_fitness", "race_progress", "health", "total_collisions"),
        &GodotEvolution::compute_race_fitness
    );
    ClassDB::bind_method(
        D_METHOD("compute_training_level", "fitness"),
        &GodotEvolution::compute_training_level
    );
}

PackedInt32Array GodotEvolution::select_top_k_indices(const PackedFloat32Array& scores, int k) const {
    std::vector<float> stdScores(static_cast<size_t>(scores.size()));
    for (int64_t i = 0; i < scores.size(); ++i) {
        stdScores[static_cast<size_t>(i)] = scores[i];
    }

    const std::vector<int> top = EvolutionEngine::SelectTopKIndices(stdScores, k);
    PackedInt32Array result;
    result.resize(static_cast<int64_t>(top.size()));
    for (size_t i = 0; i < top.size(); ++i) {
        result.set(static_cast<int64_t>(i), top[i]);
    }
    return result;
}

Array GodotEvolution::evolve_cup_round(
    const Array& brains,
    const PackedFloat32Array& fitnesses,
    float elite_ratio,
    float mutation_rate,
    float mutation_magnitude
) const {
    const int popSize = static_cast<int>(brains.size());
    if (popSize == 0 || popSize != static_cast<int>(fitnesses.size())) {
        return Array();
    }

    std::vector<std::vector<float>> popWeights;
    popWeights.reserve(static_cast<size_t>(popSize));
    std::vector<float> stdScores(static_cast<size_t>(popSize));

    for (int i = 0; i < popSize; ++i) {
        Ref<GodotBrain> b = brains[i];
        if (b.is_valid()) {
            popWeights.push_back(b->get_internal_network().GetFlatWeights());
        } else {
            NeuralNetwork fallback(6, 8, 2);
            popWeights.push_back(fallback.GetFlatWeights());
        }
        stdScores[static_cast<size_t>(i)] = fitnesses[i];
    }

    const int numElites = std::max(2, static_cast<int>(static_cast<float>(popSize) * elite_ratio));
    const std::vector<std::vector<float>> nextGen = EvolutionEngine::EvolvePopulation(
        popWeights,
        stdScores,
        numElites,
        mutation_rate,
        mutation_magnitude,
        numElites,
        false,
        {},
        false,
        false
    );

    Array result;
    for (const auto& w : nextGen) {
        Ref<GodotBrain> child;
        child.instantiate();
        child->set_weights(to_packed_weights(w));
        result.append(child);
    }
    return result;
}

Array GodotEvolution::evolve_training_generation(
    const Array& weights_list,
    const PackedFloat32Array& scores,
    int elite_count,
    float mutation_rate,
    float mutation_magnitude,
    bool rescue_historical_elites,
    const Array& historical_weights,
    bool shuffle_result
) const {
    const int popSize = static_cast<int>(weights_list.size());
    if (popSize == 0 || popSize != static_cast<int>(scores.size())) {
        return Array();
    }

    std::vector<std::vector<float>> popWeights;
    popWeights.reserve(static_cast<size_t>(popSize));
    std::vector<float> stdScores(static_cast<size_t>(popSize));

    for (int i = 0; i < popSize; ++i) {
        PackedFloat32Array pw = weights_list[i];
        popWeights.push_back(to_std_weights(pw));
        stdScores[static_cast<size_t>(i)] = scores[i];
    }

    std::vector<std::vector<float>> histWeights;
    if (rescue_historical_elites && historical_weights.size() > 0) {
        histWeights.reserve(static_cast<size_t>(historical_weights.size()));
        for (int i = 0; i < historical_weights.size(); ++i) {
            PackedFloat32Array hw = historical_weights[i];
            histWeights.push_back(to_std_weights(hw));
        }
    }

    const std::vector<std::vector<float>> nextGen = EvolutionEngine::EvolvePopulation(
        popWeights,
        stdScores,
        elite_count,
        mutation_rate,
        mutation_magnitude,
        std::min(6, popSize),
        rescue_historical_elites,
        histWeights,
        true,
        shuffle_result
    );

    Array result;
    for (const auto& w : nextGen) {
        result.append(to_packed_weights(w));
    }
    return result;
}

PackedFloat32Array GodotEvolution::build_seeded_weights(
    float steer_gain,
    float brake_gain,
    float speed_weight,
    float speed_bias,
    float throttle_bias,
    float jitter
) const {
    return to_packed_weights(EvolutionEngine::BuildSeededWeights(
        steer_gain, brake_gain, speed_weight, speed_bias, throttle_bias, jitter
    ));
}

float GodotEvolution::compute_training_fitness(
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
) const {
    return EvolutionEngine::ComputeTrainingFitness(
        race_progress, health, is_alive, total_collisions,
        avg_kmh, best_lap_time, min_kmh, target_kmh, max_kmh, collision_weight
    );
}

float GodotEvolution::compute_grid_score(
    const PackedFloat32Array& scores,
    int alive_count,
    int total_collisions
) const {
    std::vector<float> stdScores(static_cast<size_t>(scores.size()));
    for (int64_t i = 0; i < scores.size(); ++i) {
        stdScores[static_cast<size_t>(i)] = scores[i];
    }
    return EvolutionEngine::ComputeGridScore(stdScores, alive_count, total_collisions);
}

float GodotEvolution::compute_race_fitness(float race_progress, float health, int total_collisions) const {
    return EvolutionEngine::ComputeRaceFitness(race_progress, health, total_collisions);
}

int GodotEvolution::compute_training_level(float fitness) const {
    return EvolutionEngine::ComputeTrainingLevel(fitness);
}
