#include "NFCIntegration.h"
#include <cassert>
#include <vector>
int main() {
    const uint8_t uid[] = {4,0xDC,0x93,0x82,0x49,0x24,0x90};
    const uint8_t uid2[] = {4,0xDC,0x98,0x82,0x49,0x24,0x90};
    assert(NFCProtocol::isCarrot(uid,7) && NFCProtocol::isCarrot(uid2,7));
    assert(!NFCProtocol::isCarrot(uid,6));
    NFCIntegration integration;
    std::vector<uint8_t> sent;
    auto notify = [&](const uint8_t* p, size_t n) { sent.assign(p,p+n); return true; };
    int motions=0; auto play = [&](uint8_t e) { assert(e==6); ++motions; return true; };
    uint8_t feed[] = {1,0x21,0,0,0,1,6};
    assert(!integration.tag(1,uid,7,0,notify));
    assert(!integration.command(feed,7,play,notify));
    integration.connected(true);
    assert(integration.tag(1,uid,7,0,notify));
    assert(sent == std::vector<uint8_t>({1,0x20,0,0,0,1,4,0xDC,0x93,0x82,0x49,0x24,0x90}));
    assert(!integration.tag(2,uid2,7,1,notify));
    assert(integration.command(feed,7,play,notify));
    assert(motions==1 && sent.back()==1);
    assert(integration.command(feed,7,play,notify) && motions==1);
    assert(integration.tag(2,uid,7,1,notify));
    integration.update(5001,notify);
    assert(sent.back()==0);
    feed[5]=2;
    assert(integration.command(feed,7,play,notify) && motions==1 && sent.back()==0);
    assert(integration.tag(3,uid,7,6000,notify));
    feed[5]=3; feed[6]=8;
    assert(integration.command(feed,7,play,notify) && motions==1 && sent.back()==0);
    integration.connected(false);
    assert(!integration.command(feed,7,play,notify));
}
