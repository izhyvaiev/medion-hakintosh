// The decoder helper's worker with a model of the chip: slots, surfaces and their contents, lost and hidden pictures, old kernels.
// loop.inc is cut out of daemon/X1EVtDecoder.h by run.sh
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cstdarg>
#include <cstring>
#include <deque>
#include <map>
#include <set>
#include <mutex>
#include <thread>
#include <vector>
#include <algorithm>
#include <condition_variable>
#include <chrono>
#include "X1EVideoParavirtAbi.h"
static uint32_t cc(const char*s){return uint32_t(s[0])<<24|uint32_t(s[1])<<16|uint32_t(s[2])<<8|uint32_t(uint8_t(s[3]));}
enum{kFlagReply=1,kFlagHostReq=2}; constexpr uint32_t kMaxCredits=8,kAsyncReplyCap=4; constexpr int32_t kVtInvCancelled=-12911;
struct DecStreamConfig{uint32_t hfiCodec=0;};
struct Msg{uint32_t type;int flags;int64_t frm=-1;int32_t err=0;uint32_t inf=0;uint8_t u[16]{};};
struct WireBuilder{Msg m;std::vector<uint8_t> buf; WireBuilder(uint32_t t,int f,const uint8_t*,uint64_t){m.type=t;m.flags=f;buf.resize(sizeof(Msg));put();}
 void put(){memcpy(buf.data(),&m,sizeof m);} void s32(uint32_t,int32_t v){m.err=v;put();} void u32(uint32_t,uint32_t v){m.inf=v;put();} void s64(uint32_t,int64_t v){m.frm=v;put();} void uuid(uint32_t,const uint8_t*p){memcpy(m.u,p,16);put();}};
