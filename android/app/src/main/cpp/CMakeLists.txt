# Only built when android/app/libs/discord_partner_sdk.aar is present (see build.gradle.kts): the Social SDK
# reaches CMake through Prefab.
cmake_minimum_required(VERSION 3.22)
project(riflay_discord CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(discord_partner_sdk REQUIRED CONFIG)
add_library(riflay_discord SHARED discord_bridge.cpp)
target_link_libraries(riflay_discord discord_partner_sdk::discord_partner_sdk log)
