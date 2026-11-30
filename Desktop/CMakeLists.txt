cmake_minimum_required(VERSION 3.10)
project(Desktop)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(MSVC)
    set(CMAKE_CXX_FLAGS_RELWITHDEBINFO "/O2 /Zi /DNDEBUG")
    set(CMAKE_EXE_LINKER_FLAGS_RELWITHDEBINFO "/DEBUG")
endif()

set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)
# Generated ui_*.h include promoted widgets (e.g. NxTableView.h) from this directory.
set(CMAKE_INCLUDE_CURRENT_DIR ON)

file(GLOB HEADER_FILES *.h)
file(GLOB SOURCE_FILES *.cpp)
file(GLOB UI_FILES *.ui)
file(GLOB RESOURCE_FILES ../Assets/Icons/*.qrc)
if(WIN32)
    file(GLOB RESOURCE_ICONS ../Assets/Icons/*.rc)
endif()

source_group("Forms" FILES ${UI_FILES})
source_group("Resources" FILES ${RESOURCE_FILES})
source_group("Resources" FILES ${RESOURCE_ICONS})

set(APP_TYPE WIN32)
add_executable(${PROJECT_NAME} ${APP_TYPE} ${SOURCE_FILES} ${HEADER_FILES} ${UI_FILES} ${RESOURCE_FILES} ${RESOURCE_ICONS})

find_package(Qt6 REQUIRED COMPONENTS Core Widgets Gui Network SerialPort Sql Concurrent)

# xqt packages hold Release libraries, on Windows also Debug ones. The other configurations
# (RelWithDebInfo is the default) must use Release: MSVC would otherwise pick the Debug
# libraries and fail on the runtime mismatch.
set(CMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO Release)
set(CMAKE_MAP_IMPORTED_CONFIG_MINSIZEREL Release)
find_package(xqt REQUIRED COMPONENTS Core Gui Widgets Network SerialPort)
unset(CMAKE_MAP_IMPORTED_CONFIG_RELWITHDEBINFO)
unset(CMAKE_MAP_IMPORTED_CONFIG_MINSIZEREL)

target_link_libraries(${PROJECT_NAME} PRIVATE
Qt6::Core
Qt6::Widgets
Qt6::Network
Qt6::SerialPort
Qt6::Sql
Qt6::Concurrent
xqt::Core
xqt::Gui
xqt::Widgets
xqt::Network
xqt::SerialPort
)

# Qt deploy
get_target_property(QMAKE_EXECUTABLE Qt6::qmake IMPORTED_LOCATION)
get_filename_component(QT_BIN_DIR "${QMAKE_EXECUTABLE}" DIRECTORY)
find_program(WINDEPLOYQT_EXECUTABLE windeployqt HINTS "${QT_BIN_DIR}")

# Runtime files the app looks for next to its executable (applicationDirPath()).
add_custom_command(TARGET ${PROJECT_NAME} POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/../Default Files" "$<TARGET_FILE_DIR:${PROJECT_NAME}>/Default Files"
    COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/../Assets/Themes" "$<TARGET_FILE_DIR:${PROJECT_NAME}>/Themes"
    COMMENT "Copying Default Files and Themes next to the executable..."
)

# Post-build
if(CMAKE_SYSTEM_NAME MATCHES "Windows")
    add_custom_command(TARGET ${PROJECT_NAME} POST_BUILD
        COMMAND "${WINDEPLOYQT_EXECUTABLE}"
                $<$<CONFIG:Debug>:--debug>
                $<$<CONFIG:Release>:--release>
                $<$<CONFIG:RelWithDebInfo>:--release>
                $<$<CONFIG:MinSizeRel>:--release>
                --compiler-runtime
                "$<TARGET_FILE:${PROJECT_NAME}>"
        COMMENT "Running windeployqt..."
    )
    file(COPY "../Default Files" DESTINATION ${BUILD_DIR})
    file(COPY "../Assets/Themes" DESTINATION ${BUILD_DIR})
endif() 



