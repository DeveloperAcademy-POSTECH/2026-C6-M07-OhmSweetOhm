#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
#define SIL_ABI_VERSION 2
#define SIL_MAX_THREADS 32
typedef struct { int pin; uint32_t duty; double frequency_hz; int enabled; int channel; } sil_pwm_channel;
typedef struct { char name[48]; uint64_t writes; int priority,core,alive; } sil_thread_stats;
typedef struct {
 uint32_t abi_version,bus_violations,task_count,writer_count,pwm_channels,checksum_errors,uart_installs,imu_reads;
 uint64_t physics_updates;
 sil_thread_stats tasks[SIL_MAX_THREADS],writers[SIL_MAX_THREADS];
 uint32_t absent_id_packets;
} sil_stats_t;
int sil_init(const char* config_json);
int sil_start(void);
void sil_stop(void);
const char* sil_last_error(void);
void sil_set_legs(const double q[8],const double qd[8]);
void sil_get_legs(double target[8],int torque[8],double gain[8],int reg85[8]);
void sil_set_imu(const double f_robot[3],const double w_robot[3]);
int sil_get_pwm(sil_pwm_channel* out,int max);
void sil_set_gpio(int pin,int level);
void sil_console_input(const uint8_t* data,int n);
void sil_ble_command(int type,int value);
int64_t sil_now_us(void);
void sil_pause(int paused);
int sil_set_scale(double scale);
void sil_stats(sil_stats_t* out);
// Diagnostic access and firmware-derived defaults; no production hooks.
int sil_servo_register(int id,int address);
uint32_t sil_active_joint_mask(void);
void sil_stand_angles(double out[8]);
#ifdef __cplusplus
}
#endif
