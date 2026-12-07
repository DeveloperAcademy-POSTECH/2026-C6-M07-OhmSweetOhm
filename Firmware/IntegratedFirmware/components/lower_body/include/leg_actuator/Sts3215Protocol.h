#pragma once

// Pure wire codec: no UART, RTOS, allocation or hardware dependencies.
#include <array>
#include <cstddef>
#include <cstdint>
#include <cstring>

namespace tilt::sts3215::protocol {
constexpr std::size_t kMaxParameters = 253;
constexpr std::size_t kMaxPacket = kMaxParameters + 6;

inline std::uint8_t checksum(const std::uint8_t* data, std::size_t size) {
    unsigned sum = 0;
    for (std::size_t i = 2; i + 1 < size; ++i) sum += data[i];
    return static_cast<std::uint8_t>(~sum);
}
inline std::size_t instruction(std::uint8_t id, std::uint8_t op,
    const std::uint8_t* params, std::size_t n, std::uint8_t* packet) {
    if (!packet || id > 0xFE || n > kMaxParameters || (n && !params)) return 0;
    packet[0] = packet[1] = 0xFF; packet[2] = id;
    packet[3] = static_cast<std::uint8_t>(n + 2); packet[4] = op;
    if (n) std::memcpy(packet + 5, params, n);
    packet[n + 5] = checksum(packet, n + 6);
    return n + 6;
}
inline bool validIds(const std::uint8_t* ids, std::size_t n) {
    if (!ids || !n) return false;
    for (std::size_t i = 0; i < n; ++i) {
        if (ids[i] >= 0xFE) return false;
        for (std::size_t j = 0; j < i; ++j) if (ids[j] == ids[i]) return false;
    }
    return true;
}
inline std::size_t syncRead(const std::uint8_t* ids, std::size_t n,
    std::uint8_t address, std::uint8_t length, std::uint8_t* packet) {
    if (n > 251 || !validIds(ids, n) || !length || length > 253 ||
        unsigned(address) + length > 256) return 0;
    std::array<std::uint8_t, kMaxParameters> p{};
    p[0] = address; p[1] = length; std::memcpy(p.data() + 2, ids, n);
    return instruction(0xFE, 0x82, p.data(), n + 2, packet);
}
inline std::size_t syncWriteGoals(const std::uint8_t* ids, const std::uint16_t* ticks,
    std::size_t n, std::uint8_t* packet) {
    if (!ticks || n > 83 || !validIds(ids, n)) return 0;
    std::array<std::uint8_t, kMaxParameters> p{};
    p[0] = 42; p[1] = 2;
    for (std::size_t i = 0; i < n; ++i) {
        if (ticks[i] > 4095) return 0;
        p[2 + i * 3] = ids[i]; p[3 + i * 3] = ticks[i] & 255;
        p[4 + i * 3] = ticks[i] >> 8;
    }
    return instruction(0xFE, 0x83, p.data(), 2 + 3 * n, packet);
}
inline std::size_t syncWriteTorque(const std::uint8_t* ids, std::size_t n,
    bool enabled, std::uint8_t* packet) {
    if (n > 125 || !validIds(ids, n)) return 0;
    std::array<std::uint8_t, kMaxParameters> p{};
    p[0] = 40; p[1] = 1;
    for (std::size_t i = 0; i < n; ++i) { p[2 + i * 2] = ids[i]; p[3 + i * 2] = enabled; }
    return instruction(0xFE, 0x83, p.data(), 2 + 2 * n, packet);
}
inline int signedSpeed(std::uint16_t raw) {
    return (raw & 0x8000) ? -int(raw & 0x7FFF) : int(raw);
}
// Phase bit 2: 0 = 0.732 RPM/unit, 1 = 0.0146 RPM/unit.
inline float speedRadS(std::uint16_t raw, std::uint8_t phase) {
    return signedSpeed(raw) * ((phase & 4) ? 0.0146f : 0.732f) * 0.10471975512f;
}

// Feed bytes in arbitrary chunks. Request echo, noise, unexpected/duplicate IDs
// and corrupt packets never populate an output slot. Missing slots stay invalid;
// later IDs may still succeed. Nonzero servo status does not invalidate data.
class StatusParser {
public:
    StatusParser(const std::uint8_t* ids, std::size_t n, std::size_t length,
        std::uint8_t* out, std::uint8_t* status, bool* valid,
        const std::uint8_t* request, std::size_t request_size)
        : ids_(ids), n_(n), length_(length), out_(out), status_(status), valid_(valid),
          request_(request), request_size_(request_size) {
        for (std::size_t i = 0; i < n_; ++i) { valid_[i] = false; status_[i] = 0; }
    }
    void feed(std::uint8_t byte) {
        if (size_ == buffer_.size()) discard(1);
        buffer_[size_++] = byte;
        while (size_ >= 4) {
            if (buffer_[0] != 255 || buffer_[1] != 255) { discard(1); continue; }
            const auto packet_size = std::size_t(buffer_[3]) + 4;
            const bool could_echo = request_ && buffer_[2] == request_[2] &&
                buffer_[3] == request_[3];
            if (buffer_[3] < 2 || (packet_size != length_ + 6 && !could_echo)) {
                discard(1); continue;
            }
            if (size_ < packet_size) return;
            if (buffer_[packet_size - 1] != checksum(buffer_.data(), packet_size)) {
                discard(1); continue;
            }
            if (could_echo && packet_size == request_size_ &&
                std::memcmp(buffer_.data(), request_, packet_size) == 0) {
                discard(packet_size); continue;
            }
            if (packet_size == length_ + 6) {
                for (std::size_t i = 0; i < n_; ++i) {
                    if (buffer_[2] != ids_[i] || valid_[i]) continue;
                    if (length_) std::memcpy(out_ + i * length_, buffer_.data() + 5, length_);
                    status_[i] = buffer_[4]; valid_[i] = true; ++count_; break;
                }
            }
            discard(packet_size);
        }
    }
    std::size_t count() const { return count_; }
private:
    void discard(std::size_t n) {
        size_ -= n; std::memmove(buffer_.data(), buffer_.data() + n, size_);
    }
    const std::uint8_t* ids_;
    std::size_t n_, length_;
    std::uint8_t *out_, *status_;
    bool* valid_;
    const std::uint8_t* request_;
    std::size_t request_size_, size_ = 0, count_ = 0;
    std::array<std::uint8_t, kMaxPacket> buffer_{};
};
}  // namespace tilt::sts3215::protocol
