#include "NeuralNetwork.hpp"
#include <cmath>
#include <random>
#include <algorithm>

NeuralNetwork::NeuralNetwork(int inputs, int hidden, int outputs)
    : numInputs(inputs),
      numHidden(hidden),
      numOutputs(outputs),
      weightsInputHidden(static_cast<Designar::nat_t>(hidden), static_cast<Designar::nat_t>(inputs), 0.0f),
      biasesHidden(static_cast<Designar::nat_t>(hidden), 0.0f),
      weightsHiddenOutput(static_cast<Designar::nat_t>(outputs), static_cast<Designar::nat_t>(hidden), 0.0f),
      biasesOutput(static_cast<Designar::nat_t>(outputs), 0.0f),
      rng(Designar::get_random_seed())
{
    RandomizeWeights(-1.0f, 1.0f);
}

float NeuralNetwork::ActivationFunction(float x) {
    // Función tangente hiperbólica: rango suave [-1.0, 1.0]
    return std::tanh(x);
}

void NeuralNetwork::FeedForwardInPlace(const float* inputs, int inputCount, float* outputs, int outputCount) const {
    if (inputs == nullptr || outputs == nullptr || inputCount < numInputs || outputCount < numOutputs) {
        if (outputs != nullptr) {
            for (int k = 0; k < outputCount; ++k) {
                outputs[k] = 0.0f;
            }
        }
        return;
    }

    // Búferes en pila para evitar asignaciones dinámicas en arquitecturas compactas
    constexpr int MAX_STACK_HIDDEN = 64;
    float stackHidden[MAX_STACK_HIDDEN];
    std::vector<float> heapHidden;
    float* hiddenActivations = stackHidden;
    if (numHidden > MAX_STACK_HIDDEN) {
        heapHidden.resize(numHidden, 0.0f);
        hiddenActivations = heapHidden.data();
    }

    for (int j = 0; j < numHidden; ++j) {
        float sum = biasesHidden[static_cast<Designar::nat_t>(j)];
        for (int i = 0; i < numInputs; ++i) {
            sum += weightsInputHidden(static_cast<Designar::nat_t>(j), static_cast<Designar::nat_t>(i)) * inputs[i];
        }
        hiddenActivations[j] = ActivationFunction(sum);
    }

    for (int k = 0; k < numOutputs; ++k) {
        float sum = biasesOutput[static_cast<Designar::nat_t>(k)];
        for (int j = 0; j < numHidden; ++j) {
            sum += weightsHiddenOutput(static_cast<Designar::nat_t>(k), static_cast<Designar::nat_t>(j)) * hiddenActivations[j];
        }
        outputs[k] = ActivationFunction(sum);
    }
}

std::vector<float> NeuralNetwork::FeedForward(const std::vector<float>& inputs) const {
    std::vector<float> outputs(numOutputs, 0.0f);
    if (static_cast<int>(inputs.size()) < numInputs) {
        return outputs;
    }
    FeedForwardInPlace(inputs.data(), static_cast<int>(inputs.size()), outputs.data(), numOutputs);
    return outputs;
}

void NeuralNetwork::InitializeHeuristicWeights() {
    for (int j = 0; j < numHidden; ++j) {
        for (int i = 0; i < numInputs; ++i) {
            weightsInputHidden(static_cast<Designar::nat_t>(j), static_cast<Designar::nat_t>(i)) = 0.0f;
        }
        biasesHidden[static_cast<Designar::nat_t>(j)] = 0.0f;
    }
    for (int k = 0; k < numOutputs; ++k) {
        for (int j = 0; j < numHidden; ++j) {
            weightsHiddenOutput(static_cast<Designar::nat_t>(k), static_cast<Designar::nat_t>(j)) = 0.0f;
        }
        biasesOutput[static_cast<Designar::nat_t>(k)] = 0.0f;
    }

    if (numInputs < 5 || numHidden < 3 || numOutputs < 2) {
        return;
    }

    // Balance lateral
    weightsInputHidden(0, 0) = -1.2f;
    weightsInputHidden(0, 1) = -2.0f;
    weightsInputHidden(0, 3) =  2.0f;
    weightsInputHidden(0, 4) =  1.2f;
    biasesHidden[0] = 0.0f;

    // Detección frontal
    weightsInputHidden(1, 2) = -2.5f;
    biasesHidden[1] = 0.5f;

    // Conexión a giro
    weightsHiddenOutput(0, 0) = 1.8f;
    weightsHiddenOutput(0, 2) = 1.5f;
    biasesOutput[0] = 0.0f;

    // Conexión a acelerador
    weightsHiddenOutput(1, 1) = -0.6f;
    biasesOutput[1] = 0.85f;
}

