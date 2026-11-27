#include "sil_internal.h"
#include "config/RobotConfig.h"
#include "locomotion/RockingStepper.h"
#include "driver/gpio.h"
#include "esp_log.h"
#include "freertos/task.h"
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <regex>
#include <stdexcept>
#include <set>
extern "C" void app_main();
namespace {
std::atomic<bool> initialized{false},started{false};std::string error;
std::map<std::string,double> parse(const char* json) {
 std::string s=json?json:"{}";if(s.empty()||s.front()!='{'||s.back()!='}')throw std::invalid_argument("expected flat JSON object");
 static const std::regex item(R"json(\s*"([A-Za-z_][A-Za-z_0-9]*)"\s*:\s*(true|false|-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)\s*)json");
 std::map<std::string,double> result;std::size_t at=1;
 if(s.substr(1,s.size()-2).find_first_not_of(" \t\r\n")==std::string::npos)return result;
 while(at<s.size()-1) {std::smatch m;auto tail=s.substr(at);if(!std::regex_search(tail,m,item,std::regex_constants::match_continuous))throw std::invalid_argument("invalid config JSON");
 auto key=m[1].str(),value=m[2].str();if(result.count(key))throw std::invalid_argument("duplicate config key");
 result[key]=value=="true"?1:value=="false"?0:std::stod(value);at+=m.length();
 if(at==s.size()-1)break;if(s[at++]!=','||at>=s.size()-1)throw std::invalid_argument("invalid config separator");}
 return result;
}
}
extern "C" {
int sil_init(const char* json) {
 if(initialized||started){error="one firmware instance per process; start a fresh process to reboot";return ESP_ERR_INVALID_STATE;}
 try {
  auto values=parse(json);sil::Options options;
  const std::set<std::string> keys={"time_scale","cmd_latency_ms","dlpf_hz","accel_noise_g","gyro_noise_dps","uart_echo","imu_invert_x","imu_invert_z","ignore_reg85_write","drop_servo_id","log_level"};
  for(const auto& [key,value]:values)if(!keys.count(key)||!std::isfinite(value))throw std::invalid_argument("unknown/nonfinite option: "+key);
  auto set=[&](const char* key,auto& field){auto i=values.find(key);if(i!=values.end())field=i->second;};
  set("time_scale",options.time_scale);set("cmd_latency_ms",options.cmd_latency_ms);set("dlpf_hz",options.dlpf_hz);
  set("accel_noise_g",options.accel_noise_g);set("gyro_noise_dps",options.gyro_noise_dps);set("uart_echo",options.uart_echo);
  set("imu_invert_x",options.imu_invert_x);set("imu_invert_z",options.imu_invert_z);set("ignore_reg85_write",options.ignore_reg85_write);set("drop_servo_id",options.drop_servo_id);
  if(options.time_scale<.01||options.time_scale>4||options.cmd_latency_ms<0||options.dlpf_hz<0||options.accel_noise_g<0||options.gyro_noise_dps<0)throw std::invalid_argument("config range error");
  if(values.count("log_level"))sil::log_level=int(values["log_level"]);
  sil::stopping=false;sil::reset_clock(options.time_scale);sil::initialize_devices(options);initialized=true;error.clear();return ESP_OK;
 }catch(const std::exception& e){error=e.what();return ESP_ERR_INVALID_ARG;}
}
int sil_start() {
 if(!initialized||started.exchange(true)){error="initialize once before starting";return ESP_ERR_INVALID_STATE;}
 return xTaskCreatePinnedToCore([](void*){app_main();},"app_main",8192,nullptr,1,nullptr,0)==pdPASS?ESP_OK:ESP_FAIL;
}
void sil_stop() {sil::stop_tasks();}
const char* sil_last_error() {return error.c_str();}
void sil_set_legs(const double q[8],const double qd[8]) {
 if(!q||!qd)return;for(int i=0;i<8;++i)if(!std::isfinite(q[i])||!std::isfinite(qd[i]))return;
 auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);
 for(const int i : tilt::ACTIVE_JOINT){s.servos[i].q=q[i];s.servos[i].qd=qd[i];}++s.physics_updates;
}
void sil_get_legs(double target[8],int torque[8],double gain[8],int reg85[8]) {
 if(!target||!torque||!gain||!reg85)return;const auto now=sil::now();auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);sil::motor_targets_locked(s,now);
 for(int i=0;i<tilt::NUM_JOINTS;++i) {
  if(!tilt::jointPresent(i)) {target[i]=tilt::ABSENT_JOINT_RAD;torque[i]=0;gain[i]=0;reg85[i]=0;continue;}
  const auto& d=s.servos[i];target[i]=d.target;torque[i]=d.regs[40]!=0;gain[i]=d.regs[21]/32.0;reg85[i]=d.regs[85];}
}
void sil_set_imu(const double force[3],const double gyro[3]) {
 if(!force||!gyro)return;for(int i=0;i<3;++i)if(!std::isfinite(force[i])||!std::isfinite(gyro[i]))return;
 const auto now=sil::now();auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);
 const double dt=s.last_imu_input?std::max(0.0,double(now-s.last_imu_input)/1e6):.002;
 const double alpha=!s.filter_initialized||s.options.dlpf_hz==0?1:1-std::exp(-2*3.141592653589793*s.options.dlpf_hz*dt);
 for(int i=0;i<3;++i) {s.force[i]=force[i];s.gyro[i]=gyro[i];s.filtered_force[i]+=alpha*(force[i]-s.filtered_force[i]);s.filtered_gyro[i]+=alpha*(gyro[i]-s.filtered_gyro[i]);}
 s.filter_initialized=true;s.last_imu_input=now;
}
int sil_get_pwm(sil_pwm_channel* out,int max) {
 if(!out||max<0)return 0;auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);int n=0;
 for(int i=0;i<8&&n<max;++i)if(s.pwm_assigned[i])out[n++]=s.pwm[i];return n;
}
void sil_set_gpio(int pin,int level){gpio_set_level(pin,level);}
void sil_console_input(const std::uint8_t* data,int n) {if(!data||n<=0)return;auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);for(int i=0;i<n&&s.console.size()<4096;++i)s.console.push_back(data[i]);}
void sil_ble_command(int type,int value) {
 if((type!=0&&type!=1)||value<0||value>255)return;auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);if(!s.ble_ready)return;s.ble_type=type;s.ble_value=value;s.ble_pending=true;
}
std::int64_t sil_now_us(){return sil::now();}
void sil_pause(int paused){sil::pause_clock(paused!=0);}
int sil_set_scale(double scale){if(!std::isfinite(scale)||scale<.01||scale>4)return ESP_ERR_INVALID_ARG;sil::scale_clock(scale);return ESP_OK;}
void sil_stats(sil_stats_t* out) {
 if(!out)return;*out={};out->abi_version=SIL_ABI_VERSION;sil::task_stats(*out);
 auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);
 sil::bus_audit_locked(s,sil::now());
 out->absent_id_packets=s.absent_id_packets;
 out->bus_violations=s.bus_violations;out->checksum_errors=s.checksum_errors;out->uart_installs=s.uart_installs;out->imu_reads=s.imu_reads;out->physics_updates=s.physics_updates;
 for(bool assigned:s.pwm_assigned)out->pwm_channels+=assigned;
 for(const auto& [name,count]:s.writers) {if(out->writer_count==SIL_MAX_THREADS)break;auto& w=out->writers[out->writer_count++];std::snprintf(w.name,sizeof(w.name),"%s",name.c_str());w.writes=count;}
}
int sil_servo_register(int id,int address) {auto& s=sil::state();std::lock_guard<std::mutex> lock(s.mutex);if(address<0||address>255)return -1;for(const int i : tilt::ACTIVE_JOINT)if(tilt::SERVO_ID[i]==id)return s.servos[i].regs[address];return -1;}
std::uint32_t sil_active_joint_mask() {
 std::uint32_t mask=0;
 for(const int joint : tilt::ACTIVE_JOINT) mask |= 1u << joint;
 return mask;
}
void sil_stand_angles(double out[8]) {if(!out)return;auto stand=tilt::locomotion::standPose();for(int i=0;i<8;++i)out[i]=stand[i];}
}
