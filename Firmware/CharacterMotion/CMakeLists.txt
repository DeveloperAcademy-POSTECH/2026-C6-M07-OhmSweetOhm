cmake_minimum_required(VERSION 3.16)

if(NOT EXISTS "${CMAKE_CURRENT_LIST_DIR}/components/arduino/CMakeLists.txt")
    message(FATAL_ERROR "Arduino component is missing. Run ./scripts/setup-arduino.sh first.")
endif()

# Keep the existing PlatformIO source layout while building it as an IDF component.
set(EXTRA_COMPONENT_DIRS "${CMAKE_CURRENT_LIST_DIR}/src")

include($ENV{IDF_PATH}/tools/cmake/project.cmake)

# Match the ESP32-S3 USB serial and PSRAM definitions in platformio.ini.
list(APPEND compile_definitions
    "-DARDUINO_USB_MODE=1"
    "-DARDUINO_USB_CDC_ON_BOOT=1"
    "-DBOARD_HAS_PSRAM"
)

project(CharacterMotion)

# Arduino 4.0.0-RC1 includes an IDF 6.1 HAL header that GCC 15 flags for
# partial aggregate initialization. Keep the workaround scoped to Arduino.
idf_component_get_property(arduino_lib arduino COMPONENT_LIB)
target_compile_options(${arduino_lib} PRIVATE -Wno-error=missing-field-initializers)
