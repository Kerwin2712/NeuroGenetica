#!/usr/bin/env python
import os

env = SConscript("godot-cpp/SConstruct")

# DeSiGNAR utiliza excepciones C++ estándar; godot-cpp desactiva excepciones por defecto.
# Clonamos env para no invalidar los objetos ya compilados de godot-cpp.
ext_env = env.Clone()
for flag_list in ("CCFLAGS", "CXXFLAGS"):
    if flag_list in ext_env:
        ext_env[flag_list] = [f for f in ext_env[flag_list] if f != "-fno-exceptions"]
ext_env.Append(CXXFLAGS=["-fexceptions"])

# Rutas de encabezados: tu IA, DeSiGNAR y las clases de Godot
ext_env.Append(CPPPATH=[
    "include/ai",
    "third_party/DeSiGNAR/include",
    "src/godot"
])

sources = [
    "third_party/DeSiGNAR/src/random.cpp",
    "third_party/DeSiGNAR/src/math.cpp",
    "third_party/DeSiGNAR/src/nodesdef.cpp",
    "third_party/DeSiGNAR/src/now.cpp",
    "src/ai/NeuralNetwork.cpp",
    "src/ai/EvolutionEngine.cpp",
    "src/godot/GodotBrain.cpp",
    "src/godot/GodotEvolution.cpp",
    "src/godot/TurboObstacle.cpp",
    "src/godot/OilTrap.cpp",
    "src/godot/SpikeTrap.cpp",
    "src/godot/PowerDefinition.cpp",
    "src/godot/PowerBehavior.cpp",
    "src/godot/PowerRegistry.cpp",
    "src/godot/VehiclePowerSystem.cpp",
    "src/godot/PowerPickupBase.cpp",
    "src/godot/FreezePowerBehavior.cpp",
    "src/godot/OilTrapPowerBehavior.cpp",
    "src/godot/register_types.cpp"
]

library = ext_env.SharedLibrary(
    "godot_project/bin/libneurogenetica{}{}".format(ext_env["suffix"], ext_env["SHLIBSUFFIX"]),
    source=sources
)

ext_env.NoCache(library)
Default(library)

