#include "bridge/sil_internal.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "esp_rom_sys.h"
#include "esp_random.h"
#include "freertos/task.h"
#include "freertos/queue.h"
#include "freertos/semphr.h"
#include <algorithm>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <functional>
#include <memory>

struct SilTask {
 std::thread thread; std::string name; int priority,core; std::atomic<bool> alive{true},deleted{false};
 std::mutex mutex; std::uint32_t notifications=0;
};
struct SilQueue { std::mutex mutex; std::deque<std::vector<unsigned char>> items; unsigned capacity,size; };
struct SilSemaphore { std::mutex mutex; unsigned count,max; };
struct SilTimer { esp_timer_create_args_t args; std::atomic<bool> active{false}; std::atomic<std::uint64_t> generation{0}; std::mutex mutex; };
namespace {
std::mutex clock_mutex,task_mutex,log_mutex;
std::vector<std::unique_ptr<SilTask>> tasks;
thread_local SilTask* current_task=nullptr;
using Clock=std::chrono::steady_clock;
auto anchor=Clock::now(); double epoch_us=0,scale=1; bool paused=false;
std::int64_t now_locked() { return static_cast<std::int64_t>(epoch_us+(paused?0:std::chrono::duration<double,std::micro>(Clock::now()-anchor).count()*scale)); }
void cancellation() { if(sil::stopping.load() || (current_task && current_task->deleted.load())) throw sil::Shutdown{}; }
template<class Predicate> bool wait_ticks(TickType_t ticks,Predicate predicate) {
 const auto deadline=sil::now()+static_cast<std::int64_t>(ticks)*10000;
 do { cancellation(); if(predicate()) return true; if(!ticks) return false;
      sil::sleep_us(100); } while(ticks==portMAX_DELAY || sil::now()<deadline);
 return predicate();
}
}
namespace sil {
std::atomic<bool> stopping{false}; std::atomic<int> log_level{2};
std::int64_t now() { std::lock_guard<std::mutex> lock(clock_mutex); return now_locked(); }
void reset_clock(double value) { std::lock_guard<std::mutex> lock(clock_mutex); anchor=Clock::now();epoch_us=0;scale=value;paused=false; }
void pause_clock(bool value) { std::lock_guard<std::mutex> lock(clock_mutex); epoch_us=now_locked();anchor=Clock::now();paused=value; }
void scale_clock(double value) { std::lock_guard<std::mutex> lock(clock_mutex); epoch_us=now_locked();anchor=Clock::now();scale=value; }
void sleep_until(std::int64_t target) {
 while(true) {
  cancellation(); double remaining,rate;
  { std::lock_guard<std::mutex> lock(clock_mutex); remaining=target-now_locked();rate=scale; }
  if(remaining<=0) return;
  std::this_thread::sleep_for(std::chrono::duration<double,std::micro>(std::min(remaining/rate,2000.0)));
 }
}
void sleep_us(std::int64_t us) { sleep_until(now()+std::max<std::int64_t>(0,us)); }
std::string thread_name() { if(current_task)return current_task->name;return "host-"+std::to_string(std::hash<std::thread::id>{}(std::this_thread::get_id())); }
void stop_tasks() {
 stopping=true;
 std::vector<SilTask*> join;
 {std::lock_guard<std::mutex> lock(task_mutex);for(auto& t:tasks) join.push_back(t.get());}
 for(auto* t:join) if(t->thread.joinable() && t->thread.get_id()!=std::this_thread::get_id()) t->thread.join();
}
void task_stats(sil_stats_t& out) {
 std::lock_guard<std::mutex> lock(task_mutex);
 for(const auto& t:tasks) {
  if(out.task_count==SIL_MAX_THREADS) break;
  auto& d=out.tasks[out.task_count++];std::snprintf(d.name,sizeof(d.name),"%s",t->name.c_str());
  d.priority=t->priority;d.core=t->core;d.alive=t->alive;
 }
}
}
std::int64_t esp_timer_get_time() { return sil::now(); }
void esp_rom_delay_us(std::uint32_t us) { sil::sleep_us(us); }
std::uint32_t esp_random() { static std::atomic<std::uint32_t> seed{107};return seed.fetch_add(2654435761U); }
const char* esp_err_to_name(esp_err_t e) {
 switch(e) { case ESP_OK:return "ESP_OK";case ESP_FAIL:return "ESP_FAIL";case ESP_ERR_NO_MEM:return "ESP_ERR_NO_MEM";
 case ESP_ERR_INVALID_ARG:return "ESP_ERR_INVALID_ARG";case ESP_ERR_INVALID_STATE:return "ESP_ERR_INVALID_STATE";
 case ESP_ERR_INVALID_RESPONSE:return "ESP_ERR_INVALID_RESPONSE";case ESP_ERR_TIMEOUT:return "ESP_ERR_TIMEOUT";
 case ESP_ERR_NOT_FOUND:return "ESP_ERR_NOT_FOUND";default:return "ESP_ERR_OTHER"; }
}
void sil_log(int level,const char* tag,const char* format,...) {
 if(level>sil::log_level.load()) return;
 char message[2048];va_list args;va_start(args,format);std::vsnprintf(message,sizeof(message),format,args);va_end(args);
 const auto t=sil::now();std::lock_guard<std::mutex> lock(log_mutex);
 std::printf("[t=%.6fs][%s] %s%s\n",t/1e6,tag,level==0?"ERROR ":level==1?"WARN ":"",message);std::fflush(stdout);
}
BaseType_t xTaskCreatePinnedToCore(TaskFunction_t fn,const char* name,std::uint32_t,void* arg,UBaseType_t priority,TaskHandle_t* result,BaseType_t core) {
 std::lock_guard<std::mutex> lock(task_mutex);if(sil::stopping) return pdFAIL;
 auto task=std::make_unique<SilTask>();task->name=name?name:"task";task->priority=priority;task->core=core;
 auto* ptr=task.get();if(result)*result=ptr;
 ptr->thread=std::thread([ptr,fn,arg] { current_task=ptr;try {fn(arg);}catch(const sil::Shutdown&) {} catch(const std::exception& e) {sil_log(0,"TASK","%s: %s",ptr->name.c_str(),e.what());sil::stopping=true;} ptr->alive=false; });
 tasks.push_back(std::move(task));return pdPASS;
}
BaseType_t xTaskCreate(TaskFunction_t f,const char* n,std::uint32_t s,void* a,UBaseType_t p,TaskHandle_t* h) { return xTaskCreatePinnedToCore(f,n,s,a,p,h,-1); }
void vTaskDelay(TickType_t ticks) { if(ticks) sil::sleep_us(static_cast<std::int64_t>(ticks)*10000);else {cancellation();std::this_thread::yield();} }
void vTaskDelayUntil(TickType_t* wake,TickType_t increment) {
 if(!wake || !increment) return;
 const auto next=*wake+increment;const auto distance=static_cast<std::int32_t>(next-xTaskGetTickCount());*wake=next;
 if(distance>0) sil::sleep_until(sil::now()+static_cast<std::int64_t>(distance)*10000-(sil::now()%10000));else cancellation();
}
TickType_t xTaskGetTickCount() { return sil::now()/10000; }
void vTaskDelete(TaskHandle_t task) { if(!task || task==current_task) throw sil::Shutdown{};task->deleted=true; }
TaskHandle_t xTaskGetCurrentTaskHandle() { return current_task; }
const char* pcTaskGetName(TaskHandle_t task) { return task?task->name.c_str():current_task?current_task->name.c_str():"host"; }
void xTaskNotifyGive(TaskHandle_t task) { if(task){std::lock_guard<std::mutex> l(task->mutex);++task->notifications;} }
std::uint32_t ulTaskNotifyTake(BaseType_t clear,TickType_t ticks) {
 if(!current_task) return 0;std::uint32_t result=0;
 wait_ticks(ticks,[&] {std::lock_guard<std::mutex> l(current_task->mutex);result=current_task->notifications;
  if(result) {if(clear) current_task->notifications=0;else --current_task->notifications;}return result!=0;});return result;
}
QueueHandle_t xQueueCreate(UBaseType_t count,UBaseType_t size) { if(!count||!size)return nullptr;auto* q=new SilQueue;q->capacity=count;q->size=size;return q; }
BaseType_t xQueueSend(QueueHandle_t q,const void* data,TickType_t ticks) {
 if(!q||!data)return pdFALSE;return wait_ticks(ticks,[&] {std::lock_guard<std::mutex> l(q->mutex);if(q->items.size()==q->capacity)return false;
 q->items.emplace_back(q->size);std::memcpy(q->items.back().data(),data,q->size);return true;});
}
BaseType_t xQueueReceive(QueueHandle_t q,void* data,TickType_t ticks) {
 if(!q||!data)return pdFALSE;return wait_ticks(ticks,[&] {std::lock_guard<std::mutex> l(q->mutex);if(q->items.empty())return false;
 std::memcpy(data,q->items.front().data(),q->size);q->items.pop_front();return true;});
}
BaseType_t xQueueOverwrite(QueueHandle_t q,const void* data) {
 if(!q||q->capacity!=1||!data)return pdFALSE;std::lock_guard<std::mutex> l(q->mutex);q->items.clear();q->items.emplace_back(q->size);std::memcpy(q->items.back().data(),data,q->size);return pdTRUE;
}
BaseType_t xQueueReset(QueueHandle_t q) { if(!q)return pdFALSE;std::lock_guard<std::mutex> l(q->mutex);q->items.clear();return pdTRUE; }
void vQueueDelete(QueueHandle_t q) {delete q;}
UBaseType_t uxQueueMessagesWaiting(QueueHandle_t q) {if(!q)return 0;std::lock_guard<std::mutex> l(q->mutex);return q->items.size();}
SemaphoreHandle_t xSemaphoreCreateMutex() {return xSemaphoreCreateCounting(1,1);}
SemaphoreHandle_t xSemaphoreCreateBinary() {return xSemaphoreCreateCounting(1,0);}
SemaphoreHandle_t xSemaphoreCreateCounting(UBaseType_t max,UBaseType_t count) {if(!max||count>max)return nullptr;auto* s=new SilSemaphore;s->max=max;s->count=count;return s;}
BaseType_t xSemaphoreTake(SemaphoreHandle_t s,TickType_t ticks) {if(!s)return pdFALSE;return wait_ticks(ticks,[&] {std::lock_guard<std::mutex> l(s->mutex);if(!s->count)return false;--s->count;return true;});}
BaseType_t xSemaphoreGive(SemaphoreHandle_t s) {if(!s)return pdFALSE;std::lock_guard<std::mutex> l(s->mutex);if(s->count==s->max)return pdFALSE;++s->count;return pdTRUE;}
void vSemaphoreDelete(SemaphoreHandle_t s) {delete s;}
esp_err_t esp_timer_create(const esp_timer_create_args_t* args,esp_timer_handle_t* out) {if(!args||!args->callback||!out)return ESP_ERR_INVALID_ARG;auto* t=new SilTimer;t->args=*args;*out=t;return ESP_OK;}
namespace {
esp_err_t start_timer(SilTimer* timer,std::uint64_t period,bool repeat) {
 if(!timer||!period||timer->active.exchange(true))return ESP_ERR_INVALID_STATE;
 struct Call {SilTimer* timer;std::uint64_t period,generation;bool repeat;};
 auto* call=new Call{timer,period,++timer->generation,repeat};
 auto fn=[](void* arg) {std::unique_ptr<Call> c(static_cast<Call*>(arg));auto due=sil::now()+c->period;
 while(!sil::stopping && c->timer->active && c->timer->generation==c->generation) {sil::sleep_until(due);
 if(!c->timer->active||c->timer->generation!=c->generation)break;c->timer->args.callback(c->timer->args.arg);
 if(!c->repeat){c->timer->active=false;break;}due+=c->period;}};
 return xTaskCreate(fn,timer->args.name,4096,call,1,nullptr)==pdPASS?ESP_OK:ESP_FAIL;
}
}
esp_err_t esp_timer_start_periodic(esp_timer_handle_t t,std::uint64_t p) {return start_timer(t,p,true);}
esp_err_t esp_timer_start_once(esp_timer_handle_t t,std::uint64_t p) {return start_timer(t,p,false);}
esp_err_t esp_timer_stop(esp_timer_handle_t t) {if(!t)return ESP_ERR_INVALID_ARG;t->active=false;++t->generation;return ESP_OK;}
esp_err_t esp_timer_delete(esp_timer_handle_t t) {if(!t)return ESP_ERR_INVALID_ARG;esp_timer_stop(t);/* Retained until process exit: a sleeping timer may still hold its pointer. */return ESP_OK;}