#define private public
#include "loop.inc"
};
#undef private
using U=DecoderSession; static uint64_t now(){return U::steadyUs();}
struct Case{const char*name; bool support; int refuseAt,noSurfAt; int slots; bool lateFormat; int starve; };
// Chip model: jobs are decoded in order; each picture needs a queued slot; slot memory is own buffer or a surface.
struct Mock:IDecBridge{ Case c; int per; bool one=false; int kind(uint64_t t){return one&&t%10==5?0:int(t%10);} U*s=nullptr; std::mutex q; bool on=false,ready=false; uint64_t readyAt=0,freeAt=0;
 struct Slot{bool queued=false,consumer=false;uint32_t surf=0;int64_t content=0;}; std::vector<Slot> sl; std::deque<int> fifo;
 struct Job{uint64_t tok;bool drop;uint32_t pic;}; std::deque<Job> jobs; std::deque<X1EVtVpuDecPollResp> ev;
 std::map<uint32_t,int64_t> mem; std::set<uint32_t> client,lent; uint32_t nextSurf=1; int asks=0,arms=0; int directN=0,copyN=0,bad=0; std::map<int64_t,int> shown,empty; std::atomic<int> fin{0};
 void B(const char*w,long a=0){bad++; if(bad<6)printf("   PROBLEM %s %ld\n",w,a);}
 void queue(int i){sl[i].queued=true;fifo.push_back(i);}
 bool isFree(int i){return !sl[i].queued&&!sl[i].consumer&&!sl[i].surf;}
 void run(){ uint64_t n=now(); if(!ready&&readyAt&&n>=readyAt){ready=true; if(!on)for(size_t i=0;i<sl.size();i++)queue(i); freeAt=n+per;}
  if(!ready)return;
  while(!jobs.empty()&&freeAt<=n){ if(fifo.empty()||(c.starve&&on&&(int)fifo.size()<c.starve))return; auto j=jobs.front();jobs.pop_front(); int i=fifo.front(); X1EVtVpuDecPollResp e{}; e.token=j.tok;e.pic_type=j.pic;
   if(j.drop){e.raw_idx=~0u;e.flags=X1E_VPU_DEC_POLL_DROPPED;} else {fifo.pop_front(); sl[i].queued=false;sl[i].consumer=true;sl[i].content=j.tok; if(sl[i].surf){ if(!lent.count(sl[i].surf))B("chip writes a surface the client owns",sl[i].surf); mem[sl[i].surf]=j.tok;} e.raw_idx=i;}
   ev.push_back(e); freeAt+=per; if(!per)freeAt=n; } if(jobs.empty())freeAt=std::max(freeAt,n); }
 bool sendToGuest(uint32_t,const uint8_t*d,uint32_t)override{ Msg m;memcpy(&m,d,sizeof m); if(m.type==cc("dfin"))fin++; if(!(m.flags&kFlagHostReq))return true;
  std::lock_guard<std::mutex>l(s->mu); std::lock_guard<std::mutex>l2(q); s->waitReply.done=true;s->waitReply.err=0;
  if(m.type==cc("Dbuf")){ if(++asks==c.noSurfAt){s->waitReply.err=-12905;return true;} uint32_t id; if(client.size()>6){id=*client.begin();client.erase(client.begin());} else id=nextSurf++; lent.insert(id); mem[id]=0; s->waitReply.surfaceId=id; memset(s->waitReply.dstUuid,0,16); memcpy(s->waitReply.dstUuid,&id,4);}
  if(m.type==cc("Demt")){ if(m.inf&2)empty[m.frm]++; else {shown[m.frm]++; uint32_t id;memcpy(&id,m.u,4); if(!lent.count(id))B("unknown surface",id); if(mem[id]!=m.frm)B("wrong picture in surface for frame",m.frm); for(auto&x:sl)if(x.surf==id)B("surface still at the chip",id); lent.erase(id);client.insert(id);} }
  return true;}
 bool decOpen(const X1EVtVpuDecOpenReq&,uint32_t&)override{return true;}
 bool decDirect(uint32_t,bool o)override{std::lock_guard<std::mutex>l(q); if(!c.support)return false; on=o; if(!o&&ready)for(size_t i=0;i<sl.size();i++)if(isFree(i))queue(i); return true;}
 uint32_t decArm(uint32_t,uint32_t id,uint32_t,uint32_t&raw)override{std::lock_guard<std::mutex>l(q); run(); if(!on)return X1E_VPU_DEC_ARM_REFUSED; if(!ready)return X1E_VPU_DEC_ARM_EARLY; int n=0,k=-1; for(size_t i=0;i<sl.size();i++)if(isFree(i)){n++;if(k<0)k=i;} if(n<2)return X1E_VPU_DEC_ARM_FULL;
  if(++arms==c.refuseAt)return X1E_VPU_DEC_ARM_REFUSED; if(!lent.count(id))B("arming a surface the client owns",id); sl[k].surf=id; queue(k); raw=k; return X1E_VPU_DEC_ARM_OK;}
 // token kinds as in the first simulation: %10==3 hidden+hidden+shown, 5 lost, 7 hidden only, 9 damaged, else shown
 int decSubmit(uint32_t,const uint8_t*,uint32_t,uint64_t t)override{std::lock_guard<std::mutex>l(q); if(jobs.empty())freeAt=now()+per; if(!readyAt)readyAt=now()+(c.lateFormat?20000:300);
  auto p=[&](bool d,uint32_t pic){jobs.push_back({t,d,pic});}; switch(kind(t)){case 3:p(1,0x42);p(1,0x42);p(0,2);break;case 5:case 7:p(1,0x42);break;case 9:p(1,2);break;default:p(0,2);} return 1;}
 int decPoll(uint32_t,X1EVtVpuDecPollResp&r,uint32_t)override{std::lock_guard<std::mutex>l(q); run(); if(ev.empty())return 0; r=ev.front();ev.pop_front();return 1;}
 bool decEmit(uint32_t,uint32_t id,uint32_t,uint32_t raw)override{std::lock_guard<std::mutex>l(q); auto&x=sl.at(raw); if(!x.consumer){B("slot given back twice",raw);return false;} if(id){ if(x.surf)B("copy from a direct slot"); if(!lent.count(id))B("copy into a surface the client owns",id); mem[id]=x.content; copyN++; } else if(x.surf)directN++; x.consumer=false; x.surf=0; if(!on)queue(raw); return true;}
 bool decDrain(uint32_t,bool)override{ uint64_t dl=now()+3000000; bool h=!on; for(;;){ {std::lock_guard<std::mutex>l(q); if(!h&&now()+2700000>dl){h=true;for(size_t i=0;i<sl.size();i++)if(isFree(i))queue(i);} if(!ready){readyAt=now();} run(); if(jobs.empty())return true;} if(now()>dl){B("drain hangs, chip has no buffer");return true;} std::this_thread::sleep_for(std::chrono::microseconds(200)); } }
 void decClose(uint32_t)override{} };
