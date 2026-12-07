#include "ble/BLEController.h"
#include "bridge/sil_internal.h"
#include "esp_log.h"
BLEController* BLEController::activeController=nullptr;
bool BLEController::begin(){ {auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);s.ble_ready=true;s.ble_pending=false;} initialized=true;activeController=this;ESP_LOGI("BLE_SIM","ready (terminal command ingress; no radio/NimBLE scheduling)");return true;}
bool BLEController::pollCommand(CharacterCommand& out) {
 auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);if(!initialized||!s.ble_pending)return false;
 out={static_cast<CharacterCommandType>(s.ble_type),static_cast<std::uint8_t>(s.ble_value)};s.ble_pending=false;return true;
}
void BLEController::updatePhoneAttachmentState(bool value) {phoneAttached=value;phoneAttachmentStateKnown=true;ESP_LOGI("BLE_SIM","phone=%s",value?"ATTACHED":"DETACHED");}
