#include "bridge/sil_internal.h"
#include "config/RobotConfig.h"
#include "config/ImuMountingConfig.h"
#include "leg_actuator/Sts3215Protocol.h"
#include "driver/uart.h"
#include "driver/i2c_master.h"
#include "driver/ledc.h"
#include "driver/usb_serial_jtag.h"
#include "esp_log.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <cstdio>

namespace {
constexpr double kPi=3.14159265358979323846,kGravity=9.80665;
int servo_index(int id) {for(int i=0;i<tilt::NUM_JOINTS;++i)if(tilt::SERVO_ID[i]==id)return i;return -1;}
std::uint16_t ticks_for(int joint,double q) {return std::clamp<long>(std::lround(tilt::ZERO_TICK[joint]+tilt::JOINT_SIGN[joint]*q/tilt::RAD_PER_TICK),0,4095);}
void little(std::array<std::uint8_t,256>& r,int address,std::uint16_t v) {r[address]=v&255;r[address+1]=v>>8;}
void present(sil::Servo& d,int joint) {
 little(d.regs,56,ticks_for(joint,d.q));
 const double unit=((d.regs[18]&4)?0.0146:0.732)*2*kPi/60;
 const double speed=tilt::JOINT_SIGN[joint]*d.qd;
 little(d.regs,58,std::uint16_t(std::clamp<long>(std::lround(std::fabs(speed)/unit),0,32767))|(speed<0?0x8000:0));
 d.regs[62]=74;d.regs[63]=25;d.regs[66]=std::fabs(d.q-d.goal)>.002;
 little(d.regs,67,ticks_for(joint,d.goal));little(d.regs,60,0);little(d.regs,69,0);
}
void write_registers(sil::State& s,int joint,int address,const std::uint8_t* data,std::size_t size,std::int64_t now) {
 auto& d=s.servos[joint];
 for(std::size_t i=0;i<size && address+i<256;++i) {
  if(address+i==85 && s.options.ignore_reg85_write)continue;
  d.regs[address+i]=data[i];
 }
 if(address<=42 && address+size>=44) {
  const auto ticks=std::uint16_t(d.regs[42])|(std::uint16_t(d.regs[43])<<8);
  const double goal=(double(ticks)-tilt::ZERO_TICK[joint])*tilt::JOINT_SIGN[joint]*tilt::RAD_PER_TICK;
  d.delayed.emplace_back(now+std::int64_t(s.options.cmd_latency_ms*1000),goal);
 }
}
void response(sil::State& s,int id,const std::uint8_t* data,std::size_t n,std::uint8_t error,std::int64_t& cursor) {
 const int j=servo_index(id);if(j<0||id==s.options.drop_servo_id)return;
 cursor+=s.servos[j].regs[7]*2;
 std::vector<std::uint8_t> packet{255,255,std::uint8_t(id),std::uint8_t(n+2),error};
 if(n)packet.insert(packet.end(),data,data+n);
 unsigned sum=0;for(std::size_t i=2;i<packet.size();++i)sum+=packet[i];packet.push_back(~sum);
 for(auto b:packet) {cursor+=10000000LL/s.baud;s.rx.push_back({cursor,b});}
}
void packet(sil::State& s,const std::uint8_t* p,std::size_t n,std::int64_t now) {
 if(n<6||p[0]!=255||p[1]!=255||std::size_t(p[3])+4!=n) {++s.checksum_errors;return;}
 unsigned sum=0;for(std::size_t i=2;i<n;++i)sum+=p[i];if((sum&255)!=255) {++s.checksum_errors;return;}
 const int id=p[2],instruction=p[4];const auto* params=p+5;const auto count=n-6;
 bool targets_absent = false;
 const auto addressed_servo = [&](int servo_id) {
  const int joint = servo_index(servo_id);
  if (joint >= 0 && !tilt::jointPresent(joint)) {
   targets_absent = true;
   return -1;
  }
  return joint;
 };
 const int j = addressed_servo(id);
 s.waiting_reply = ((j>=0 || targets_absent) && id!=254) || (instruction==0x82 && id==254);
 auto cursor=s.tx_end;
 if(instruction==1 && j>=0)response(s,id,nullptr,0,0,cursor);
 else if(instruction==2 && j>=0 && count==2 && int(params[0])+params[1]<=256) {
  present(s.servos[j],j);response(s,id,s.servos[j].regs.data()+params[0],params[1],0,cursor);
 } else if(instruction==3 && count>=2 && int(params[0])+count-1<=256) {
  if(id==254) {for(const int k : tilt::ACTIVE_JOINT)write_registers(s,k,params[0],params+1,count-1,now);}
  else if(j>=0) {write_registers(s,j,params[0],params+1,count-1,now);response(s,id,nullptr,0,0,cursor);}
 } else if(instruction==0x83 && id==254 && count>=2 && params[1]>0) {
  const auto width=params[1];
  if(unsigned(params[0])+width>256) {++s.checksum_errors;return;}
  if((count-2)%(width+1)) {++s.checksum_errors;return;}
  for(std::size_t k=2;k<count;k+=width+1) {int index=addressed_servo(params[k]);if(index>=0)write_registers(s,index,params[0],params+k+1,width,now);}
 } else if(instruction==0x82 && id==254 && count>=3 && int(params[0])+params[1]<=256) {
  for(std::size_t k=2;k<count;++k) {int index=addressed_servo(params[k]);if(index>=0) {present(s.servos[index],index);response(s,params[k],s.servos[index].regs.data()+params[0],params[1],0,cursor);}}
 } else if(j>=0) response(s,id,nullptr,0,0x40,cursor);
 if (targets_absent) ++s.absent_id_packets;
 s.transaction_end=std::max(cursor,s.tx_end);
}
}
namespace sil {
void bus_audit_locked(State& s,std::int64_t now) {
 if(now-s.last_bus_summary>=1000000) {
  for(const auto& [name,count]:s.writers) {ESP_LOGI("UART","UART_WRITES thread=%s delta=%llu total=%llu",name.c_str(),static_cast<unsigned long long>(count-s.previous_writers[name]),static_cast<unsigned long long>(count));s.previous_writers[name]=count;}
  s.last_bus_summary=now;
 }
}
State& state() {static auto* s=new State;return *s;}
void initialize_devices(const Options& options) {
 auto& s=state();std::lock_guard<std::mutex> lock(s.mutex);s.options=options;s.gpio.fill(1);s.imu_regs[0x75]=0x68;
 for(const int i : tilt::ACTIVE_JOINT) {
  auto& d=s.servos[i];d.regs[5]=254;d.regs[7]=0;d.regs[18]=4;d.regs[21]=32;d.regs[55]=1;d.regs[85]=50;d.regs[86]=1;
  little(d.regs,42,tilt::ZERO_TICK[i]);present(d,i);
 }
}
void motor_targets_locked(State& s,std::int64_t now) {
 const double dt=s.last_motor_update?std::max(0.0,double(now-s.last_motor_update)/1e6):.002;s.last_motor_update=now;
 for(const int joint : tilt::ACTIVE_JOINT) {
  auto& d = s.servos[joint];
  while(!d.delayed.empty() && d.delayed.front().first<=now) {d.goal=d.delayed.front().second;d.delayed.pop_front();}
  if(!d.regs[40]) {d.target=d.q;d.velocity=0;continue;}
  if(!d.regs[85]) {d.target=d.goal;d.velocity=0;continue;}
  const double a=d.regs[85]*8.79*kPi/180,delta=d.goal-d.target;
  const double desired=std::copysign(std::sqrt(2*a*std::fabs(delta)),delta);
  d.velocity+=std::clamp(desired-d.velocity,-a*dt,a*dt);
  const double step=d.velocity*dt;
  if(std::fabs(step)>=std::fabs(delta) && step*delta>=0) {d.target=d.goal;d.velocity=0;}else d.target+=step;
 }
}
void imu_registers_locked(State& s) {
 const auto m=tilt::config::defaultImuMounting();const double cr=std::cos(m.roll_rad),sr=std::sin(m.roll_rad),cp=std::cos(m.pitch_rad),sp=std::sin(m.pitch_rad);
 const double R[3][3]={{cp,sp*sr,sp*cr},{0,cr,-sr},{-sp,cp*sr,cp*cr}};
 double a[3]{},g[3]{};
 std::normal_distribution<double> normal;
 for(int i=0;i<3;++i) {
  for(int k=0;k<3;++k) {a[i]+=R[k][i]*s.filtered_force[k]/kGravity*8192;g[i]+=R[k][i]*s.filtered_gyro[k]*180/kPi*65.5;}
  a[i]+=normal(s.rng)*s.options.accel_noise_g*8192;
  g[i]+=m.gyro_bias_counts[i]+normal(s.rng)*s.options.gyro_noise_dps*65.5;
  a[i]*=m.sign[i];g[i]*=m.sign[i];
 }
 if(m.swap_xy) {std::swap(a[0],a[1]);std::swap(g[0],g[1]);}
 if(s.options.imu_invert_x) {a[0]*=-1;g[0]*=-1;}
 if(s.options.imu_invert_z) {a[2]*=-1;g[2]*=-1;}
 auto big=[&](int address,double v) {auto value=static_cast<std::uint16_t>(static_cast<std::int16_t>(std::clamp<long>(std::lround(v),-32768,32767)));s.imu_regs[address]=value>>8;s.imu_regs[address+1]=value&255;};
 for(int i=0;i<3;++i) {big(0x3b+2*i,a[i]);big(0x43+2*i,g[i]);}
}
}
esp_err_t uart_driver_install(uart_port_t port,int,int,int,void*,int) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(port!=1)return ESP_ERR_INVALID_ARG;
 if(s.uart_installed)return ESP_FAIL;s.uart_installed=true;++s.uart_installs;return ESP_OK;
}
bool uart_is_driver_installed(uart_port_t port) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);return port==1 && s.uart_installed;
}
esp_err_t uart_driver_delete(uart_port_t) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);s.uart_installed=false;s.rx.clear();s.transaction_owner.clear();return ESP_OK;}
esp_err_t uart_param_config(uart_port_t,const uart_config_t* c) {if(!c||c->baud_rate<=0)return ESP_ERR_INVALID_ARG;return uart_set_baudrate(1,c->baud_rate);}
esp_err_t uart_set_pin(uart_port_t,int,int,int,int) {return ESP_OK;}
esp_err_t uart_set_baudrate(uart_port_t,std::uint32_t rate) {if(!rate)return ESP_ERR_INVALID_ARG;auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);s.baud=rate;return ESP_OK;}
esp_err_t uart_flush_input(uart_port_t) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);
 // Flush is cancellation by the transaction's owner; another thread cannot hide a collision.
 if(s.transaction_owner==sil::thread_name() || !s.waiting_reply) {s.rx.clear();s.transaction_owner.clear();}
 return ESP_OK;
}
int uart_write_bytes(uart_port_t,const void* data,std::size_t n) {
 const auto now=sil::now();auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(!s.uart_installed)return -1;
 const auto writer=sil::thread_name();++s.writers[writer];
 if(!s.transaction_owner.empty() && s.transaction_owner!=writer && ((s.waiting_reply&&!s.rx.empty())||now<s.transaction_end)) {
  ++s.bus_violations;ESP_LOGW("UART","BUS_VIOLATION owner=%s writer=%s",s.transaction_owner.c_str(),writer.c_str());
 }
 s.transaction_owner=writer;s.tx_end=std::max(s.tx_end,now)+std::int64_t(n)*10000000/s.baud;
 const auto* bytes=static_cast<const std::uint8_t*>(data);
 if(s.options.uart_echo)for(std::size_t i=0;i<n;++i)s.rx.push_back({now+std::int64_t(i+1)*10000000/s.baud,bytes[i]});
 packet(s,bytes,n,now);
 sil::bus_audit_locked(s,now);
 return n;
}
int uart_read_bytes(uart_port_t,void* data,std::uint32_t capacity,TickType_t ticks) {
 const auto deadline=sil::now()+std::int64_t(ticks)*10000;auto& s=sil::state();
 do {
  const auto now=sil::now();
  {std::lock_guard<std::mutex> l(s.mutex);auto* out=static_cast<std::uint8_t*>(data);unsigned n=0;
   while(n<capacity&&!s.rx.empty()&&s.rx.front().available<=now) {out[n++]=s.rx.front().value;s.rx.pop_front();}
   if(s.rx.empty()&&now>=s.transaction_end)s.transaction_owner.clear();if(n)return n;}
  if(!ticks)return 0;sil::sleep_us(20);
 }while(sil::now()<deadline);return 0;
}
esp_err_t uart_wait_tx_done(uart_port_t,TickType_t ticks) {
 std::int64_t end;{auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);end=s.tx_end;}
 if(end>sil::now()+std::int64_t(ticks)*10000)return ESP_ERR_TIMEOUT;
 sil::sleep_until(end);return ESP_OK;
}
esp_err_t i2c_new_master_bus(const i2c_master_bus_config_t* c,i2c_master_bus_handle_t* out) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(!c||c->i2c_port!=0||!out)return ESP_ERR_INVALID_ARG;
 if(s.i2c_installed)return ESP_ERR_INVALID_STATE;s.i2c_installed=true;*out=reinterpret_cast<i2c_master_bus_handle_t>(&s);return ESP_OK;
}
esp_err_t i2c_master_get_bus_handle(i2c_port_num_t p,i2c_master_bus_handle_t* out) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(p!=0||!out||!s.i2c_installed)return ESP_ERR_NOT_FOUND;*out=reinterpret_cast<i2c_master_bus_handle_t>(&s);return ESP_OK;}
esp_err_t i2c_del_master_bus(i2c_master_bus_handle_t) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);s.i2c_installed=false;return ESP_OK;}
esp_err_t i2c_master_bus_add_device(i2c_master_bus_handle_t bus,const i2c_device_config_t* c,i2c_master_dev_handle_t* out) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(!bus||!c||!out||!s.i2c_installed)return ESP_ERR_INVALID_ARG;
 if(c->device_address!=0x68)return ESP_ERR_NOT_FOUND;if(s.mpu_added)return ESP_ERR_INVALID_STATE;s.mpu_added=true;*out=&s.imu_regs;return ESP_OK;
}
esp_err_t i2c_master_bus_rm_device(i2c_master_dev_handle_t) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);s.mpu_added=false;return ESP_OK;}
esp_err_t i2c_master_transmit(i2c_master_dev_handle_t device,const std::uint8_t* data,std::size_t n,int) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(!device||!data||!n||unsigned(data[0])+n-1>256)return ESP_ERR_INVALID_ARG;
 s.i2c_pointer=data[0];for(std::size_t i=1;i<n;++i)s.imu_regs[data[0]+i-1]=data[i];return ESP_OK;
}
esp_err_t i2c_master_receive(i2c_master_dev_handle_t device,std::uint8_t* data,std::size_t n,int) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(!device||!data||s.i2c_pointer+n>256)return ESP_ERR_INVALID_ARG;
 if(s.i2c_pointer==0x3b){sil::imu_registers_locked(s);++s.imu_reads;}
 std::memcpy(data,s.imu_regs.data()+s.i2c_pointer,n);s.i2c_pointer+=n;return ESP_OK;
}
esp_err_t i2c_master_transmit_receive(i2c_master_dev_handle_t device,const std::uint8_t* tx,std::size_t nt,std::uint8_t* rx,std::size_t nr,int) {
 auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(!device||!tx||nt!=1||!rx||unsigned(tx[0])+nr>256)return ESP_ERR_INVALID_ARG;
 if(tx[0]==0x3b){sil::imu_registers_locked(s);++s.imu_reads;}std::memcpy(rx,s.imu_regs.data()+tx[0],nr);return ESP_OK;
}
esp_err_t i2c_master_probe(i2c_master_bus_handle_t,std::uint16_t address,int) {return address==0x68?ESP_OK:ESP_ERR_NOT_FOUND;}
esp_err_t ledc_timer_config(const ledc_timer_config_t* c) {if(!c||c->freq_hz==0||c->duty_resolution!=14)return ESP_ERR_INVALID_ARG;auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);s.ledc_frequency=c->freq_hz;s.ledc_resolution=c->duty_resolution;return ESP_OK;}
esp_err_t ledc_channel_config(const ledc_channel_config_t* c) {
 if(!c||c->channel<0||c->channel>=8)return ESP_ERR_INVALID_ARG;auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);
 if(s.pwm_assigned[c->channel])return ESP_ERR_INVALID_STATE;s.pwm_assigned[c->channel]=true;
 s.pwm[c->channel]={c->gpio_num,c->duty,double(s.ledc_frequency),1,c->channel};return ESP_OK;
}
esp_err_t ledc_set_duty(ledc_mode_t,ledc_channel_t channel,std::uint32_t duty) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(channel<0||channel>=8||!s.pwm_assigned[channel]||duty>=16384)return ESP_ERR_INVALID_ARG;s.pwm[channel].duty=duty;return ESP_OK;}
esp_err_t ledc_update_duty(ledc_mode_t,ledc_channel_t channel) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(channel<0||channel>=8||!s.pwm_assigned[channel])return ESP_ERR_INVALID_ARG;s.pwm[channel].enabled=1;return ESP_OK;}
esp_err_t ledc_stop(ledc_mode_t,ledc_channel_t channel,std::uint32_t) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);if(channel<0||channel>=8||!s.pwm_assigned[channel])return ESP_ERR_INVALID_ARG;s.pwm[channel].enabled=0;return ESP_OK;}
esp_err_t gpio_config(const gpio_config_t* c) {return c?ESP_OK:ESP_ERR_INVALID_ARG;}
int gpio_get_level(gpio_num_t pin) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);return pin>=0&&pin<64?s.gpio[pin]:0;}
esp_err_t gpio_set_level(gpio_num_t pin,int level) {if(pin<0||pin>=64)return ESP_ERR_INVALID_ARG;auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);s.gpio[pin]=level!=0;return ESP_OK;}
esp_err_t usb_serial_jtag_driver_install(const usb_serial_jtag_driver_config_t*) {return ESP_OK;}
int usb_serial_jtag_read_bytes(void* data,std::size_t max,TickType_t) {auto& s=sil::state();std::lock_guard<std::mutex> l(s.mutex);auto* p=static_cast<std::uint8_t*>(data);std::size_t n=0;while(n<max&&!s.console.empty()){p[n++]=s.console.front();s.console.pop_front();}return n;}
int usb_serial_jtag_write_bytes(const void* data,std::size_t n,TickType_t) {return std::fwrite(data,1,n,stdout);}
