#include "diagnostics/DiagnosticLog.h"

#include <cassert>
#include <cstring>
#include <string>
#include <thread>

using tilt::diagnostics::DiagnosticLog;

bool push(DiagnosticLog& log, std::uint32_t seq, const char* format, ...) {
    std::va_list args;
    va_start(args, format);
    const bool ok = log.push("TEST", seq, 1000, format, args);
    va_end(args);
    return ok;
}

int main() {
    DiagnosticLog log;
    DiagnosticLog::Line line;
    assert(!log.pop(line));
    assert(push(log, 1, ""));
    assert(log.pop(line));
    assert(std::string(line.text, line.size) == "TEST,1,1000\n");
    assert(push(log, 2, "%s", ""));
    assert(log.pop(line) && std::string(line.text, line.size) == "TEST,2,1000\n");
    for (std::uint32_t i = 0; i < DiagnosticLog::kCapacity; ++i)
        assert(push(log, i, "payload,%u", unsigned(i)));
    assert(!push(log, 64, "full"));
    assert(log.dropped() == 1);
    for (std::uint32_t i = 0; i < DiagnosticLog::kCapacity; ++i) {
        assert(log.pop(line));
        const auto expected = "TEST," + std::to_string(i) + ",1000,payload," + std::to_string(i) + "\n";
        assert(std::string(line.text, line.size) == expected);
    }
    // Human-facing messages and exported C++ have no metadata prefix.
    auto plain = [&](const char* format, ...) {
        std::va_list args;
        va_start(args, format);
        const bool ok = log.push("IMU", 99, 1000, format, args, false);
        va_end(args);
        return ok;
    };
    assert(plain("IMU roll=%+.2f pitch=%+.2f", 1.25, -0.5));
    assert(log.pop(line) && std::string(line.text, line.size) == "IMU roll=+1.25 pitch=-0.50\n");
    assert(plain("inline constexpr float bias[3] = {%.1ff, %.1ff, %.1ff};", 1.0, 2.0, 3.0));
    assert(log.pop(line) && std::string(line.text, line.size) == "inline constexpr float bias[3] = {1.0f, 2.0f, 3.0f};\n");
    const std::string too_long(DiagnosticLog::kLineBytes, 'x');
    assert(!push(log, 65, "%s", too_long.c_str()));
    assert(log.dropped() == 2 && !log.pop(line));
    assert(push(log, 66, "after drop"));
    assert(log.pop(line) && std::string(line.text, line.size) == "TEST,66,1000,after drop\n");

    // Stress cross-thread publication/reuse, including repeated wrap-around.
    DiagnosticLog concurrent;
    constexpr std::uint32_t count = 100000;
    std::thread producer([&] {
        for (std::uint32_t i = 0; i < count; ++i)
            while (!push(concurrent, i, "payload,%u", unsigned(i))) std::this_thread::yield();
    });
    for (std::uint32_t i = 0; i < count; ++i) {
        while (!concurrent.pop(line)) std::this_thread::yield();
        const auto expected = "TEST," + std::to_string(i) + ",1000,payload," + std::to_string(i) + "\n";
        assert(std::string(line.text, line.size) == expected);
    }
    producer.join();
    assert(!concurrent.pop(line));
    std::puts("Diagnostic log tests: ALL PASSED");
}
