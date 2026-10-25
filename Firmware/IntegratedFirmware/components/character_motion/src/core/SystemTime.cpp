#include "core/SystemTime.h"
#include "esp_timer.h"

namespace SystemTime {

uint32_t millis() {
    return static_cast<uint32_t>(
        esp_timer_get_time() / 1000
    );
}

}  // namespace SystemTime
