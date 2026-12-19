#include "register_types.hpp"
#include "GodotBrain.hpp"
#include "GodotEvolution.hpp"
#include "OilTrap.hpp"
#include "SpikeTrap.hpp"
#include "TurboObstacle.hpp"
#include "PowerDefinition.hpp"
#include "PowerRegistry.hpp"
#include "VehiclePowerSystem.hpp"
#include "PowerPickupBase.hpp"

#include <gdextension_interface.h>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

void initialize_neurogenetica_module(ModuleInitializationLevel p_level) {
    if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
        return;
    }

    ClassDB::register_class<GodotBrain>();
    ClassDB::register_class<GodotEvolution>();
    ClassDB::register_class<TurboObstacle>();
    ClassDB::register_class<OilTrap>();
    ClassDB::register_class<SpikeTrap>();
    ClassDB::register_class<PowerDefinition>();
    ClassDB::register_class<PowerRegistry>();
    ClassDB::register_class<VehiclePowerSystem>();
    ClassDB::register_class<PowerPickupBase>();
    PowerRegistry::initialize();
}

void uninitialize_neurogenetica_module(ModuleInitializationLevel p_level) {
    if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE) {
        return;
    }
}

extern "C" {
GDExtensionBool GDE_EXPORT neurogenetica_library_init(
    GDExtensionInterfaceGetProcAddress p_get_proc_address,
    const GDExtensionClassLibraryPtr p_library,
    GDExtensionInitialization *r_initialization
) {
    godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);

    init_obj.register_initializer(initialize_neurogenetica_module);
    init_obj.register_terminator(uninitialize_neurogenetica_module);
    init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);

    return init_obj.init();
}
}

