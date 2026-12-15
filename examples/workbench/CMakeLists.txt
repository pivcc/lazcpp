cmake_minimum_required(VERSION 3.15)
project(lazcpp_workbench LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(LAZCPP_USE_IMPORT_LIB "Link directly against lazcpp.lib" ON)

if(NOT lazcpp_DIR)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../build/sdk/lazcppConfig.cmake")
        list(APPEND CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../build/sdk")
    elseif(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../lazcppConfig.cmake")
        list(APPEND CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../..")
    endif()
endif()

find_package(lazcpp CONFIG REQUIRED)

add_executable(lazcpp_workbench main.cpp)
if(LAZCPP_USE_IMPORT_LIB)
    target_link_libraries(lazcpp_workbench PRIVATE lazcpp::sdk_import)
else()
    target_link_libraries(lazcpp_workbench PRIVATE lazcpp::sdk)
endif()
lazcpp_configure_app(lazcpp_workbench)
