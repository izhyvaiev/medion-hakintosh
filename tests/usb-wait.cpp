#include "X1EUsbWait.h"
#include <cstdio>
using namespace usbwait; static int bad=0;
#define CK(c) do{ if(!(c)){bad++; printf("WRONG line %d: %s\n",__LINE__,#c);} }while(0)
// simulated controller: event every `gap` ms on channel ch; announces: does the line fire for it; stuck: line always on
struct R{ uint64_t looks; uint32_t late; bool line; };
static R sim(bool line,int gap,int ch,bool announces,bool stuck,bool conn,bool batt,int secs){
  Wait w; w.line=line; for(uint32_t i=0;i<kStartRounds;i++){ CK(w.next(conn,batt)==1); w.looked(0);}
  uint64_t t=0,looks=0,nextEv=gap?gap:~0ull; uint32_t late=0;
  while(t<uint64_t(secs)*1000){
    uint32_t f=0; if(t>=nextEv){ f=1u<<ch; if(t-nextEv>late&&t>30000) late=uint32_t(t-nextEv); nextEv=t+gap; }
    w.looked(f); looks++; bool on=w.onLine(); uint32_t ms=w.next(conn,batt);
    if(on){ if(stuck){ w.waited(true); t+=1; } else if(announces&&nextEv<t+ms){ t=nextEv; w.waited(true);} else { t+=ms; w.waited(false);} }
    else t+=ms;
  } return {looks,late,w.line}; }
int main(){
  R r=sim(true,0,0,true,false,true,true,100);  CK(r.looks<1100&&r.line);                 // idle: ~10 a second, was 1000
  r=sim(true,2048,0,true,false,true,true,100); CK(r.looks<3000&&r.line&&r.late==0);      // camera clock event every 2 s
  r=sim(true,8,1,true,false,true,false,100);   CK(r.line&&r.late<=1);                    // mouse at 125 Hz
  r=sim(true,500,1,true,false,true,true,100);  CK(r.line&&r.late==0);                    // key now and then: at once
  r=sim(true,500,1,false,false,true,false,100);CK(!r.line&&r.late<=1);                   // silent line, charger: as before
  r=sim(true,500,1,false,false,true,true,100); CK(!r.line&&r.late<=10);                  // silent line, battery
  r=sim(true,0,0,true,true,true,true,100);     CK(!r.line);                              // stuck line is given up
  r=sim(false,0,0,false,false,false,false,100);CK(r.looks<1500);                         // no line, nothing plugged in
  r=sim(false,5000,0,false,false,false,true,100);CK(r.late<=100);                        // plugging in: within 0.1 s
  Wait w; w.line=true; w.rounds=kStartRounds; for(int i=0;i<100000;i++){ w.waited(true); w.looked(2);} w.waited(false); w.looked(2); w.waited(false); w.looked(2); w.waited(false); w.looked(2); CK(w.line); // rare races do not kill a good line
  printf("USB waiting test: %d wrong\n",bad); return bad!=0; }
