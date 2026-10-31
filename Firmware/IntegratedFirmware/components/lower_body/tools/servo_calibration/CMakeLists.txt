cmake_minimum_required(VERSION 3.16)

set(IDF_TARGET "esp32s3")
# Relative path to the shared lower_body component.
set(EXTRA_COMPONENT_DIRS "../..")

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(lower_body_servo_calibration)
