cmake_minimum_required(VERSION 3.15)
if(POLICY CMP0091)
    cmake_policy(SET CMP0091 NEW)
endif()
project(lazcpp_single_exe LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# On Windows, default to static CRT so the output is a 100% standalone
# single-file .exe with ZERO external lazcpp.dll and ZERO C/C++ runtime DLLs.
option(LAZCPP_STATIC_CRT "Use static C/C++ runtime on Windows (/MT on MSVC, -static on MinGW)" ON)
if(MSVC AND LAZCPP_STATIC_CRT)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

if(NOT lazcpp_DIR)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../build/sdk/lazcppConfig.cmake")
        list(APPEND CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../build/sdk")
    elseif(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../lazcppConfig.cmake")
        list(APPEND CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../..")
    endif()
endif()

find_package(lazcpp CONFIG REQUIRED)

add_executable(lazcpp_single_exe main.cpp)
target_link_libraries(lazcpp_single_exe PRIVATE lazcpp::sdk_embedded)
if(MINGW AND LAZCPP_STATIC_CRT)
    target_link_options(lazcpp_single_exe PRIVATE -static -static-libgcc -static-libstdc++)
endif()
lazcpp_configure_app(lazcpp_single_exe)
