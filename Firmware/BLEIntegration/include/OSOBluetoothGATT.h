#pragma once

#include <cstddef>
#include <cstdint>

namespace OSOBluetoothGATT {

constexpr char deviceName[] = "OhmSweetOhm-BLE-TEST";

constexpr char serviceUUID[] =
    "B04A2E8E-0E96-4CD7-BB02-B6ED09BED1D5";
constexpr char commandCharacteristicUUID[] =
    "26F472AC-B01E-4525-8FB4-79E6A39CECDE";
constexpr char deviceMessageCharacteristicUUID[] =
    "25573411-81E9-42DF-B49E-8BBE2759C73F";

constexpr uint8_t ping[] = {0x50, 0x49, 0x4E, 0x47};
constexpr size_t pingSize = sizeof(ping);

constexpr uint8_t ready[] = {0x52, 0x45, 0x41, 0x44, 0x59};
constexpr size_t readySize = sizeof(ready);

}  // namespace OSOBluetoothGATT
