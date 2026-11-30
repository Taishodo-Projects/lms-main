cmake_minimum_required(VERSION 3.21)

# Single-config generators (Ninja, Makefiles) default to RelWithDebInfo.
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE "RelWithDebInfo" CACHE STRING "Choose the type of build." FORCE)
endif()

project(LMS)

if (NOT DEFINED BUILD_MAJOR_VERSION)
    set( BUILD_MAJOR_VERSION 99 )
endif()

if (NOT DEFINED BUILD_MINOR_VERSION)
    set( BUILD_MINOR_VERSION 99 )
endif()

if (NOT DEFINED BUILD_PATCH_VERSION)
    set( BUILD_PATCH_VERSION 99 )
endif()

add_definitions(-DBUILD_MAJOR_VERSION=${BUILD_MAJOR_VERSION})
add_definitions(-DBUILD_MINOR_VERSION=${BUILD_MINOR_VERSION})
add_definitions(-DBUILD_PATCH_VERSION=${BUILD_PATCH_VERSION})

if (NOT DEFINED BUILD_DIR)
    set( BUILD_DIR "${CMAKE_SOURCE_DIR}/_build" )
endif()

if(CMAKE_CONFIGURATION_TYPES)
    foreach(build_type ${CMAKE_CONFIGURATION_TYPES})
        string(TOUPPER ${build_type} build_type_upper)
        set(CMAKE_RUNTIME_OUTPUT_DIRECTORY_${build_type_upper} "${BUILD_DIR}/${build_type}/exe")
        set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY_${build_type_upper} "${BUILD_DIR}/${build_type}/libs")
    endforeach()
else()
    set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${BUILD_DIR}/${CMAKE_BUILD_TYPE}/exe")
    set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${BUILD_DIR}/${CMAKE_BUILD_TYPE}/libs")
endif()

# ---------------------------------------------------------------------------
# Third-party packages in ThirdParty/ (installed by update_3rd.sh / update_3rd.cmd).
#
# The target selects ThirdParty/<package>_<version>/<LMS_TARGET_OS>/<LMS_TARGET_ARCH> of each package
# (libqt = Qt, libxqt = xqt, the X* subclasses of the Qt classes):
#   LMS_TARGET_OS   = Windows | Linux | MacOS
#   LMS_TARGET_ARCH = amd64 | arm64
# generator.py passes them as environment variables. They are cached, so a later re-configure
# (e.g. started by Visual Studio) keeps them. Without them, the target is detected from the build.
set(LMS_THIRDPARTY_DIR "${CMAKE_SOURCE_DIR}/ThirdParty")

foreach(_var LMS_TARGET_OS LMS_TARGET_ARCH)
    if(NOT "$ENV{${_var}}" STREQUAL "")
        set(${_var} "$ENV{${_var}}" CACHE STRING "Target of the third-party packages" FORCE)
    endif()
endforeach()

if(NOT LMS_TARGET_OS)
    if(WIN32)
        set(LMS_TARGET_OS "Windows")
    elseif(APPLE)
        set(LMS_TARGET_OS "MacOS")
    elseif(UNIX)
        set(LMS_TARGET_OS "Linux")
    else()
        message(FATAL_ERROR "Unsupported OS: ${CMAKE_SYSTEM_NAME}")
    endif()
endif()

if(NOT LMS_TARGET_ARCH)
    if(CMAKE_GENERATOR_PLATFORM)                # Visual Studio: -A x64 / ARM64
        set(_arch "${CMAKE_GENERATOR_PLATFORM}")
    elseif(CMAKE_OSX_ARCHITECTURES)
        set(_arch "${CMAKE_OSX_ARCHITECTURES}")
    else()
        set(_arch "${CMAKE_SYSTEM_PROCESSOR}")
    endif()
    string(TOLOWER "${_arch}" _arch)
    if(_arch MATCHES "^(aarch64|arm64)$")
        set(LMS_TARGET_ARCH "arm64")
    elseif(_arch MATCHES "^(x86_64|amd64|x64)$")
        set(LMS_TARGET_ARCH "amd64")
    else()
        message(FATAL_ERROR "Unsupported architecture: ${_arch}")
    endif()
endif()

# lms_find_thirdparty(<out_var> <name> <glob> <config_subdir>)
#   Newest ThirdParty/<glob> that has a build for the target, i.e. <root>/<OS>/<ARCH>/<config_subdir>.
#   Sets <out_var> to <root>/<OS>/<ARCH> and <out_var>_VERSION to the <version> of <root> = <package>_<version>.
function(lms_find_thirdparty out_var name glob config_subdir)
    file(GLOB _roots LIST_DIRECTORIES true "${LMS_THIRDPARTY_DIR}/${glob}")
    list(SORT _roots COMPARE NATURAL ORDER DESCENDING)
    foreach(_root IN LISTS _roots)
        set(_dir "${_root}/${LMS_TARGET_OS}/${LMS_TARGET_ARCH}")
        if(EXISTS "${_dir}/${config_subdir}")
            get_filename_component(_root_name "${_root}" NAME)
            string(REGEX REPLACE "^[^_]*_" "" _version "${_root_name}")
            set(${out_var} "${_dir}" PARENT_SCOPE)
            set(${out_var}_VERSION "${_version}" PARENT_SCOPE)
            return()
        endif()
    endforeach()
    message(FATAL_ERROR "${name} for ${LMS_TARGET_OS}/${LMS_TARGET_ARCH} not found in ${LMS_THIRDPARTY_DIR}.\n"
                        "Add its package to ThirdParty.txt and run update_3rd.")
endfunction()

lms_find_thirdparty(LIBQT_DIR "Qt" "libqt_*" "lib/cmake/Qt6")
# xqt is built against one exact Qt version, and its package carries that version.
lms_find_thirdparty(LIBXQT_DIR "xqt ${LIBQT_DIR_VERSION}" "libxqt_${LIBQT_DIR_VERSION}" "lib/cmake/xqt")

message(STATUS "Target: ${LMS_TARGET_OS}/${LMS_TARGET_ARCH}")
message(STATUS "Qt:     ${LIBQT_DIR}")
message(STATUS "xqt:    ${LIBXQT_DIR}")
list(PREPEND CMAKE_PREFIX_PATH "${LIBQT_DIR}" "${LIBXQT_DIR}")

add_subdirectory(Desktop)
set_property(DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} PROPERTY VS_STARTUP_PROJECT Desktop)
