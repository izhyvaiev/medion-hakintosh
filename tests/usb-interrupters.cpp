#include "X1EUsbSoftIr.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
using namespace softir;
static int bad; 
#define CK(x) do{ if(!(x)){ bad++; if(bad<20) printf("WRONG line %d: %s\n",__LINE__,#x);} }while(0)
static Trb hw[kTrbs], mem[3][kTrbs];
struct Hw { uint32_t i=0,c=1; bool put(State&s,Trb t){ if(((i+1)%kTrbs)==s.hwIdx) return false; t.control=(t.control&~1u)|c; hw[i]=t; if(++i==kTrbs){i=0;c^=1;} return true; } };
struct Cons { uint32_t i=0,c=1; }; // the way AppleUSBXHCIInterrupter::getNextEventInternal consumes
static const uint64_t B[3]={0xe01000000,0xe01010000,0xe01020000};
static void arm(State&s,int n){ memset(mem[n],0,sizeof mem[n]); s.write32(n,4,0x140); s.write32(n,8,1); s.write64(n,0x18,B[n]); bool p=s.write64(n,0x10,0xe0200000+n*64); CK(p==(n==0)); s.write32(n,0,s.read32(n,0)|2); }
#include <map>
struct M{ std::map<uint64_t,uint32_t> w; long wr=0; uint32_t rd32(uint64_t p){ return w.count(p)?w[p]:0; } uint64_t rd64(uint64_t p){ return rd32(p)|(uint64_t)rd32(p+4)<<32; } void wr32(uint64_t p,uint32_t v){ w[p]=v; wr++; } };
static void retagTest(){ // two 64-TRB segments linked in a circle; the "hardware" must never meet a TRB naming channel 1/2
  M m; const uint64_t S[2]={0xe02000000,0xe05000000}; const int N=64; Retag t{}; int seg=0,i=0; uint32_t cyc=1; int hs=0,hi=0; uint32_t hc=1; long n=0; uint64_t deq=S[0]|1; uint32_t state=1;
  auto put=[&](uint64_t a,uint64_t p,uint32_t st,uint32_t c){ m.w[a]=(uint32_t)p; m.w[a+4]=p>>32; m.w[a+8]=st; m.w[a+12]=c; };
  srand(3);
  for(int r=0;r<20000;r++){ int k=1+rand()%20; for(;k--;){ uint32_t type=(uint32_t[]){1,2,3,4,5,7,8}[rand()%7]; put(S[seg]+i*16,0x1234,(uint32_t)(rand()%3)<<22|(rand()&0x3fffff),type<<10|cyc);
      if(++i==N-1){ put(S[seg]+i*16,S[seg^1],0x400000,6u<<10|cyc|(seg?2:0)); if(seg) cyc^=1; seg^=1; i=0; } }
    uint32_t ch; t.doorbell(m,deq,state,&ch); state=1;
    while((m.rd32(S[hs]+hi*16+12)&1)==hc){ uint32_t c=m.rd32(S[hs]+hi*16+12); CK((m.rd32(S[hs]+hi*16+8)>>22)==0); n++; if(((c>>10)&63)==6){ if(c&2)hc^=1; hs^=1; hi=0; } else hi++; }
    if(rand()%50==0){ deq=(S[hs]+hi*16)|hc; state=3; } }
  m.w.clear(); m.wr=0; Retag z{}; uint32_t ch; CK(z.doorbell(m,0,1,&ch)==0); put(S[0],1,0x400000,23u<<10|1); CK(z.doorbell(m,S[0]|1,3,&ch)==0 && m.wr==0);
  printf("transfer entries checked: %ld, wrong so far: %d\n",n,bad); }
int main(){ retagTest();
  State s{}; s.hw=hw; s.hwPhys=0xe03000000; CK(route(32u<<10,5)==2); CK(route(32u<<10,1)==2); CK(route(32u<<10,2)==1); CK(route(32u<<10,4)==1); CK(route(33u<<10,5)==0); CK(route(34u<<10,0)==0);
  srand(1); long total=0; 
  for(int round=0;round<6;round++){
    s.controllerReset(); Trb t; CK(!s.peek(&t)); for(int n=0;n<3;n++){ CK(!s.pending(n)); arm(s,n);} 
    CK(s.read32(1,8)==1 && s.read64(1,0x10)==0xe0200040 && s.read64(2,0x18)==B[2] && (s.read32(0,0)&2));
    Hw h; Cons c[3]; std::deque<uint64_t> want[3]; uint64_t id=1; bool mapped=false; if(round%2==0) for(auto&r:s.ir){r.va=nullptr;r.vaFor=0;} else mapped=true; int slow=round%3;
    for(int step=0;step<60000;step++){
      for(int k=rand()%(round==4?40:9);k--;){ int n=rand()%3; Trb e{id,0,(n==0?33u:32u)<<10|(uint32_t)n<<16}; if(!h.put(s,e)) break; want[n].push_back(id++); }
      if(step==50){ for(int n=0;n<3;n++){ s.ir[n].va=mem[n]; s.ir[n].vaFor=s.ir[n].base; } mapped=true; }
      if(!mapped){ CK(!s.pending(1)); }
      while(s.peek(&t)){ uint32_t ep=(t.control>>16)&31; uint32_t n=route(t.control, ep==2?5:2); if(!s.deliver(n,t)) break; }
      if(step==30000){ // sleep/resume without a reset: Apple writes the saved registers back
        for(int n=0;n<3;n++){ uint64_t e=s.read64(n,0x18)&~8ull,b=s.read64(n,0x10); uint32_t p=s.ir[n].prod; s.write64(n,0x18,e); s.write64(n,0x10,b); CK(s.ir[n].prod==p); } }
      for(int n=0;n<3;n++){ if(rand()%(1+slow*300)) continue; if(!mapped) continue; bool pend=s.pending(n); CK(((s.read64(n,0x18)>>3)&1)==pend); uint32_t got=0;
        while((mem[n][c[n].i].control&1)==c[n].c){ CK(!want[n].empty()&&mem[n][c[n].i].param==want[n].front()); if(!want[n].empty()) want[n].pop_front(); if(++c[n].i==kTrbs){c[n].i=0;c[n].c^=1;} got++; total++; }
        CK((got>0)==pend); s.write64(n,0x18,(B[n]+c[n].i*16)|8); CK(!s.pending(n)); }
    }
  }
  printf("events checked: %ld, wrong: %d\n",total,bad); return bad!=0; }
