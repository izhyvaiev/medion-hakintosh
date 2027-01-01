#include <cassert>
#include <cstdio>
#include "MedionUsbSettle.h"
using S=medionusb::Settle; static uint32_t psc(uint32_t link,uint32_t speed=3,uint32_t on=3){return 0xe000200u|on|(link<<5)|(speed<<10);}
static S::Result run(S&s,int sleepFrom,int sleepTo){S::Result r;int t=0;do{r=s.step(psc(t>=sleepFrom&&t<sleepTo?(t<sleepFrom+5?3:15):0));t++;}while(r==S::kWait);return r;}
int main(){
 {S s;assert(run(s,0,0)==S::kReady&&s.waited==20&&!s.asleep);}            // awake all the time: 20 ms
 {S s;assert(run(s,0,27)==S::kReady&&s.waited==47&&s.asleep==27);}         // the failing case of the log: 22 ms of waking, then the recovery
 {S s;assert(run(s,12,39)==S::kReady&&s.waited==59);}                      // suspended while we wait: counts again from the start
 {S s;assert(run(s,0,100000)==S::kTimeout&&s.waited==400);}                // never longer than 400 ms
 {S s;assert(s.step(psc(0,4))==S::kSkip);} {S s;assert(s.step(psc(5,0,0))==S::kSkip);} {S s;assert(s.step(psc(0,3,1))==S::kSkip);}
 {S s;assert(s.step(0xffffffffu)==S::kSkip);} {S s;assert(s.step(0xe000e03u)==S::kWait);} {S s;assert(s.step(0xe001203u)==S::kSkip);}  // values from the laptop
 // the two failures of the laptop, with a port that macOS suspends after request number n
 struct Port{int suspendAfter,sent=0,wakes=0;bool asleep,slow,knows=true;
  uint32_t send(){if(asleep)return slow?0xe0005000u:0xe00002edu;uint32_t r=knows?0u:0xe0005000u;if(++sent==suspendAfter)asleep=true;return r;}
  bool wake(){if(!asleep)return false;asleep=false;wakes++;return true;}};
 auto go=[](Port&p,bool first){return medionusb::ask(first,[&]{return p.send();},[&]{return p.wake();});};
 {Port p{0,0,0,false,false,true};p.asleep=true;p.slow=true;assert(go(p,true)==0&&p.wakes==1);}                             // mouse, suspended before the first read
 {Port p{1,0,0,false,false,true};p.asleep=false;p.slow=false;assert(go(p,true)==0&&p.asleep);for(int i=0;i<8;i++)assert(go(p,false)==0);assert(p.wakes==1);} // fingerprint reader, suspended after it
 {Port p{0,0,0,false,false,true};p.asleep=false;p.slow=false;p.knows=false;assert(go(p,false)==0xe0005000u&&p.sent==1&&!p.wakes);} // awake and unknown request: asked once only
 {int n=0;assert(medionusb::ask(true,[&]{n++;return 0xe00002edu;},[]{return true;})==0xe00002edu&&n==4);}   // broken device: four times, then give up
 {int n=0;assert(medionusb::ask(true,[&]{n++;return 0xe00002d6u;},[]{return true;})==0xe00002d6u&&n==1);}   // timeout: as before
 puts("PASS settle and ask: awake, woken, suspended again, stuck, empty, USB 3, mouse, fingerprint reader, unknown request, broken device");}
