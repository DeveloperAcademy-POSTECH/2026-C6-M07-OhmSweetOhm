#include "NFCReader.h"
#include "esp_log.h"
#include <cassert>
#include <cstring>
#include <vector>
namespace {
int64_t nowUs = 100000;
uint8_t commandByte=0;
bool ackNext=false, present=true, corrupt=false, ioFailure=false;
uint8_t uidMiddle = 0x93;
int removals=0;
int transientFailures=0, transmissions=0;
esp_err_t transientError=ESP_ERR_INVALID_STATE;
}
int64_t esp_timer_get_time() { return nowUs; }
void vTaskDelay(int ticks) { nowUs += ticks*1000; }
esp_err_t i2c_master_bus_add_device(i2c_master_bus_handle_t bus,const i2c_device_config_t* cfg,i2c_master_dev_handle_t* device) {
    assert(bus && cfg->device_address==0x24 && cfg->scl_speed_hz==100000);
    *device = reinterpret_cast<void*>(2); return ESP_OK;
}
esp_err_t i2c_master_bus_rm_device(i2c_master_dev_handle_t) { ++removals; return ESP_OK; }
esp_err_t i2c_master_transmit(i2c_master_dev_handle_t,const uint8_t* p,size_t n,int) {
    assert(n>=9 && p[0]==0 && p[1]==0 && p[2]==0xFF && uint8_t(p[3]+p[4])==0);
    uint8_t sum=0; for (size_t i=5;i<n-1;++i) sum+=p[i]; assert(sum==0 && p[n-1]==0);
    ++transmissions;
    commandByte=p[6]; ackNext=true; return ESP_OK;
}
esp_err_t i2c_master_receive(i2c_master_dev_handle_t,uint8_t* out,size_t n,int) {
    if (ioFailure) return ESP_ERR_TIMEOUT;
    if (transientFailures>0) { --transientFailures; return transientError; }
    assert(n > 1); // Ready status must never be read separately from its frame.
    std::memset(out,0,n);
    if (ackNext) {
        const uint8_t ack[]={1,0,0,0xFF,0,0xFF,0};
        assert(n==sizeof(ack)); std::memcpy(out,ack,n); ackNext=false; return ESP_OK;
    }
    std::vector<uint8_t> body;
    if (commandByte==2) body={0x32,1,6,7};
    if (commandByte==0x4A) body=present ? std::vector<uint8_t>{1,1,0,0,0,7,4,0xDC,0x93,0x82,0x49,0x24,0x90} : std::vector<uint8_t>{0};
    if (commandByte==0x4A && present) body[8] = uidMiddle;
    out[0]=1; out[3]=0xFF; out[4]=uint8_t(body.size()+2); out[5]=uint8_t(0-out[4]);
    out[6]=0xD5; out[7]=uint8_t(commandByte+1);
    std::memcpy(out+8,body.data(),body.size());
    uint8_t sum=0; for(size_t i=6;i<6+size_t(out[4]);++i) sum+=out[i];
    out[6+out[4]]=uint8_t(0-sum)+(corrupt ? 1 : 0);
    return ESP_OK;
}
int main() {
    NFCReader reader;
    assert(!reader.begin(nullptr));
    const auto bus = reinterpret_cast<i2c_master_bus_handle_t>(1);
    // Match the first firmware-version ACK receive failure seen on ESP-IDF.
    transientError=ESP_ERR_INVALID_RESPONSE; transientFailures=1;
    assert(reader.begin(bus));
    assert(transientFailures==0 && transmissions==3); // Version, SAM, RF config sent once each.
    assert(nfcTestVisibleLogs==0);
    transientError=ESP_ERR_INVALID_STATE;
    NFCReader::Event event;
    const int beforeScan = transmissions;
    transientFailures=2;
    reader.update(); assert(reader.poll(event) && event.sequence==1 && event.uid[2]==0x93);
    assert(transientFailures==0 && transmissions==beforeScan+1); // status retries do not resend commands
    assert(nfcTestVisibleLogs==1); // One accepted trigger, even after read retries.
    nowUs+=100000; reader.update(); assert(!reader.poll(event));
    assert(nfcTestVisibleLogs==1); // Held tag does not log again.
    present=false; transientError=ESP_ERR_INVALID_RESPONSE; transientFailures=1;
    nowUs+=500000; reader.update(); assert(!reader.poll(event));
    assert(transientFailures==0 && nfcTestVisibleLogs==1); // Idle retry is silent.
    present=true; uidMiddle=0x98; nowUs+=100000; reader.update(); assert(!reader.poll(event));
    nowUs=9199999; reader.update(); assert(!reader.poll(event));
    assert(nfcTestVisibleLogs==1); // Cooldown is silent.
    nowUs=9300000; reader.update(); assert(reader.poll(event) && event.sequence==2 && event.uid[2]==0x98);
    assert(nfcTestVisibleLogs==2);
    nowUs+=9100000; reader.update(); assert(!reader.poll(event)); // held sticker never repeats
    assert(nfcTestVisibleLogs==2);
    present=false; nowUs+=500000; reader.update();
    present=true; nowUs+=100000; reader.update(); assert(reader.poll(event) && event.sequence==3);
    assert(nfcTestVisibleLogs==3);
    corrupt=true; nowUs+=100000; reader.update(); assert(!reader.isInitialized() && reader.lastError()==ESP_ERR_INVALID_RESPONSE);
    reader.end(); assert(removals==1);
    corrupt=false; assert(reader.begin(reinterpret_cast<i2c_master_bus_handle_t>(1)));
    ioFailure=true; nowUs+=100000; reader.update(); assert(!reader.isInitialized() && !reader.poll(event));
    ioFailure=false; transientError=ESP_ERR_INVALID_RESPONSE; transientFailures=5;
    const int beforeFailedInit=transmissions;
    assert(!reader.begin(bus) && reader.lastError()==ESP_ERR_INVALID_RESPONSE);
    assert(transientFailures==1 && transmissions==beforeFailedInit+1); // Initial read plus three retries.
}
