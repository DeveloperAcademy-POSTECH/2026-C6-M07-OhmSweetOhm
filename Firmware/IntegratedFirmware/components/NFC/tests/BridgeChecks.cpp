#include <cassert>
#include <cstdio>
#include "NFCBridge.h"
#include "NFCReader.h"
void (*entry)(void*); bool begun=false; unsigned reads=0, ticks=0, posts=0, paused=0;
struct Done {};
int xTaskCreate(void(*fn)(void*),const char*,unsigned,void*,unsigned,void*) { entry=fn; return 1; }
void vTaskDelay(int) {
    if(!begun) return;
    if(reads==1 && NFCBridge::isSuspended()) {
        assert(posts==0); ++paused;
        if(paused==3) { NFCBridge::setSuspended(false); assert(NFCBridge::isSuspended()); }
    }
    if(reads==2) { assert(!NFCBridge::isSuspended() && posts==1 && paused==3 && ticks>=5); throw Done{}; }
}
bool NFCReader::begin(i2c_master_bus_handle_t) { begun=true; return true; }
void NFCReader::update() {
    ++reads;
    if(reads==1) {
        NFCBridge::setSuspended(true);
        assert(!NFCBridge::isSuspended()); // must not ACK while PN532 operation is in flight
    }
}
esp_err_t i2c_master_get_bus_handle(int,i2c_master_bus_handle_t* bus) { *bus=reinterpret_cast<void*>(1); return ESP_OK; }
esp_err_t i2c_new_master_bus(const i2c_master_bus_config_t*,i2c_master_bus_handle_t*) { assert(false); return ESP_FAIL; }
esp_err_t i2c_del_master_bus(i2c_master_bus_handle_t) { assert(false); return ESP_OK; }
esp_err_t i2c_master_probe(i2c_master_bus_handle_t,unsigned,int) { return ESP_ERR_NOT_FOUND; }
std::int64_t esp_timer_get_time() { return 0; }
namespace NFCBridge {
std::uint32_t generation() { return 1; }
void postTag(const Tag&,std::uint32_t) { ++posts; }
void tick() { ++ticks; }
}
int main() {
    assert(NFCBridge::start());
    try { entry(nullptr); } catch(const Done&) {}
    assert(reads==2 && posts==1);
    std::puts("NFCBridge: real pause acknowledgement, in-flight tag discard, expiry tick and resume passed");
}
