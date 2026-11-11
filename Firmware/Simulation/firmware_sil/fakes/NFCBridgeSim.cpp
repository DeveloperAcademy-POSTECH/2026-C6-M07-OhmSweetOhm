#include "NFCBridge.h"
#include "esp_timer.h"
#include <atomic>
namespace {std::atomic<bool> suspended{false};}
namespace NFCBridge {
bool start(i2c_master_bus_t*){return true;}
void setSuspended(bool value){suspended=value;}
bool isSuspended(){return suspended;}
bool pollEmotion(std::uint8_t&){return false;}
std::uint32_t generation(){return 1;}
void postTag(const Tag&,std::uint32_t){}
void tick(){}
std::int64_t nowMs(){return esp_timer_get_time()/1000;}
}
