#include "X1ESaver.h"
#include <cstdio>
using namespace x1e_saver;
static const uint32_t K[13]={710400,806400,998400,1190400,1440000,1670400,1920000,2188800,2515200,2707200,2976000,3206400,3417600};
static int bad; static void ok(bool c,const char*n){ if(!c){bad++; printf("WRONG: %s\n",n);} }
// demand in MHz -> load seen at the current clock, governor followed for n ticks
static uint32_t run(uint32_t mhz,int n,uint32_t start,bool in=false,uint32_t fl=0){ Cluster c{0}; uint32_t l=start; for(int i=0;i<n;i++){ uint64_t u=(uint64_t)mhz*100000/K[l]; l=want(c,K,l,u>100?100:u,in,true,fl);} return l; }
int main(){
  ok(run(0,200,12)==0,"idle goes to the lowest clock"); ok(run(1200,200,0)>=5&&run(1200,200,0)<=8,"41% of a fast core: middle clock");
  ok(run(5000,60,0)==12,"full load reaches the top"); ok(run(5000,12,0)>=10,"full load climbs within 12 ticks"); ok(run(0,50,12,true)==5,"input floor"); ok(run(0,50,0,false,5)==5,"audio floor");
  ok(run(300,200,12)<=1,"light load stays low");
  for(uint32_t m=0;m<4000;m+=7){ uint32_t l=run(m,400,m%13); ok(l<13,"range"); if(m<3300) ok(K[l]>=m*1000,"never below the need"); }
  Cluster c{0}; for(uint32_t cur=0;cur<40;cur++) for(uint32_t u=0;u<300;u++) ok(want(c,K,cur,u,u&1,u&2,u%20)<13,"odd inputs");
  ok(rateMagnitude(24000)==24000&&rateMagnitude((uint32_t)-24000)==24000&&!rateMagnitude(~0u)&&!rateMagnitude(0)&&!rateMagnitude(1u<<31)&&!rateMagnitude(5000000),"battery rate");
  printf("battery clock test: %d wrong\n",bad); return bad!=0; }
