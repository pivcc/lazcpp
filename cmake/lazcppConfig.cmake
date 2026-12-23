# lazcpp CMake package configuration
# Usage:
#   find_package(lazcpp CONFIG REQUIRED)
#   add_executable(myapp main.cpp) # add WIN32 + /ENTRY:mainCRTStartup (MSVC) or -mwindows (MinGW) to hide console
#   target_link_libraries(myapp PRIVATE lazcpp::sdk_import) # or lazcpp::sdk / lazcpp::sdk_static / lazcpp::sdk_embedded
#   lazcpp_configure_app(myapp)

get_filename_component(_LAZCPP_SDK_DIR "${CMAKE_CURRENT_LIST_FILE}" DIRECTORY)
set(LAZCPP_INCLUDE_DIR "${_LAZCPP_SDK_DIR}/include")
set(LAZCPP_MANIFEST_FILE "${_LAZCPP_SDK_DIR}/lazcpp_app.manifest")
set(LAZCPP_RC_FILE "${_LAZCPP_SDK_DIR}/lazcpp_app.rc")

if(WIN32)
    if(MINGW)
        enable_language(RC)
    endif()
    if(CMAKE_SIZEOF_VOID_P EQUAL 4)
        set(_LAZCPP_ARCH "x86")
    else()
        set(_LAZCPP_ARCH "x64")
    endif()
    if(EXISTS "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp.dll")
        set(LAZCPP_DLL_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp.dll")
        set(LAZCPP_IMPORT_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp.lib")
        set(LAZCPP_EMBEDDED_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp_embedded.lib")
        set(LAZCPP_STATIC_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp_static.lib")
        set(LAZCPP_STATIC_RES_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp_lcl.res")
        set(LAZCPP_STATIC_RES_OBJ_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp_lcl_res.obj")
    else()
        set(LAZCPP_DLL_FILE "${_LAZCPP_SDK_DIR}/lazcpp.dll")
        set(LAZCPP_IMPORT_LIB_FILE "${_LAZCPP_SDK_DIR}/lazcpp.lib")
        set(LAZCPP_EMBEDDED_LIB_FILE "${_LAZCPP_SDK_DIR}/lazcpp_embedded.lib")
        set(LAZCPP_STATIC_LIB_FILE "${_LAZCPP_SDK_DIR}/lazcpp_static.lib")
        set(LAZCPP_STATIC_RES_FILE "${_LAZCPP_SDK_DIR}/lazcpp_lcl.res")
        set(LAZCPP_STATIC_RES_OBJ_FILE "${_LAZCPP_SDK_DIR}/lazcpp_lcl_res.obj")
    endif()
elseif(APPLE)
    string(TOLOWER "${CMAKE_SYSTEM_PROCESSOR}" _LAZCPP_PROC)
    if(_LAZCPP_PROC MATCHES "arm64|aarch64")
        set(_LAZCPP_ARCH "macos-arm64")
    else()
        set(_LAZCPP_ARCH "macos-x64")
    endif()
    set(_LAZCPP_SHARED_NAME "liblazcpp.dylib")
    if(EXISTS "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_SO_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_EMBEDDED_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/liblazcpp_embedded.a")
        set(LAZCPP_STATIC_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/liblazcpp_static.a")
        set(LAZCPP_STATIC_DEPS_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp_static_deps.cmake")
    elseif(EXISTS "${_LAZCPP_SDK_DIR}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_SO_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_EMBEDDED_LIB_FILE "${_LAZCPP_SDK_DIR}/liblazcpp_embedded.a")
        set(LAZCPP_STATIC_LIB_FILE "${_LAZCPP_SDK_DIR}/liblazcpp_static.a")
        set(LAZCPP_STATIC_DEPS_FILE "${_LAZCPP_SDK_DIR}/lazcpp_static_deps.cmake")
    endif()
else()
    string(TOLOWER "${CMAKE_SYSTEM_PROCESSOR}" _LAZCPP_PROC)
    if(CMAKE_SIZEOF_VOID_P EQUAL 4)
        set(_LAZCPP_ARCH "linux-x86")
    elseif(_LAZCPP_PROC MATCHES "aarch64|arm64")
        set(_LAZCPP_ARCH "linux-arm64")
    else()
        set(_LAZCPP_ARCH "linux-x64")
    endif()
    set(_LAZCPP_SHARED_NAME "liblazcpp.so")
    if(EXISTS "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_SO_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_EMBEDDED_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/liblazcpp_embedded.a")
        set(LAZCPP_STATIC_LIB_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/liblazcpp_static.a")
        set(LAZCPP_STATIC_DEPS_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_ARCH}/lazcpp_static_deps.cmake")
    elseif(EXISTS "${_LAZCPP_SDK_DIR}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_SO_FILE "${_LAZCPP_SDK_DIR}/${_LAZCPP_SHARED_NAME}")
        set(LAZCPP_EMBEDDED_LIB_FILE "${_LAZCPP_SDK_DIR}/liblazcpp_embedded.a")
        set(LAZCPP_STATIC_LIB_FILE "${_LAZCPP_SDK_DIR}/liblazcpp_static.a")
        set(LAZCPP_STATIC_DEPS_FILE "${_LAZCPP_SDK_DIR}/lazcpp_static_deps.cmake")
    endif()
endif()

if(NOT TARGET lazcpp::sdk)
    add_library(lazcpp::sdk INTERFACE IMPORTED)
    set_target_properties(lazcpp::sdk PROPERTIES
        INTERFACE_INCLUDE_DIRECTORIES "${LAZCPP_INCLUDE_DIR}"
        INTERFACE_COMPILE_FEATURES "cxx_std_11"
    )
    if(MSVC)
        target_compile_options(lazcpp::sdk INTERFACE /utf-8 /EHsc)
        target_compile_definitions(lazcpp::sdk INTERFACE _CRT_SECURE_NO_WARNINGS)
    endif()
    if(WIN32)
        target_link_libraries(lazcpp::sdk INTERFACE user32 gdi32 comctl32)
    else()
        target_link_libraries(lazcpp::sdk INTERFACE ${CMAKE_DL_LIBS} pthread)
    endif()
endif()

if(NOT TARGET lazcpp::sdk_import)
    add_library(lazcpp::sdk_import INTERFACE IMPORTED)
    target_link_libraries(lazcpp::sdk_import INTERFACE lazcpp::sdk)
    target_compile_definitions(lazcpp::sdk_import INTERFACE LAZCPP_USE_IMPORT_LIB)
    if(WIN32)
        if(MINGW AND EXISTS "${LAZCPP_DLL_FILE}")
            target_link_libraries(lazcpp::sdk_import INTERFACE "${LAZCPP_DLL_FILE}")
        elseif(EXISTS "${LAZCPP_IMPORT_LIB_FILE}")
            target_link_libraries(lazcpp::sdk_import INTERFACE "${LAZCPP_IMPORT_LIB_FILE}")
        else()
            message(WARNING "lazcpp::sdk_import requested but ${LAZCPP_IMPORT_LIB_FILE} not found")
        endif()
    else()
        if(EXISTS "${LAZCPP_SO_FILE}")
            target_link_libraries(lazcpp::sdk_import INTERFACE "${LAZCPP_SO_FILE}")
        else()
            message(WARNING "lazcpp::sdk_import requested but ${LAZCPP_SO_FILE} not found")
        endif()
    endif()
endif()

if(NOT TARGET lazcpp::sdk_embedded)
    add_library(lazcpp::sdk_embedded INTERFACE IMPORTED)
    target_link_libraries(lazcpp::sdk_embedded INTERFACE lazcpp::sdk)
    target_compile_definitions(lazcpp::sdk_embedded INTERFACE LAZCPP_USE_EMBEDDED)
    if(EXISTS "${LAZCPP_EMBEDDED_LIB_FILE}")
        target_link_libraries(lazcpp::sdk_embedded INTERFACE "${LAZCPP_EMBEDDED_LIB_FILE}")
    else()
        message(WARNING "lazcpp::sdk_embedded requested but ${LAZCPP_EMBEDDED_LIB_FILE} not found")
    endif()
endif()

if(NOT TARGET lazcpp::sdk_static)
    add_library(lazcpp::sdk_static INTERFACE IMPORTED)
    target_link_libraries(lazcpp::sdk_static INTERFACE lazcpp::sdk)
    target_compile_definitions(lazcpp::sdk_static INTERFACE LAZCPP_USE_STATIC)
    if(EXISTS "${LAZCPP_STATIC_LIB_FILE}")
        target_link_libraries(lazcpp::sdk_static INTERFACE "${LAZCPP_STATIC_LIB_FILE}")
        if(WIN32)
            if(MINGW AND EXISTS "${LAZCPP_STATIC_RES_OBJ_FILE}")
                target_link_libraries(lazcpp::sdk_static INTERFACE "${LAZCPP_STATIC_RES_OBJ_FILE}")
            elseif(EXISTS "${LAZCPP_STATIC_RES_FILE}")
                target_link_libraries(lazcpp::sdk_static INTERFACE "${LAZCPP_STATIC_RES_FILE}")
            endif()
            target_link_libraries(lazcpp::sdk_static INTERFACE
                kernel32 user32 gdi32 advapi32 comctl32 comdlg32
                ole32 oleaut32 shell32 shlwapi version mpr
                imm32 uxtheme dwmapi winspool winmm msimg32
                crypt32 ws2_32 wininet psapi)
            if(MSVC)
                target_link_options(lazcpp::sdk_static INTERFACE /OPT:REF /OPT:NOICF)
                if(CMAKE_SIZEOF_VOID_P EQUAL 4)
                    target_link_options(lazcpp::sdk_static INTERFACE /SAFESEH:NO)
                endif()
            elseif(MINGW)
                if(CMAKE_SIZEOF_VOID_P EQUAL 4)
                    target_link_options(lazcpp::sdk_static INTERFACE -Wl,-u,_lazcpp_fpc_tls_cb)
                else()
                    target_link_options(lazcpp::sdk_static INTERFACE -Wl,-u,lazcpp_fpc_tls_cb)
                endif()
            endif()
        elseif(APPLE)
            set(_laz_ld_classic_opt "")
            set(_laz_probe_cxx "${CMAKE_CXX_COMPILER}")
            if(NOT _laz_probe_cxx OR NOT EXISTS "${_laz_probe_cxx}")
                set(_laz_probe_cxx "/usr/bin/clang++")
            endif()
            if(EXISTS "${_laz_probe_cxx}")
                set(_laz_ldc_src "${CMAKE_BINARY_DIR}/_laz_ld_classic_probe.c")
                file(WRITE "${_laz_ldc_src}" "int main(void){return 0;}\n")
                execute_process(
                    COMMAND "${_laz_probe_cxx}" -Wl,-ld_classic -x c "${_laz_ldc_src}" -o /dev/null
                    RESULT_VARIABLE _laz_ldc_rc
                    OUTPUT_QUIET ERROR_QUIET)
                file(REMOVE "${_laz_ldc_src}")
                if(_laz_ldc_rc EQUAL 0)
                    set(_laz_ld_classic_opt "-Wl,-ld_classic")
                endif()
            endif()
            if(_laz_ld_classic_opt)
                target_link_options(lazcpp::sdk_static INTERFACE "${_laz_ld_classic_opt}")
            endif()
            target_link_options(lazcpp::sdk_static INTERFACE -Wl,-ObjC -Wl,-dead_strip)
            if(EXISTS "${LAZCPP_STATIC_DEPS_FILE}")
                include("${LAZCPP_STATIC_DEPS_FILE}")
                if(LAZCPP_STATIC_SYS_LIBS)
                    target_link_options(lazcpp::sdk_static INTERFACE ${LAZCPP_STATIC_SYS_LIBS})
                endif()
            else()
                target_link_options(lazcpp::sdk_static INTERFACE
                    "SHELL:-framework Cocoa" "SHELL:-framework Carbon"
                    "SHELL:-framework CoreFoundation" "SHELL:-framework Foundation"
                    "SHELL:-framework AppKit" "SHELL:-framework CoreGraphics"
                    "SHELL:-framework ImageIO" "SHELL:-framework QuartzCore"
                    "SHELL:-framework Security" "SHELL:-weak_framework UserNotifications"
                    -lobjc -liconv)
            endif()
        else()
            if(EXISTS "${LAZCPP_STATIC_DEPS_FILE}")
                include("${LAZCPP_STATIC_DEPS_FILE}")
                if(LAZCPP_STATIC_LINK_OPTS)
                    target_link_options(lazcpp::sdk_static INTERFACE ${LAZCPP_STATIC_LINK_OPTS})
                else()
                    target_link_options(lazcpp::sdk_static INTERFACE -Wl,--gc-sections)
                endif()
                if(LAZCPP_STATIC_SYS_LIBS)
                    target_link_libraries(lazcpp::sdk_static INTERFACE ${LAZCPP_STATIC_SYS_LIBS})
                endif()
            else()
                target_link_options(lazcpp::sdk_static INTERFACE -Wl,--gc-sections)
            endif()
        endif()
    else()
        message(WARNING "lazcpp::sdk_static requested but ${LAZCPP_STATIC_LIB_FILE} not found")
    endif()
endif()

function(lazcpp_configure_app target_name)
    cmake_parse_arguments(ARG "NO_MANIFEST;NO_DLL_COPY;MACOS_BUNDLE" "APP_ICON;BUNDLE_ID" "" ${ARGN})
    if(WIN32)
        set(_laz_win_icon_rc "")
        if(ARG_APP_ICON)
            get_filename_component(_laz_icon_abs "${ARG_APP_ICON}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
            string(TOLOWER "${_laz_icon_abs}" _laz_icon_lower)
            if(_laz_icon_lower MATCHES "\\.ico$")
                if(NOT EXISTS "${_laz_icon_abs}")
                    message(FATAL_ERROR "lazcpp_configure_app: APP_ICON not found: ${_laz_icon_abs}")
                endif()
                string(REPLACE "\\" "/" _laz_win_icon_rc "${_laz_icon_abs}")
            else()
                message(STATUS "lazcpp_configure_app: ignoring non-.ico APP_ICON '${ARG_APP_ICON}' on Windows")
            endif()
        endif()

        if(MSVC)
            if(NOT ARG_NO_MANIFEST AND EXISTS "${LAZCPP_MANIFEST_FILE}")
                target_sources(${target_name} PRIVATE "${LAZCPP_MANIFEST_FILE}")
            endif()
            if(_laz_win_icon_rc)
                set(_laz_res_rc "${CMAKE_CURRENT_BINARY_DIR}/${target_name}_lazcpp_icon.rc")
                set(_laz_res_rc_tmp "${_laz_res_rc}.tmp")
                file(WRITE "${_laz_res_rc_tmp}" "IDI_APPICON ICON \"${_laz_win_icon_rc}\"\n")
                execute_process(COMMAND ${CMAKE_COMMAND} -E copy_if_different "${_laz_res_rc_tmp}" "${_laz_res_rc}")
                file(REMOVE "${_laz_res_rc_tmp}")
                set_source_files_properties("${_laz_res_rc}" PROPERTIES
                    OBJECT_DEPENDS "${_laz_icon_abs}")
                target_sources(${target_name} PRIVATE "${_laz_res_rc}")
            endif()
        elseif(MINGW AND CMAKE_RC_COMPILER)
            if(_laz_win_icon_rc)
                set(_laz_rc_content "IDI_APPICON ICON \"${_laz_win_icon_rc}\"\n")
                set(_laz_rc_deps "${_laz_icon_abs}")
                if(NOT ARG_NO_MANIFEST AND EXISTS "${LAZCPP_MANIFEST_FILE}")
                    string(REPLACE "\\" "/" _laz_manifest_rc "${LAZCPP_MANIFEST_FILE}")
                    string(APPEND _laz_rc_content "1 24 \"${_laz_manifest_rc}\"\n")
                    list(APPEND _laz_rc_deps "${LAZCPP_MANIFEST_FILE}")
                endif()
                set(_laz_res_rc "${CMAKE_CURRENT_BINARY_DIR}/${target_name}_lazcpp_res.rc")
                set(_laz_res_rc_tmp "${_laz_res_rc}.tmp")
                file(WRITE "${_laz_res_rc_tmp}" "${_laz_rc_content}")
                execute_process(COMMAND ${CMAKE_COMMAND} -E copy_if_different "${_laz_res_rc_tmp}" "${_laz_res_rc}")
                file(REMOVE "${_laz_res_rc_tmp}")
                set_source_files_properties("${_laz_res_rc}" PROPERTIES
                    OBJECT_DEPENDS "${_laz_rc_deps}")
                target_sources(${target_name} PRIVATE "${_laz_res_rc}")
            elseif(NOT ARG_NO_MANIFEST AND EXISTS "${LAZCPP_RC_FILE}")
                set_source_files_properties("${LAZCPP_RC_FILE}" PROPERTIES
                    INCLUDE_DIRECTORIES "${_LAZCPP_SDK_DIR}")
                target_sources(${target_name} PRIVATE "${LAZCPP_RC_FILE}")
            endif()
        endif()
    elseif(APPLE)
        get_target_property(_laz_is_bundle ${target_name} MACOSX_BUNDLE)
        if(ARG_MACOS_BUNDLE OR _laz_is_bundle)
            set(_laz_bundle_id "io.lazcpp.${target_name}")
            if(ARG_BUNDLE_ID)
                set(_laz_bundle_id "${ARG_BUNDLE_ID}")
            endif()
            set_target_properties(${target_name} PROPERTIES
                MACOSX_BUNDLE TRUE
                MACOSX_BUNDLE_BUNDLE_NAME "${target_name}"
                MACOSX_BUNDLE_GUI_IDENTIFIER "${_laz_bundle_id}"
            )
            get_target_property(_laz_custom_plist ${target_name} MACOSX_BUNDLE_INFO_PLIST)
            if(NOT _laz_custom_plist)
                set(_laz_plist_in "${CMAKE_CURRENT_BINARY_DIR}/${target_name}_lazcpp_Info.plist.in")
                set(_laz_plist_tmp "${_laz_plist_in}.tmp")
                file(WRITE "${_laz_plist_tmp}"
"<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
<plist version=\"1.0\">
<dict>
\t<key>CFBundleDevelopmentRegion</key>
\t<string>en</string>
\t<key>CFBundleExecutable</key>
\t<string>\${MACOSX_BUNDLE_EXECUTABLE_NAME}</string>
\t<key>CFBundleIconFile</key>
\t<string>\${MACOSX_BUNDLE_ICON_FILE}</string>
\t<key>CFBundleIdentifier</key>
\t<string>\${MACOSX_BUNDLE_GUI_IDENTIFIER}</string>
\t<key>CFBundleInfoDictionaryVersion</key>
\t<string>6.0</string>
\t<key>CFBundleName</key>
\t<string>\${MACOSX_BUNDLE_BUNDLE_NAME}</string>
\t<key>CFBundlePackageType</key>
\t<string>APPL</string>
\t<key>CFBundleShortVersionString</key>
\t<string>\${MACOSX_BUNDLE_SHORT_VERSION_STRING}</string>
\t<key>CFBundleVersion</key>
\t<string>\${MACOSX_BUNDLE_BUNDLE_VERSION}</string>
\t<key>NSHighResolutionCapable</key>
\t<true/>
</dict>
</plist>
")
                execute_process(COMMAND ${CMAKE_COMMAND} -E copy_if_different "${_laz_plist_tmp}" "${_laz_plist_in}")
                file(REMOVE "${_laz_plist_tmp}")
                set_target_properties(${target_name} PROPERTIES
                    MACOSX_BUNDLE_INFO_PLIST "${_laz_plist_in}"
                )
            endif()
            if(ARG_APP_ICON)
                get_filename_component(_laz_icon_abs "${ARG_APP_ICON}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
                string(TOLOWER "${_laz_icon_abs}" _laz_icon_lower)
                if(_laz_icon_lower MATCHES "\\.icns$")
                    if(NOT EXISTS "${_laz_icon_abs}")
                        message(FATAL_ERROR "lazcpp_configure_app: APP_ICON not found: ${_laz_icon_abs}")
                    endif()
                    get_filename_component(_laz_icon_name "${_laz_icon_abs}" NAME)
                    set_target_properties(${target_name} PROPERTIES
                        MACOSX_BUNDLE_ICON_FILE "${_laz_icon_name}"
                    )
                    target_sources(${target_name} PRIVATE "${_laz_icon_abs}")
                    set_source_files_properties("${_laz_icon_abs}" PROPERTIES
                        MACOSX_PACKAGE_LOCATION "Resources"
                    )
                else()
                    message(STATUS "lazcpp_configure_app: ignoring non-.icns APP_ICON '${ARG_APP_ICON}' on macOS")
                endif()
            endif()
        elseif(ARG_BUNDLE_ID)
            message(WARNING "lazcpp_configure_app: BUNDLE_ID ignored because '${target_name}' is not a MACOSX_BUNDLE (pass MACOS_BUNDLE)")
        endif()
    endif()
    get_target_property(_laz_linked ${target_name} LINK_LIBRARIES)
    set(_laz_uses_embedded FALSE)
    if(_laz_linked AND ";${_laz_linked};" MATCHES ";lazcpp::sdk_(embedded|static);")
        set(_laz_uses_embedded TRUE)
    endif()
    if(WIN32 AND NOT ARG_NO_DLL_COPY AND NOT _laz_uses_embedded AND EXISTS "${LAZCPP_DLL_FILE}")
        add_custom_command(TARGET ${target_name} POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                    "${LAZCPP_DLL_FILE}" "$<TARGET_FILE_DIR:${target_name}>/lazcpp.dll"
            VERBATIM)
    elseif(APPLE AND NOT ARG_NO_DLL_COPY AND NOT _laz_uses_embedded AND EXISTS "${LAZCPP_SO_FILE}")
        get_target_property(_laz_is_bundle_rpath ${target_name} MACOSX_BUNDLE)
        if(ARG_MACOS_BUNDLE OR _laz_is_bundle_rpath)
            set_property(TARGET ${target_name} APPEND PROPERTY BUILD_RPATH "@executable_path/../Frameworks")
            set_property(TARGET ${target_name} APPEND PROPERTY INSTALL_RPATH "@executable_path/../Frameworks")
            add_custom_command(TARGET ${target_name} POST_BUILD
                COMMAND ${CMAKE_COMMAND} -E make_directory
                        "$<TARGET_BUNDLE_CONTENT_DIR:${target_name}>/Frameworks"
                COMMAND ${CMAKE_COMMAND} -E copy_if_different
                        "${LAZCPP_SO_FILE}" "$<TARGET_BUNDLE_CONTENT_DIR:${target_name}>/Frameworks/liblazcpp.dylib"
                VERBATIM)
        else()
            set_property(TARGET ${target_name} APPEND PROPERTY BUILD_RPATH "@executable_path")
            set_property(TARGET ${target_name} APPEND PROPERTY INSTALL_RPATH "@executable_path")
            add_custom_command(TARGET ${target_name} POST_BUILD
                COMMAND ${CMAKE_COMMAND} -E copy_if_different
                        "${LAZCPP_SO_FILE}" "$<TARGET_FILE_DIR:${target_name}>/liblazcpp.dylib"
                VERBATIM)
        endif()
    elseif(NOT WIN32 AND NOT APPLE AND NOT ARG_NO_DLL_COPY AND NOT _laz_uses_embedded AND EXISTS "${LAZCPP_SO_FILE}")
        set_property(TARGET ${target_name} APPEND PROPERTY BUILD_RPATH "\$ORIGIN")
        set_property(TARGET ${target_name} APPEND PROPERTY INSTALL_RPATH "\$ORIGIN")
        add_custom_command(TARGET ${target_name} POST_BUILD
            COMMAND ${CMAKE_COMMAND} -E copy_if_different
                    "${LAZCPP_SO_FILE}" "$<TARGET_FILE_DIR:${target_name}>/liblazcpp.so"
            VERBATIM)
    endif()
endfunction()

# Generate a C++11-C++23 typed UI binding header (and optional embedded .cpp / wrapper call)
# from a Lazarus text .lfm file at build time.
# Usage:
#   lazcpp_add_lfm(<target>
#       LFM <path/to/Form.lfm>
#       [NAME <UiStructName>]
#       [NAMESPACE <ns>]
#       [OUTPUT_DIR <dir>]
#       [NO_EMBED]
#       [EMIT_CPP]
#       [EMIT_STATIC_REG]
#       [STRICT_TYPES]
#       [CLASS_MAP <json>]
#       [WRAP_INCLUDE <hdr>...]
#       [WRAP_CALL <expr>]
#       [WRAP_FORMAT <bytes|raw>]
#       [TRANSFORM_CMD <cmd>]
#       [TRANSFORM_DEPENDS <file>...]
#   )
function(lazcpp_add_lfm target_name)
    cmake_parse_arguments(ARG
        "NO_EMBED;EMIT_CPP;EMIT_STATIC_REG;STRICT_TYPES"
        "LFM;NAME;NAMESPACE;OUTPUT_DIR;CLASS_MAP;WRAP_CALL;WRAP_FORMAT;TRANSFORM_CMD"
        "WRAP_INCLUDE;TRANSFORM_DEPENDS"
        ${ARGN})

    if(NOT ARG_LFM)
        message(FATAL_ERROR "lazcpp_add_lfm: LFM argument is required")
    endif()

    get_filename_component(_laz_lfm_abs "${ARG_LFM}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
    if(NOT EXISTS "${_laz_lfm_abs}")
        message(FATAL_ERROR "lazcpp_add_lfm: LFM file not found: ${_laz_lfm_abs}")
    endif()

    set(_laz_lfm2hpp "${_LAZCPP_SDK_DIR}/scripts/lfm2hpp.py")
    if(NOT EXISTS "${_laz_lfm2hpp}")
        set(_laz_lfm2hpp "${_LAZCPP_SDK_DIR}/../scripts/lfm2hpp.py")
    endif()
    if(NOT EXISTS "${_laz_lfm2hpp}")
        message(FATAL_ERROR "lazcpp_add_lfm: lfm2hpp.py not found under ${_LAZCPP_SDK_DIR}")
    endif()

    find_package(Python3 COMPONENTS Interpreter REQUIRED)

    get_filename_component(_laz_lfm_stem "${_laz_lfm_abs}" NAME_WLE)
    string(REGEX REPLACE "[^A-Za-z0-9_]" "_" _laz_lfm_stem_safe "${_laz_lfm_stem}")
    if(ARG_NAME)
        set(_laz_base_name "${ARG_NAME}")
    else()
        set(_laz_base_name "Ui${_laz_lfm_stem_safe}")
    endif()

    if(ARG_OUTPUT_DIR)
        get_filename_component(_laz_out_dir "${ARG_OUTPUT_DIR}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_BINARY_DIR}")
    else()
        set(_laz_out_dir "${CMAKE_CURRENT_BINARY_DIR}/generated/${target_name}")
    endif()

    set(_laz_out_hpp "${_laz_out_dir}/${_laz_base_name}.hpp")
    set(_laz_outputs "${_laz_out_hpp}")
    set(_laz_deps "${_laz_lfm_abs}" "${_laz_lfm2hpp}")
    set(_laz_cmd
        "${Python3_EXECUTABLE}" "${_laz_lfm2hpp}"
        "${_laz_lfm_abs}"
        "-o" "${_laz_out_hpp}"
        "--name" "${_laz_base_name}"
        "--sdk-include" "${LAZCPP_INCLUDE_DIR}"
    )
    if(ARG_NAMESPACE)
        list(APPEND _laz_cmd "--namespace" "${ARG_NAMESPACE}")
    endif()
    if(ARG_NO_EMBED)
        list(APPEND _laz_cmd "--no-embed")
    endif()
    if(ARG_STRICT_TYPES)
        list(APPEND _laz_cmd "--strict-types")
    endif()
    if(ARG_CLASS_MAP)
        get_filename_component(_laz_cm_abs "${ARG_CLASS_MAP}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        if(NOT EXISTS "${_laz_cm_abs}")
            message(FATAL_ERROR "lazcpp_add_lfm: CLASS_MAP not found: ${_laz_cm_abs}")
        endif()
        list(APPEND _laz_cmd "--class-map" "${_laz_cm_abs}")
        list(APPEND _laz_deps "${_laz_cm_abs}")
    endif()
    if(ARG_EMIT_CPP)
        set(_laz_out_cpp "${_laz_out_dir}/${_laz_base_name}.cpp")
        list(APPEND _laz_cmd "--emit-cpp" "${_laz_out_cpp}")
        list(APPEND _laz_outputs "${_laz_out_cpp}")
    endif()
    if(ARG_EMIT_STATIC_REG)
        set(_laz_out_reg "${_laz_out_dir}/${_laz_base_name}_laz_reg.cpp")
        list(APPEND _laz_cmd "--emit-static-reg" "${_laz_out_reg}")
        list(APPEND _laz_outputs "${_laz_out_reg}")
        if(LAZCPP_STATIC_LIB_FILE)
            get_filename_component(_laz_static_dir "${LAZCPP_STATIC_LIB_FILE}" DIRECTORY)
            set(_laz_manifest "${_laz_static_dir}/static_reg_classes.txt")
            if(EXISTS "${_laz_manifest}")
                list(APPEND _laz_cmd "--static-manifest" "${_laz_manifest}")
                list(APPEND _laz_deps "${_laz_manifest}")
            endif()
        endif()
    endif()
    foreach(_laz_inc IN LISTS ARG_WRAP_INCLUDE)
        list(APPEND _laz_cmd "--wrap-include" "${_laz_inc}")
    endforeach()
    if(ARG_WRAP_CALL)
        list(APPEND _laz_cmd "--wrap-call" "${ARG_WRAP_CALL}")
    endif()
    if(ARG_WRAP_FORMAT)
        list(APPEND _laz_cmd "--wrap-format" "${ARG_WRAP_FORMAT}")
    endif()
    if(ARG_TRANSFORM_CMD)
        list(APPEND _laz_cmd "--transform-cmd" "${ARG_TRANSFORM_CMD}")
    endif()
    foreach(_laz_tdep IN LISTS ARG_TRANSFORM_DEPENDS)
        get_filename_component(_laz_tdep_abs "${_laz_tdep}" ABSOLUTE BASE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
        list(APPEND _laz_deps "${_laz_tdep_abs}")
    endforeach()

    add_custom_command(
        OUTPUT ${_laz_outputs}
        COMMAND ${CMAKE_COMMAND} -E make_directory "${_laz_out_dir}"
        COMMAND ${_laz_cmd}
        DEPENDS ${_laz_deps}
        COMMENT "Generating ${_laz_base_name}.hpp from ${_laz_lfm_stem}.lfm"
        VERBATIM
    )

    target_include_directories(${target_name} PRIVATE "${_laz_out_dir}")
    target_sources(${target_name} PRIVATE ${_laz_outputs})
endfunction()

# Force-link all built optional class stubs when using lazcpp::sdk_static
# (escape hatch for apps that load arbitrary un-scanned .lfm files at runtime).
function(lazcpp_enable_static_eager_all target_name)
    if(WIN32)
        if(MSVC)
            if(CMAKE_SIZEOF_VOID_P EQUAL 4)
                target_link_options(${target_name} PRIVATE "/INCLUDE:_laz_reg_all@0")
            else()
                target_link_options(${target_name} PRIVATE "/INCLUDE:laz_reg_all")
            endif()
        elseif(MINGW)
            if(CMAKE_SIZEOF_VOID_P EQUAL 4)
                target_link_options(${target_name} PRIVATE "-Wl,-u,_laz_reg_all@0")
            else()
                target_link_options(${target_name} PRIVATE "-Wl,-u,laz_reg_all")
            endif()
        endif()
    elseif(APPLE)
        target_link_options(${target_name} PRIVATE "-Wl,-u,_laz_reg_all")
    else()
        target_link_options(${target_name} PRIVATE "-Wl,-u,laz_reg_all")
    endif()
endfunction()
