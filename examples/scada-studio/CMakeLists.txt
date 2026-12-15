cmake_minimum_required(VERSION 3.15)
project(lazcpp_scada_studio LANGUAGES CXX)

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

add_executable(lazcpp_scada_studio main.cpp)
if(LAZCPP_USE_IMPORT_LIB)
    target_link_libraries(lazcpp_scada_studio PRIVATE lazcpp::sdk_import)
else()
    target_link_libraries(lazcpp_scada_studio PRIVATE lazcpp::sdk)
endif()
lazcpp_configure_app(lazcpp_scada_studio)

add_custom_command(TARGET lazcpp_scada_studio POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/forms/ScadaStudio.lfm"
            "$<TARGET_FILE_DIR:lazcpp_scada_studio>/ScadaStudio.lfm"
    VERBATIM)