static int one(Case c,int sync,int per,int N){ Mock b; b.c=c; b.per=per; b.one=sync; b.sl.resize(c.slots); uint8_t u[16]{}; U s(1,1,u,0,b); b.s=&s; s.vpuSlot=0; s.started=s.workerRunning=true; s.direct=b.decDirect(0,true); s.lastProgressUs=now(); auto t0=now();
 s.workerThread=std::thread(&U::workerLoop,&s); int hang=0;
 auto feed=[&](int from,int to){ for(int t=from;t<=to;t++) for(;;){ {std::lock_guard<std::mutex>l(s.mu); if(s.frames.size()<(sync?1u:kMaxCredits)){U::AuItem i;i.token=t;i.dfl=sync?0:1;i.replied=!sync;i.annexB={1};i.visible=t%10!=7;s.frames.push_back(i);s.workGen++;s.cv.notify_all();break;}} if(now()-t0>8000000){hang=1;return;} std::this_thread::sleep_for(std::chrono::microseconds(100)); } };
 auto finish=[&](int n){ {std::lock_guard<std::mutex>l(s.mu); s.finishWanted=true;s.finishReq=9;s.workGen++;s.cv.notify_all();} while(b.fin<n){ if(now()-t0>8000000){hang=1;return;} std::this_thread::sleep_for(std::chrono::milliseconds(1)); } };
 feed(1,N/2); if(!hang)finish(1); if(!hang)feed(N/2+1,N); if(!hang)finish(2); double el=(now()-t0)/1e6;
 {std::lock_guard<std::mutex>l(s.mu); s.stopping=true; s.cv.notify_all();} s.workerThread.join();
 for(int t=1;t<=N;t++){int k=b.kind(t); bool want=!(k==5||k==7||k==9); if(b.shown[t]!=(want?1:0)||b.empty[t]!=(want?0:1))b.B("answers for frame",t);} if(hang)b.B("HANG");
 printf("%-26s %s %5d us x%d slots %2d: problems %d, direct %d, copied %d, surfaces asked %d, %.2f s\n",c.name,sync?"sync ":"async",per,N,c.slots,b.bad,b.directN,b.copyN,b.asks,el); return b.bad; }
int main(){ std::vector<Case> cs={{"old kernel (no direct)",0,0,0,6,0,0},{"direct",1,0,0,6,0,0},{"direct, few slots",1,0,0,4,0,0},{"direct, many slots",1,0,0,14,0,0},{"format known late",1,0,0,6,1,0},{"first surface refused",1,1,0,6,0,0},{"20th surface refused",1,20,0,6,0,0},{"no surface at first",1,0,1,6,0,0},{"no surface at 15th",1,0,15,6,0,0},{"chip wants 3 buffers",1,0,0,12,0,3}};
 std::vector<std::thread> th; std::atomic<int> bad{0}; for(auto&c:cs)for(int sync=0;sync<2;sync++)for(int per:{0,3000,16000})th.emplace_back([&,c,sync,per]{bad+=one(c,sync,per,per>9000?60:per?120:400);}); for(auto&t:th)t.join(); printf("TOTAL problems %d\n",bad.load()); return bad!=0; }
