#pragma once
#include "sil_api.h"
#include <array>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <deque>
#include <map>
#include <mutex>
#include <random>
#include <string>
#include <thread>
#include <vector>
namespace sil {
struct Shutdown {};
extern std::atomic<bool> stopping;
extern std::atomic<int> log_level;
std::int64_t now();
void sleep_until(std::int64_t);
void sleep_us(std::int64_t);
void reset_clock(double);
void pause_clock(bool);
void scale_clock(double);
std::string thread_name();
void stop_tasks();
void task_stats(sil_stats_t&);
struct Options {
 double time_scale=1,cmd_latency_ms=40,dlpf_hz=44,accel_noise_g=.0005,gyro_noise_dps=.02;
 bool uart_echo=false,imu_invert_x=false,imu_invert_z=false,ignore_reg85_write=false;
 int drop_servo_id=-1;
};
struct Servo {
 std::array<std::uint8_t,256> regs{};
 double q=0,qd=0,goal=0,target=0,velocity=0;
 std::deque<std::pair<std::int64_t,double>> delayed;
};
struct RxByte { std::int64_t available; std::uint8_t value; };
struct State {
 std::mutex mutex;
 Options options;
 std::array<Servo,8> servos;
 std::array<sil_pwm_channel,8> pwm{};
 std::array<bool,8> pwm_assigned{};
 unsigned ledc_frequency=50,ledc_resolution=14;
 std::array<int,64> gpio{};
 std::deque<std::uint8_t> console;
 bool ble_ready=false,ble_pending=false; int ble_type=0,ble_value=0;
 bool waiting_reply=false;
 bool uart_installed=false; unsigned baud=1000000;
 std::deque<RxByte> rx;
 std::string transaction_owner;
 std::int64_t tx_end=0,transaction_end=0,last_motor_update=0,last_bus_summary=0;
 std::map<std::string,std::uint64_t> writers,previous_writers;
 std::uint32_t absent_id_packets=0,bus_violations=0,checksum_errors=0,uart_installs=0,imu_reads=0;
 std::uint64_t physics_updates=0;
 bool i2c_installed=false,mpu_added=false;
 unsigned i2c_pointer=0;
 std::array<std::uint8_t,256> imu_regs{};
 std::array<double,3> force{0,0,9.80665},gyro{},filtered_force{0,0,9.80665},filtered_gyro{};
 bool filter_initialized=false;
 std::int64_t last_imu_input=0;
 std::mt19937 rng{107};
};
State& state();
void initialize_devices(const Options&);
void imu_registers_locked(State&);
void bus_audit_locked(State&,std::int64_t);
void motor_targets_locked(State&,std::int64_t);
} // namespace sil
