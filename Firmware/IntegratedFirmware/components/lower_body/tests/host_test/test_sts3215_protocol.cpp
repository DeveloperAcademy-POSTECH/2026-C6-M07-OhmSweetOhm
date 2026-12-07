#include <array>
#include <cstdio>
#include <vector>
#include <cmath>
#include "leg_actuator/Sts3215Protocol.h"

namespace p = tilt::sts3215::protocol;
int failures = 0;
#define CHECK(c) do { if (!(c)) { std::printf("FAIL %d: %s\n", __LINE__, #c); ++failures; } } while (false)
int main() {
    std::array<std::uint8_t, p::kMaxPacket> packet{};
    const std::uint8_t ids[] = {11, 12};
    const std::uint8_t vector[] = {255,255,254,6,0x82,30,2,11,12,0x42};
    CHECK(p::syncRead(ids, 2, 30, 2, packet.data()) == sizeof(vector));
    CHECK(std::memcmp(packet.data(), vector, sizeof(vector)) == 0);
    const std::uint8_t eight[] = {11,12,13,14,21,22,23,24};
    const std::uint16_t ticks[] = {0,4095,2048,1234,50,42,99,12};
    auto n = p::syncWriteGoals(eight, ticks, 8, packet.data());
    CHECK(n == 32 && packet[3] == 28 && packet[4] == 0x83 && packet[5] == 42 && packet[6] == 2);
    CHECK(packet[n - 1] == p::checksum(packet.data(), n));
    CHECK(packet[8] == 0 && packet[9] == 0 && packet[11] == 255 && packet[12] == 15);
    n = p::syncWriteTorque(eight, 8, false, packet.data());
    CHECK(n == 24 && packet[5] == 40 && packet[6] == 1 && packet[8] == 0);
    CHECK(packet[n - 1] == p::checksum(packet.data(), n));
    CHECK(p::syncWriteTorque(eight, 8, true, packet.data()) == 24 && packet[8] == 1);
    const std::uint8_t invalid[] = {11,254}, duplicate[] = {11,11};
    CHECK(!p::syncRead(invalid, 2, 56, 4, packet.data()));
    CHECK(!p::syncRead(duplicate, 2, 56, 4, packet.data()));
    CHECK(!p::syncRead(ids, 2, 255, 4, packet.data()));
    CHECK(!p::syncWriteGoals(eight, ticks, 0, packet.data()));
    std::uint16_t bad[] = {4096,0};
    CHECK(!p::syncWriteGoals(ids, bad, 2, packet.data()));
    CHECK(p::signedSpeed(0x8001) == -1 && p::signedSpeed(0x8000) == 0);
    CHECK(std::fabs(p::speedRadS(100, 0) - 7.665486f) < .0001f);
    CHECK(std::fabs(p::speedRadS(0x8064, 4) + .152891f) < .0001f);

    // Normal, out-of-order, duplicate, missing and checksum-error responses;
    // feed noise and a full echoed SYNC_READ request before the responses.
    for (int mode = 0; mode < 5; ++mode) {
        const std::uint8_t three[] = {11,12,13};
        const auto request_size = p::syncRead(three, 3, 56, 4, packet.data());
        std::uint8_t out[12]{}, status[3]{}; bool valid[3]{};
        p::StatusParser parser(three, 3, 4, out, status, valid, packet.data(), request_size);
        for (auto noise : {0,255,1,255}) parser.feed(noise);
        for (std::size_t i = 0; i < request_size; ++i) parser.feed(packet[i]);
        for (const int slot : {2,0,1,2}) {
            if (mode == 1 && slot == 1) continue; // middle ID missing, later ID survives
            std::uint8_t response[p::kMaxPacket]{}, data[] = {std::uint8_t(100 + slot),0,1,128};
            const auto size = p::instruction(three[slot], slot == 2 ? 0x24 : 0, data, 4, response);
            if (mode == 2 && slot == 1) response[size - 1] ^= 1;
            if (mode == 3 && slot == 1) response[3] = 222; // malformed length, recover next header
            if (mode == 4 && slot == 1) response[2] = 42; // unrelated ID with repaired checksum
            if (mode == 4 && slot == 1) response[size - 1] = p::checksum(response, size);
            for (std::size_t i = 0; i < size; ++i) parser.feed(response[i]);
        }
        CHECK(valid[0] && valid[2]);
        CHECK(valid[1] == (mode == 0));
        CHECK(parser.count() == (mode == 0 ? 3 : 2));
        CHECK(status[2] == 0x24 && out[8] == 102); // data retained on status != 0
        CHECK((std::uint16_t(out[10]) | (std::uint16_t(out[11]) << 8)) == 0x8001);
    }
    // Unicast READ echo is the same length and ID as a two-byte status packet.
    const std::uint8_t params[] = {56,2};
    const auto req = p::instruction(11, 2, params, 2, packet.data());
    std::uint8_t data[2]{}, status = 0; bool valid = false;
    p::StatusParser parser(ids, 1, 2, data, &status, &valid, packet.data(), req);
    for (std::size_t i = 0; i < req; ++i) parser.feed(packet[i]);
    CHECK(!valid);
    std::uint8_t response[8]{}, payload[] = {12,8};
    const auto size = p::instruction(11, 0x20, payload, 2, response);
    for (std::size_t i = 0; i < size; ++i) parser.feed(response[i]);
    CHECK(valid && status == 0x20 && data[0] == 12 && data[1] == 8);
    std::printf("Protocol tests: %d failure(s)\n", failures);
    return failures ? 1 : 0;
}
