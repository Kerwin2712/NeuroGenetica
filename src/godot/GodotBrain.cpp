#include "GodotBrain.hpp"

using namespace godot;

void GodotBrain::_bind_methods() {
    ClassDB::bind_method(D_METHOD("predict", "sensor_inputs"), &GodotBrain::predict);
    ClassDB::bind_method(D_METHOD("normalize_sensors", "raw_distances", "forward_speed", "speed_limit", "max_range"), &GodotBrain::normalize_sensors, DEFVAL(35.0f));
    ClassDB::bind_method(D_METHOD("decide_from_sensors", "raw_distances", "forward_speed", "speed_limit", "max_range"), &GodotBrain::decide_from_sensors, DEFVAL(35.0f));
    ClassDB::bind_method(D_METHOD("compute_race_fitness", "race_progress", "health", "total_collisions"), &GodotBrain::compute_race_fitness);
    ClassDB::bind_method(D_METHOD("compute_training_level", "fitness"), &GodotBrain::compute_training_level);
    ClassDB::bind_method(D_METHOD("mutate", "rate", "magnitude"), &GodotBrain::mutate);
    ClassDB::bind_method(D_METHOD("randomize", "min_val", "max_val"), &GodotBrain::randomize, DEFVAL(-1.0f), DEFVAL(1.0f));
    ClassDB::bind_method(D_METHOD("initialize_heuristic"), &GodotBrain::initialize_heuristic);
    ClassDB::bind_method(D_METHOD("crossover", "partner"), &GodotBrain::crossover);
    ClassDB::bind_method(D_METHOD("get_weights"), &GodotBrain::get_weights);
    ClassDB::bind_method(D_METHOD("set_weights", "flat_weights"), &GodotBrain::set_weights);
    ClassDB::bind_method(D_METHOD("get_input_count"), &GodotBrain::get_input_count);
    ClassDB::bind_method(D_METHOD("get_hidden_count"), &GodotBrain::get_hidden_count);
    ClassDB::bind_method(D_METHOD("get_output_count"), &GodotBrain::get_output_count);
    ClassDB::bind_method(D_METHOD("get_total_weights_count"), &GodotBrain::get_total_weights_count);
}

GodotBrain::GodotBrain() : brain(6, 8, 2) {
    brain.RandomizeWeights();
}

GodotBrain::GodotBrain(int inputs, int hidden, int outputs) : brain(inputs, hidden, outputs) {
    brain.RandomizeWeights();
}

PackedFloat32Array GodotBrain::predict(const PackedFloat32Array& sensor_inputs) {
    std::vector<float> inputs;
    inputs.reserve(sensor_inputs.size());
    for (int i = 0; i < sensor_inputs.size(); ++i) {
        inputs.push_back(sensor_inputs[i]);
    }

    std::vector<float> outputs = brain.FeedForward(inputs);

    PackedFloat32Array result;
    result.resize(static_cast<int64_t>(outputs.size()));
    for (size_t i = 0; i < outputs.size(); ++i) {
        result.set(static_cast<int64_t>(i), outputs[i]);
    }
    return result;
}

PackedFloat32Array GodotBrain::normalize_sensors(
    const PackedFloat32Array& raw_distances,
    float forward_speed,
    float speed_limit,
    float max_range
) const {
    const int inputCount = brain.GetInputCount();
    PackedFloat32Array normalized;
    normalized.resize(inputCount);

    std::vector<float> buffer(static_cast<size_t>(inputCount), 1.0f);
    EvolutionEngine::NormalizeSensors(
        raw_distances.ptr(),
        static_cast<int>(raw_distances.size()),
        forward_speed,
        speed_limit,
        max_range,
        buffer.data(),
        inputCount
    );

    for (int i = 0; i < inputCount; ++i) {
        normalized.set(i, buffer[static_cast<size_t>(i)]);
    }
    return normalized;
}

PackedFloat32Array GodotBrain::decide_from_sensors(
    const PackedFloat32Array& raw_distances,
    float forward_speed,
    float speed_limit,
    float max_range
) const {
    constexpr int MAX_STACK_INPUTS = 32;
    constexpr int MAX_STACK_OUTPUTS = 16;

    const int inputCount = brain.GetInputCount();
    const int outputCount = brain.GetOutputCount();

    float stackInputs[MAX_STACK_INPUTS];
    float stackOutputs[MAX_STACK_OUTPUTS];
    std::vector<float> heapInputs;
    std::vector<float> heapOutputs;

    float* inputsPtr = stackInputs;
    float* outputsPtr = stackOutputs;
    if (inputCount > MAX_STACK_INPUTS) {
        heapInputs.resize(static_cast<size_t>(inputCount), 1.0f);
        inputsPtr = heapInputs.data();
    }
    if (outputCount > MAX_STACK_OUTPUTS) {
        heapOutputs.resize(static_cast<size_t>(outputCount), 0.0f);
        outputsPtr = heapOutputs.data();
    }

    EvolutionEngine::NormalizeSensors(
        raw_distances.ptr(),
        static_cast<int>(raw_distances.size()),
        forward_speed,
        speed_limit,
        max_range,
        inputsPtr,
        inputCount
    );
    brain.FeedForwardInPlace(inputsPtr, inputCount, outputsPtr, outputCount);

    PackedFloat32Array result;
    result.resize(outputCount);
    for (int i = 0; i < outputCount; ++i) {
        float val = outputsPtr[i];
        if (val < -1.0f) val = -1.0f;
        if (val > 1.0f) val = 1.0f;
        result.set(i, val);
    }
    return result;
}

float GodotBrain::compute_race_fitness(float race_progress, float health, int total_collisions) const {
    return EvolutionEngine::ComputeRaceFitness(race_progress, health, total_collisions);
}

int GodotBrain::compute_training_level(float fitness) const {
    return EvolutionEngine::ComputeTrainingLevel(fitness);
}

void GodotBrain::mutate(float rate, float magnitude) {
    brain.Mutate(rate, magnitude);
}

void GodotBrain::randomize(float min_val, float max_val) {
    brain.RandomizeWeights(min_val, max_val);
}

void GodotBrain::initialize_heuristic() {
    brain.InitializeHeuristicWeights();
}

Ref<GodotBrain> GodotBrain::crossover(const Ref<GodotBrain>& partner) const {
    Ref<GodotBrain> child;
    child.instantiate();
    if (partner.is_valid()) {
        child->get_internal_network() = NeuralNetwork::Crossover(this->brain, partner->get_internal_network());
    }
    return child;
}

PackedFloat32Array GodotBrain::get_weights() const {
    std::vector<float> weights = brain.GetFlatWeights();
    PackedFloat32Array result;
    for (float w : weights) {
        result.append(w);
    }
    return result;
}

void GodotBrain::set_weights(const PackedFloat32Array& flat_weights) {
    std::vector<float> weights;
    weights.reserve(flat_weights.size());
    for (int i = 0; i < flat_weights.size(); ++i) {
        weights.push_back(flat_weights[i]);
    }
    brain.SetFlatWeights(weights);
}

int GodotBrain::get_input_count() const {
    return brain.GetInputCount();
}

int GodotBrain::get_hidden_count() const {
    return brain.GetHiddenCount();
}

int GodotBrain::get_output_count() const {
    return brain.GetOutputCount();
}

int GodotBrain::get_total_weights_count() const {
    return brain.GetTotalWeightsCount();
}

