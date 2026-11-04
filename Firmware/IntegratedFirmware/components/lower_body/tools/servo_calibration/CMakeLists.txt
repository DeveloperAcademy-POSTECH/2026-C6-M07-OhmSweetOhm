cmake_minimum_required(VERSION 3.16)

set(IDF_TARGET "esp32s3" CACHE STRING "ESP-IDF target")

# Share N16R8 board and USB-console defaults across the standalone projects.
# An explicit -D SDKCONFIG_DEFAULTS=... can select a different board profile.
if(NOT DEFINED SDKCONFIG_DEFAULTS)
    set(SDKCONFIG_DEFAULTS "${CMAKE_CURRENT_LIST_DIR}/../../sdkconfig.defaults")
endif()
# Relative path to the shared lower_body component.
set(EXTRA_COMPONENT_DIRS
    "${CMAKE_CURRENT_LIST_DIR}/../.."
    "${CMAKE_CURRENT_LIST_DIR}/../../../leg_stand"
)

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(lower_body_servo_calibration)
