#include "EvolutionEngine.hpp"
#include <algorithm>
#include <cmath>
#include <functional>
#include <random>

namespace {

struct ScoredIndex {
    float score;
    int index;

    bool operator>(const ScoredIndex& other) const {
        if (score != other.score) {
            return score > other.score;
        }
        return index < other.index;
    }
};

} // namespace

std::vector<int> EvolutionEngine::SelectTopKIndices(const std::vector<float>& scores, int k) {
    std::vector<int> result;
    if (scores.empty() || k <= 0) {
        return result;
    }

    // Designar::DynHeap es un min-heap respecto al comparador; con std::greater actúa como Max-Heap.
    Designar::DynHeap<ScoredIndex, std::greater<ScoredIndex>> maxHeap;
    for (size_t i = 0; i < scores.size(); ++i) {
        maxHeap.insert(ScoredIndex{ scores[i], static_cast<int>(i) });
    }

    const int limit = std::min(k, static_cast<int>(scores.size()));
    result.reserve(limit);
    for (int i = 0; i < limit && !maxHeap.is_empty(); ++i) {
        result.push_back(maxHeap.get().index);
    }
    return result;
}

void EvolutionEngine::NormalizeSensors(
    const float* rawDistances,
    int rayCount,
    float forwardSpeed,
    float speedLimit,
    float maxRange,
    float* outInputs,
    int outSize
) {
    if (outInputs == nullptr || outSize <= 0) {
        return;
    }

    const float safeRange = std::max(maxRange, 0.001f);
    const int clampedRays = std::min(rayCount, outSize - 1);
    for (int i = 0; i < clampedRays; ++i) {
        const float dist = (rawDistances != nullptr) ? rawDistances[i] : safeRange;
        outInputs[i] = std::clamp(dist / safeRange, 0.0f, 1.0f);
    }
    for (int i = clampedRays; i < outSize - 1; ++i) {
        outInputs[i] = 1.0f;
    }

    const float safeSpeedLimit = std::max(speedLimit, 0.001f);
    outInputs[outSize - 1] = std::clamp(forwardSpeed / safeSpeedLimit, 0.0f, 1.0f);
}

float EvolutionEngine::ComputeRaceFitness(float raceProgress, float health, int totalCollisions) {
    const float progressScore = std::max(raceProgress, 0.0f) * PROGRESS_SCORE_PER_LAP;
    return progressScore + health * 1.5f - static_cast<float>(totalCollisions) * 12.0f;
}

int EvolutionEngine::ComputeTrainingLevel(float fitness) {
    return std::clamp(1 + static_cast<int>(fitness / 400.0f), 1, 10);
}

float EvolutionEngine::ComputeTrainingFitness(
    float raceProgress,
    float health,
    bool isAlive,
    int totalCollisions,
    float avgKmh,
    float bestLapTime,
    float minKmh,
    float targetKmh,
    float maxKmh,
    float collisionWeight
) {
    float progress = std::max(raceProgress, 0.0f) * PROGRESS_SCORE_PER_LAP;
    const float healthScore = health * 8.0f;
    const float survival = isAlive ? 1200.0f : -1800.0f;
    const float colPenalty = static_cast<float>(totalCollisions) * collisionWeight;

    float speedScore = 0.0f;
    if (maxKmh > 500.0f) {
        speedScore = avgKmh * 22.0f;
        if (bestLapTime < 900.0f) {
            speedScore += std::max(0.0f, (48.0f - bestLapTime) * 180.0f);
        }
    } else {
        const float distToTarget = std::abs(avgKmh - targetKmh);
        if (avgKmh >= minKmh && avgKmh <= maxKmh) {
            speedScore = 1800.0f - distToTarget * 35.0f;
        } else if (avgKmh > maxKmh) {
            speedScore = -260.0f * (avgKmh - maxKmh);
            progress *= 0.45f;
        } else {
            speedScore = -120.0f * (minKmh - avgKmh);
        }
    }

    return progress + healthScore + survival + speedScore - colPenalty;
}

float EvolutionEngine::ComputeGridScore(const std::vector<float>& scores, int aliveCount, int totalCollisions) {
    if (scores.empty()) {
        return 0.0f;
    }
    float sumScore = 0.0f;
    for (float s : scores) {
        sumScore += s;
    }
    return (sumScore / static_cast<float>(scores.size()))
         + (static_cast<float>(aliveCount) * 450.0f)
         - (static_cast<float>(totalCollisions) * 90.0f);
}

