#pragma once
#include <stdint.h>
#include <stddef.h>

namespace OSOCarrotConfig {
// ESP32-S3 DevKitC-1 GPIO numbers. Set these to the actual wiring before upload.
// The previous PN532-only sketch used board aliases D4/D5; these are NOT universal GPIO 4/5.
// Existing CharacterMotion servos occupy GPIO 4,5,6,7,15,16, so this example uses 8/9.
constexpr int SDA_PIN = 8;
constexpr int SCL_PIN = 9;
constexpr uint8_t CARROT_UID[] = {0x04, 0xDD, 0x95, 0x82, 0x49, 0x24, 0x90};
constexpr size_t CARROT_UID_SIZE = sizeof(CARROT_UID);
constexpr uint32_t TAG_RELEASE_MS = 400;
constexpr uint32_t READER_TIMEOUT_MS = 40;
constexpr uint32_t READER_POLL_MS = 80;
constexpr char DEVICE_NAME[] = "OhmSweetOhm-NFC";
constexpr char SERVICE_UUID[] = "B04A2E8E-0E96-4CD7-BB02-B6ED09BED1D5";
constexpr char COMMAND_UUID[] = "26F472AC-B01E-4525-8FB4-79E6A39CECDE";
constexpr char MESSAGE_UUID[] = "25573411-81E9-42DF-B49E-8BBE2759C73F";
}