void NeuralNetwork::RandomizeWeights(float minVal, float maxVal) {
    for (int j = 0; j < numHidden; ++j) {
        for (int i = 0; i < numInputs; ++i) {
            weightsInputHidden(static_cast<Designar::nat_t>(j), static_cast<Designar::nat_t>(i)) =
                static_cast<float>(Designar::random_uniform(rng, static_cast<double>(minVal), static_cast<double>(maxVal)));
        }
        biasesHidden[static_cast<Designar::nat_t>(j)] =
            static_cast<float>(Designar::random_uniform(rng, static_cast<double>(minVal), static_cast<double>(maxVal)));
    }

    for (int k = 0; k < numOutputs; ++k) {
        for (int j = 0; j < numHidden; ++j) {
            weightsHiddenOutput(static_cast<Designar::nat_t>(k), static_cast<Designar::nat_t>(j)) =
                static_cast<float>(Designar::random_uniform(rng, static_cast<double>(minVal), static_cast<double>(maxVal)));
        }
        biasesOutput[static_cast<Designar::nat_t>(k)] =
            static_cast<float>(Designar::random_uniform(rng, static_cast<double>(minVal), static_cast<double>(maxVal)));
    }
}

void NeuralNetwork::Mutate(float mutationRate, float mutationMagnitude) {
    std::normal_distribution<float> noiseDis(0.0f, mutationMagnitude);

    auto mutateVal = [&](float& val) {
        if (Designar::random(rng) < static_cast<Designar::real_t>(mutationRate)) {
            val += noiseDis(rng);
            val = std::clamp(val, -3.0f, 3.0f);
        }
    };

    for (int j = 0; j < numHidden; ++j) {
        for (int i = 0; i < numInputs; ++i) {
            mutateVal(weightsInputHidden(static_cast<Designar::nat_t>(j), static_cast<Designar::nat_t>(i)));
        }
        mutateVal(biasesHidden[static_cast<Designar::nat_t>(j)]);
    }

    for (int k = 0; k < numOutputs; ++k) {
        for (int j = 0; j < numHidden; ++j) {
            mutateVal(weightsHiddenOutput(static_cast<Designar::nat_t>(k), static_cast<Designar::nat_t>(j)));
        }
        mutateVal(biasesOutput[static_cast<Designar::nat_t>(k)]);
    }
}

NeuralNetwork NeuralNetwork::Crossover(const NeuralNetwork& parentA, const NeuralNetwork& parentB) {
    NeuralNetwork child(parentA.numInputs, parentA.numHidden, parentA.numOutputs);

    std::vector<float> genomeA = parentA.GetFlatWeights();
    std::vector<float> genomeB = parentB.GetFlatWeights();
    if (genomeA.size() != genomeB.size()) {
        child.SetFlatWeights(genomeA);
        return child;
    }

    std::vector<float> childGenome(genomeA.size());

    // Cruce uniforme (50% de probabilidad de heredar cada gen de A o B)
    for (size_t i = 0; i < genomeA.size(); ++i) {
        childGenome[i] = Designar::random_Bernoulli(child.rng, 0.5) ? genomeA[i] : genomeB[i];
    }

    child.SetFlatWeights(childGenome);
    return child;
}

std::vector<float> NeuralNetwork::GetFlatWeights() const {
    std::vector<float> flat;
    flat.reserve(GetTotalWeightsCount());

    for (int j = 0; j < numHidden; ++j) {
        for (int i = 0; i < numInputs; ++i) {
            flat.push_back(weightsInputHidden(static_cast<Designar::nat_t>(j), static_cast<Designar::nat_t>(i)));
        }
        flat.push_back(biasesHidden[static_cast<Designar::nat_t>(j)]);
    }

    for (int k = 0; k < numOutputs; ++k) {
        for (int j = 0; j < numHidden; ++j) {
            flat.push_back(weightsHiddenOutput(static_cast<Designar::nat_t>(k), static_cast<Designar::nat_t>(j)));
        }
        flat.push_back(biasesOutput[static_cast<Designar::nat_t>(k)]);
    }

    return flat;
}

void NeuralNetwork::SetFlatWeights(const std::vector<float>& flatWeights) {
    if (static_cast<int>(flatWeights.size()) != GetTotalWeightsCount()) return;

    int idx = 0;
    for (int j = 0; j < numHidden; ++j) {
        for (int i = 0; i < numInputs; ++i) {
            weightsInputHidden(static_cast<Designar::nat_t>(j), static_cast<Designar::nat_t>(i)) = flatWeights[idx++];
        }
        biasesHidden[static_cast<Designar::nat_t>(j)] = flatWeights[idx++];
    }

    for (int k = 0; k < numOutputs; ++k) {
        for (int j = 0; j < numHidden; ++j) {
            weightsHiddenOutput(static_cast<Designar::nat_t>(k), static_cast<Designar::nat_t>(j)) = flatWeights[idx++];
        }
        biasesOutput[static_cast<Designar::nat_t>(k)] = flatWeights[idx++];
    }
}

int NeuralNetwork::GetTotalWeightsCount() const {
    return (numInputs * numHidden + numHidden) + (numHidden * numOutputs + numOutputs);
}
