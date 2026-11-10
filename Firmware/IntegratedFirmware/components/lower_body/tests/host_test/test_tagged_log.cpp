#include <cassert>
#include <string>
#include "diagnostics/TaggedLog.h"
using namespace tilt::diagnostics;
std::int64_t now() { return 1234000; }

int main() {
    DiagnosticLog buffer;
    TaggedLog log(buffer, now, 1000000);
    DiagnosticLog::Line line;
    auto pop = [&] { assert(buffer.pop(line)); return std::string(line.text, line.size); };
    log.logLine(Tag::kInfo, "ready %d", 1);
    assert(pop() == "ready 1\n");
    log.logLine(Tag::kS2r, "payload");
    assert(pop() == "S2R,1,234,payload\n");
    log.logLine(Tag::kS2rHeader, "a,b");
    assert(pop() == "S2R_HEADER,1,234,a,b\n");
    log.setBootTime(1234000);
    log.logLine(Tag::kS2r, "next");
    assert(pop() == "S2R,2,0,next\n");
    for (unsigned i = 0; i < DiagnosticLog::kCapacity; ++i) log.logLine(Tag::kS2r, "fill");
    log.logLine(Tag::kS2r, "drop");
    assert(buffer.dropped() == 1);
    while (buffer.pop(line)) {}
    log.logLine(Tag::kS2r, "after");
    assert(pop() == "S2R,68,0,after\n");
}
