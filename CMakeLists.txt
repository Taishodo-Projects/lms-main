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
# The target selects ThirdParty/libqt_<version>/<LMS_TARGET_OS>/<LMS_TARGET_ARCH>:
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

# Newest libqt_<version> that has a build for the target.
file(GLOB _qt_roots LIST_DIRECTORIES true "${LMS_THIRDPARTY_DIR}/libqt_*")
list(SORT _qt_roots COMPARE NATURAL ORDER DESCENDING)
set(LIBQT_DIR "")
foreach(_root IN LISTS _qt_roots)
    if(EXISTS "${_root}/${LMS_TARGET_OS}/${LMS_TARGET_ARCH}/lib/cmake/Qt6")
        set(LIBQT_DIR "${_root}/${LMS_TARGET_OS}/${LMS_TARGET_ARCH}")
        break()
    endif()
endforeach()
if(NOT LIBQT_DIR)
    message(FATAL_ERROR "Qt for ${LMS_TARGET_OS}/${LMS_TARGET_ARCH} not found in ${LMS_THIRDPARTY_DIR}.\n"
                        "Add its package to ThirdParty.txt and run update_3rd.")
endif()

message(STATUS "Target: ${LMS_TARGET_OS}/${LMS_TARGET_ARCH}")
message(STATUS "Qt:     ${LIBQT_DIR}")
list(PREPEND CMAKE_PREFIX_PATH "${LIBQT_DIR}")

add_subdirectory(Desktop)
set_property(DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} PROPERTY VS_STARTUP_PROJECT Desktop)
