#include "bridge/sil_api.h"
#include "driver/uart.h"
#include "driver/i2c_master.h"
#include "driver/ledc.h"
#include "PhoneAttachmentSensor.h"
#include "freertos/task.h"
#include "leg_actuator/Sts3215Bus.h"
#include "leg_actuator/Sts3215Protocol.h"
#include "config/tilt_config.h"
#include "config/ImuMountingConfig.h"
#include "imu/ImuProcessor.h"
#include <cassert>
#include <array>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <thread>
#include <chrono>
int main() {
 assert(sil_init("{\"time_scale\":1,\"dlpf_hz\":0,\"accel_noise_g\":0,\"gyro_noise_dps\":0}")==ESP_OK);
 tilt::sts3215::Sts3215Bus bus,borrower;assert(bus.initialize()==ESP_OK);assert(borrower.initialize()==ESP_OK);
 assert(uart_is_driver_installed(1) && !uart_is_driver_installed(0));
 assert(uart_driver_install(1,512,512,0,nullptr,0)==ESP_FAIL); // Actual ESP-IDF duplicate-install result.
 assert(borrower.deinitialize()==ESP_OK); // Must not delete the owner's installed driver.
 for(int i=0;i<3;++i) {assert(borrower.initialize()==ESP_OK);assert(borrower.deinitialize()==ESP_OK);assert(uart_is_driver_installed(1));}
 for(auto id:tilt::ACTIVE_SERVO_ID)assert(bus.ping(id)==ESP_OK);
 double q[8]{},qd[8]{};for(int j=0;j<8;++j){q[j]=.01*(j+1);qd[j]=(j%2?-.1:.1);}sil_set_legs(q,qd);
 for(const int j : tilt::ACTIVE_JOINT) {std::uint16_t raw;assert(bus.readPosition(tilt::SERVO_ID[j],raw)==ESP_OK);
  const auto expected=std::lround(tilt::ZERO_TICK[j]+tilt::JOINT_SIGN[j]*q[j]/tilt::RAD_PER_TICK);assert(raw==expected);}
 std::uint8_t out[32],status[8];esp_err_t errors[8];
 assert(bus.syncRead(tilt::ACTIVE_SERVO_ID.data(),tilt::NUM_ACTIVE_JOINTS,56,4,out,errors,status,10000)==ESP_OK);
 for(int i=0;i<tilt::NUM_ACTIVE_JOINTS;++i) assert(errors[i]==ESP_OK && status[i]==0);
 constexpr int motor = tilt::ACTIVE_JOINT[0];
 constexpr auto motor_id = tilt::SERVO_ID[motor];
 std::uint8_t reg=0;assert(bus.readRegister(motor_id,85,&reg,1)==ESP_OK && reg==50);
 std::uint8_t zero=0;assert(bus.writeRegister(motor_id,85,&zero,1)==ESP_OK);
 assert(sil_servo_register(motor_id,85)==0 && sil_servo_register(motor_id,55)==1);
 // Pausing and changing scale keep the single clock continuous.
 sil_pause(1);auto before=sil_now_us();std::this_thread::sleep_for(std::chrono::milliseconds(10));assert(sil_now_us()==before);
 assert(sil_set_scale(.5)==ESP_OK);assert(sil_now_us()==before);sil_pause(0);
 std::this_thread::sleep_for(std::chrono::milliseconds(20));auto elapsed=sil_now_us()-before;assert(elapsed>=7000 && elapsed<30000);sil_set_scale(1);
 const auto sensor_bus=tilt::create_sensor_i2c_bus(); assert(sensor_bus);
 i2c_master_bus_config_t config; i2c_master_bus_handle_t duplicate=nullptr;
 assert(i2c_new_master_bus(&config,&duplicate)==ESP_ERR_INVALID_STATE);
 // Corrupt WHO_AM_I in the emulator, then verify failed IMU init leaves the
 // shared bus usable and releases its device registration for the next try.
 i2c_device_config_t mpu{}; mpu.device_address=0x68;
 i2c_master_dev_handle_t fixture=nullptr;
 assert(i2c_master_bus_add_device(sensor_bus,&mpu,&fixture)==ESP_OK);
 const std::uint8_t bad_id[]={0x75,0};
 assert(i2c_master_transmit(fixture,bad_id,sizeof(bad_id),20)==ESP_OK);
 assert(i2c_master_bus_rm_device(fixture)==ESP_OK);
 assert(!tilt::imu_init(sensor_bus));
 assert(i2c_master_get_bus_handle(0,&duplicate)==ESP_OK && duplicate==sensor_bus);
 assert(i2c_master_bus_add_device(sensor_bus,&mpu,&fixture)==ESP_OK);
 const std::uint8_t good_id[]={0x75,0x68};
 assert(i2c_master_transmit(fixture,good_id,sizeof(good_id),20)==ESP_OK);
 assert(i2c_master_bus_rm_device(fixture)==ESP_OK);
 assert(tilt::imu_init(sensor_bus));
 auto mounting=tilt::config::defaultImuMounting();tilt::imu::ImuProcessor processor(mounting);
 const double r=.12,p=-.08;
 double force[3]={-9.80665*std::sin(p),9.80665*std::sin(r)*std::cos(p),9.80665*std::cos(r)*std::cos(p)},gyro[3]={.02,-.03,.04};
 sil_set_imu(force,gyro);tilt::ImuRaw raw{};assert(tilt::imu_read_raw(raw));processor.process(raw,.01f);
 const auto imu=processor.sample();assert(imu.valid && std::fabs(imu.roll_rad-r)<.002 && std::fabs(imu.pitch_rad-p)<.002);
 for(int i=0;i<3;++i)assert(std::fabs(imu.gyro_rad_s[i]-gyro[i])<.001);
 ledc_timer_config_t timer;assert(ledc_timer_config(&timer)==ESP_OK);
 for(int i=0;i<8;++i){ledc_channel_config_t c;c.channel=i;c.gpio_num=i+3;assert(ledc_channel_config(&c)==ESP_OK);}
 ledc_channel_config_t ninth;ninth.channel=8;assert(ledc_channel_config(&ninth)==ESP_ERR_INVALID_ARG);
 assert(ledc_set_duty(0,0,1234)==ESP_OK);assert(ledc_update_duty(0,0)==ESP_OK);sil_pwm_channel pwm[8];assert(sil_get_pwm(pwm,8)==8 && pwm[0].duty==1234);
 assert(ledc_stop(0,0,0)==ESP_OK);sil_get_pwm(pwm,8);assert(!pwm[0].enabled);assert(ledc_update_duty(0,0)==ESP_OK);sil_get_pwm(pwm,8);assert(pwm[0].enabled);
 sil_stats_t stats{};sil_stats(&stats);assert(stats.pwm_channels==8 && stats.bus_violations==0 && stats.uart_installs==1);
 PhoneAttachmentSensor phone;assert(phone.begin() && !phone.isAttached());
 sil_set_gpio(3,0);phone.update();std::this_thread::sleep_for(std::chrono::milliseconds(110));phone.update();assert(phone.isAttached());
 sil_set_gpio(3,1);phone.update();std::this_thread::sleep_for(std::chrono::milliseconds(110));phone.update();assert(!phone.isAttached());
 // The motor model exposes transport latency, register-85 limiting and soft P.
 assert(bus.setTorque(motor_id,true)==ESP_OK);
 auto ticks=static_cast<std::uint16_t>(std::lround(tilt::ZERO_TICK[motor]+tilt::JOINT_SIGN[motor]*.2/tilt::RAD_PER_TICK));
 assert(bus.writePosition(motor_id,ticks)==ESP_OK);
 double target[8],gain[8];int torque[8],limits[8];sil_get_legs(target,torque,gain,limits);
 assert(std::fabs(target[motor]-.2)>.1);std::this_thread::sleep_for(std::chrono::milliseconds(50));
 sil_get_legs(target,torque,gain,limits);assert(std::fabs(target[motor]-.2)<.002 && torque[motor] && limits[motor]==0);
 std::uint8_t low_p=2;assert(bus.writeRegister(motor_id,21,&low_p,1)==ESP_OK);sil_get_legs(target,torque,gain,limits);assert(gain[motor]==.0625);
 std::uint8_t cap=1;assert(bus.writeRegister(motor_id,85,&cap,1)==ESP_OK);
 ticks=static_cast<std::uint16_t>(std::lround(tilt::ZERO_TICK[motor]+tilt::JOINT_SIGN[motor]*.5/tilt::RAD_PER_TICK));
 assert(bus.writePosition(motor_id,ticks)==ESP_OK);std::this_thread::sleep_for(std::chrono::milliseconds(50));
 sil_get_legs(target,torque,gain,limits);assert(target[motor]>.19 && target[motor]<.25 && limits[motor]==1);
 assert(bus.setTorque(motor_id,false)==ESP_OK);sil_get_legs(target,torque,gain,limits);assert(!torque[motor] && std::fabs(target[motor]-q[motor])<1e-8);
 // Deliberate overlapping request: detector must catch a second thread.
  // An absent servo times out. A broadcast listing both absent IDs counts once.
 if (tilt::HIP_ROLL_FIXED) {
  constexpr std::uint8_t absent[] = {11,21};
  sil_stats(&stats); assert(stats.absent_id_packets==0);
  assert(bus.ping(absent[0])==ESP_ERR_TIMEOUT);
  assert(bus.syncRead(absent,2,56,4,out,errors,status,10000)==ESP_ERR_TIMEOUT);
  assert(errors[0]==ESP_ERR_TIMEOUT && errors[1]==ESP_ERR_TIMEOUT);
  const std::uint16_t goals[] = {2000,2000};
  assert(bus.syncWriteGoalPositions(absent,goals,2)==ESP_OK);
  assert(sil_servo_register(absent[0],42)==-1 && sil_servo_register(absent[1],42)==-1);
  sil_stats(&stats); assert(stats.absent_id_packets==3);
 }
 std::uint8_t ping[6];tilt::sts3215::protocol::instruction(motor_id,1,nullptr,0,ping);uart_flush_input(1);uart_write_bytes(1,ping,6);
 std::thread other([&]{uart_write_bytes(1,ping,6);});other.join();sil_stats(&stats);assert(stats.bus_violations==1);
 sil_stop();std::puts("Device tests: packet roundtrip, ownership, clocks, MPU inverse, LEDC capacity/resume passed");
}
