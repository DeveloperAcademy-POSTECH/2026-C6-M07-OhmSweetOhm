#include "NFCIntegration.h"
#include <cassert>
#include <vector>
int main() {
    const uint8_t uid[] = {4,0xDC,0x93,0x82,0x49,0x24,0x90};
    const uint8_t uid2[] = {4,0xDC,0x98,0x82,0x49,0x24,0x90};
    const uint8_t stranger[] = {4,0x11,0x22,0x33,0x44,0x55,0x66};
    assert(NFCProtocol::isCarrot(uid,7) && NFCProtocol::isCarrot(uid2,7));
    assert(!NFCProtocol::isCarrot(uid,6) && !NFCProtocol::isCarrot(stranger,7));
    NFCIntegration integration;
    std::vector<uint8_t> sent; int notifications = 0; bool linkUp = true;
    auto notify = [&](const uint8_t* p, size_t n) { if (!linkUp) return false; sent.assign(p,p+n); ++notifications; return true; };
    assert(!integration.tag(1,uid,7,notify) && notifications==0);          // READY gate
    integration.connected(true);
    assert(integration.tag(1,uid,7,notify));
    assert(sent == std::vector<uint8_t>({1,0x20,0,0,0,1,4,0xDC,0x93,0x82,0x49,0x24,0x90}));
    assert(!integration.tag(1,uid,7,notify) && notifications==1);          // duplicate sequence
    assert(integration.tag(2,uid2,7,notify) && notifications==2);          // next tag needs no app reply
    assert(integration.tag(3,uid,7,notify) && sent[5]==3);                 // never blocks waiting
    assert(!integration.tag(4,stranger,7,notify) && notifications==3);     // unregistered UID
    linkUp = false;
    assert(!integration.tag(4,uid,7,notify));                              // failed notify not recorded
    linkUp = true;
    assert(integration.tag(4,uid,7,notify) && notifications==4);
    integration.connected(false);
    assert(!integration.tag(5,uid,7,notify));
    integration.connected(true);
    assert(integration.tag(4,uid,7,notify) && notifications==5);           // new connection resets dedupe
}