std::vector<float> EvolutionEngine::BuildSeededWeights(
    float steerGain,
    float brakeGain,
    float speedWeight,
    float speedBias,
    float throttleBias,
    float jitter
) {
    // Arquitectura fija 6 -> 8 -> 2 (74 pesos)
    std::vector<float> w(74, 0.0f);

    // h0 (0..6): Balance lateral
    w[0] = 1.15f * steerGain;
    w[1] = 2.35f * steerGain;
    w[3] = -2.35f * steerGain;
    w[4] = -1.15f * steerGain;

    // h1 (7..13): Frenado preventivo ante obstáculo frontal
    w[9] = -2.8f;
    w[13] = 1.35f;

    // h2 (14..20): Regulador de velocidad crucero por dificultad
    w[19] = speedWeight;
    w[20] = speedBias;

    // h3 (21..27): Evasión en diagonal
    w[21] = 1.6f * steerGain;
    w[22] = 0.9f * steerGain;
    w[23] = -0.8f;
    w[24] = -0.9f * steerGain;
    w[25] = -1.6f * steerGain;

    // h4 (28..34): Estabilidad de carril
    w[29] = 1.0f * steerGain;
    w[31] = -1.0f * steerGain;

    // Salida 0 (steer): 56..64
    w[56] = 1.80f;
    w[59] = 0.85f;
    w[60] = 0.40f;

    // Salida 1 (throttle): 65..73
    w[66] = -brakeGain;
    w[67] = 1.55f;
    w[73] = throttleBias;

    if (jitter > 0.0f) {
        Designar::rng_t rng(Designar::get_random_seed());
        std::normal_distribution<float> noise(0.0f, jitter);
        for (float& weight : w) {
            if (Designar::random_Bernoulli(rng, 0.45)) {
                weight = std::clamp(weight + noise(rng), -3.0f, 3.0f);
            }
        }
    }

    return w;
}

std::vector<std::vector<float>> EvolutionEngine::EvolvePopulation(
    const std::vector<std::vector<float>>& populationWeights,
    const std::vector<float>& scores,
    int eliteCount,
    float mutationRate,
    float mutationMagnitude,
    int crossoverPoolSize,
    bool rescueHistoricalElites,
    const std::vector<std::vector<float>>& historicalElites,
    bool includeTopPerturbedVariant,
    bool shuffleResult
) {
    const int popSize = static_cast<int>(populationWeights.size());
    if (popSize == 0 || populationWeights.size() != scores.size()) {
        return {};
    }

    const int safeEliteCount = std::clamp(eliteCount, 1, popSize);
    const std::vector<int> rankedIndices = SelectTopKIndices(scores, popSize);

    Designar::DynArray<std::vector<float>> nextGen;
    for (int e = 0; e < safeEliteCount; ++e) {
        nextGen.append(populationWeights[rankedIndices[e]]);
    }

    if (rescueHistoricalElites && !historicalElites.empty()) {
        const int rescueCount = std::min(2, static_cast<int>(historicalElites.size()));
        for (int h = 0; h < rescueCount && static_cast<int>(nextGen.size()) < popSize; ++h) {
            nextGen.append(historicalElites[h]);
        }
    }

    const int poolLimit = (crossoverPoolSize > 0)
        ? std::clamp(crossoverPoolSize, safeEliteCount, popSize)
        : safeEliteCount;

    Designar::rng_t rng(Designar::get_random_seed());
    const int targetBeforeVariant = includeTopPerturbedVariant ? std::max(0, popSize - 1) : popSize;

    while (static_cast<int>(nextGen.size()) < targetBeforeVariant) {
        const int idxA = rankedIndices[static_cast<int>(Designar::random_uniform(rng, static_cast<Designar::nat_t>(safeEliteCount)))];
        const int idxB = rankedIndices[static_cast<int>(Designar::random_uniform(rng, static_cast<Designar::nat_t>(poolLimit)))];

        NeuralNetwork parentA(6, 8, 2);
        NeuralNetwork parentB(6, 8, 2);
        parentA.SetFlatWeights(populationWeights[idxA]);
        parentB.SetFlatWeights(populationWeights[idxB]);

        NeuralNetwork child = NeuralNetwork::Crossover(parentA, parentB);
        child.Mutate(mutationRate, mutationMagnitude);
        nextGen.append(child.GetFlatWeights());
    }

    if (includeTopPerturbedVariant && static_cast<int>(nextGen.size()) < popSize) {
        NeuralNetwork topVariant(6, 8, 2);
        topVariant.SetFlatWeights(populationWeights[rankedIndices[0]]);
        topVariant.Mutate(mutationRate * 0.6f, mutationMagnitude * 0.5f);
        nextGen.append(topVariant.GetFlatWeights());
    }

    std::vector<std::vector<float>> result;
    result.reserve(nextGen.size());
    for (Designar::nat_t i = 0; i < nextGen.size(); ++i) {
        result.push_back(nextGen[i]);
    }

    if (shuffleResult && result.size() > 1) {
        std::shuffle(result.begin(), result.end(), rng);
    }

    return result;
}
