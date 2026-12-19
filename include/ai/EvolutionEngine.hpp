#pragma once

#include "NeuralNetwork.hpp"
#include <array.hpp>
#include <heap.hpp>
#include <random.hpp>
#include <vector>

// Motor de evolución y evaluación en C++17 respaldado por DeSiGNAR.
// Centraliza la selección elitista O(k log N) con DynHeap, la generación de
// semillas heurísticas, el cálculo de fitness y la normalización de sensores.
class EvolutionEngine {
public:
    static constexpr float PROGRESS_SCORE_PER_LAP = 8000.0f;
    static constexpr float DEFAULT_MAX_SENSOR_RANGE = 35.0f;

    // Selecciona los k índices con mayor puntuación usando Designar::DynHeap en O(k log N).
    static std::vector<int> SelectTopKIndices(const std::vector<float>& scores, int k);

    // Normaliza las 5 distancias de rayos [0..maxRange] y la velocidad [0..speedLimit] -> [0..1].
    static void NormalizeSensors(
        const float* rawDistances,
        int rayCount,
        float forwardSpeed,
        float speedLimit,
        float maxRange,
        float* outInputs,
        int outSize
    );

    // Calcula el fitness estándar de carrera (idéntico entre entrenamiento y copa).
    static float ComputeRaceFitness(float raceProgress, float health, int totalCollisions);

    // Calcula el nivel de entrenamiento derivado del fitness [1..10].
    static int ComputeTrainingLevel(float fitness);

    // Calcula el fitness calibrado por banda de velocidad para entrenamiento headless.
    static float ComputeTrainingFitness(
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
    );

    // Calcula la puntuación global de la parrilla completa.
    static float ComputeGridScore(const std::vector<float>& scores, int aliveCount, int totalCollisions);

    // Construye un genoma semilla calibrado de 74 pesos para la arquitectura 6->8->2.
    static std::vector<float> BuildSeededWeights(
        float steerGain,
        float brakeGain,
        float speedWeight,
        float speedBias,
        float throttleBias,
        float jitter
    );

    // Evoluciona una población de genomas usando selección elitista con Designar::DynHeap,
    // cruce uniforme y mutación gaussiana.
    static std::vector<std::vector<float>> EvolvePopulation(
        const std::vector<std::vector<float>>& populationWeights,
        const std::vector<float>& scores,
        int eliteCount,
        float mutationRate,
        float mutationMagnitude,
        int crossoverPoolSize = 0,
        bool rescueHistoricalElites = false,
        const std::vector<std::vector<float>>& historicalElites = {},
        bool includeTopPerturbedVariant = false,
        bool shuffleResult = false
    );
};
