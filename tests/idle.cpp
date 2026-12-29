#include "X1EIdle.h"
#include <cstdio>
static int bad; static void ok(bool c,const char*n){ if(!c){bad++; printf("WRONG: %s\n",n);} }
int main(){ const uint64_t us=19;
  ok(x1e_idle_pick(0,~0ull,~0ull,us)==0,"off"); ok(x1e_idle_pick(1,500*us,~0ull,us)==0,"timer soon"); ok(x1e_idle_pick(1,~0ull,500*us,us)==0,"short pauses lately");
  ok(x1e_idle_pick(1,5000*us,5000*us,us)==1,"core"); ok(x1e_idle_pick(3,5000*us,5000*us,us)==2,"cluster"); ok(x1e_idle_pick(3,9000*us,9000*us,us)==3,"deeper"); ok(x1e_idle_pick(77,~0ull,~0ull,us)==0,"bad value = off");
  ok(!(x1e_idle_param[1]&(1u<<16|1u<<30))&&!(x1e_idle_param[2]&(1u<<16|1u<<30))&&!(x1e_idle_param[3]&(1u<<16|1u<<30)),"all states keep the registers");
  ok(x1e_idle_last(2,3)==1&&x1e_idle_last(3,1)==1&&x1e_idle_last(2,4)==2&&x1e_idle_last(1,1)==1&&x1e_idle_last(1,4)==1,"only the last core takes the cluster");
  x1e_idle_cpu c{}; for(int i=0;i<30;i++) x1e_idle_learn(&c,4000*us); ok(x1e_idle_pick(1,~0ull,c.avg,us)==1,"learns long pauses"); for(int i=0;i<8;i++) x1e_idle_learn(&c,100*us); ok(x1e_idle_pick(1,~0ull,c.avg,us)==0,"learns short ones");
  for(int i=0;i<200;i++) x1e_idle_learn(&c,~0ull); ok(c.avg<=10000000000ull,"no overflow");
  printf("idle choice test: %d wrong\n",bad); return bad!=0; }
