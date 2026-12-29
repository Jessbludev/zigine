cmake_minimum_required(VERSION 3.20)
project(AurelliaEngine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(aurellia_core STATIC
    engine/world/world_instance.cpp
    engine/world/world_registry.cpp
    engine/world/chunk_streamer.cpp
    engine/world/portal_manager.cpp
    engine/api/aurellia_c.cpp
    engine/procedural/chunk_generator.cpp
)

target_include_directories(aurellia_core PUBLIC engine engine/api src/FastNoiseLite/Cpp)
target_compile_features(aurellia_core PUBLIC cxx_std_20)

option(AURELLIA_BUILD_TESTS "Build engine tests" ON)
if(AURELLIA_BUILD_TESTS)
    enable_testing()
    add_executable(aurellia_world_test tests/world_test.cpp)
    target_link_libraries(aurellia_world_test PRIVATE aurellia_core)
    add_test(NAME aurellia_world_test COMMAND aurellia_world_test)
endif()

# raylib/tinygltf are intentionally integration points for the rendering/assets layer.
# They are not required to compile the platform-neutral world core.

option(AURELLIA_BUILD_VIEWER "Build standalone Aurellia viewer CLI" OFF)
if(AURELLIA_BUILD_VIEWER)
  add_subdirectory(tools/aurellia-viewer)
endif()
