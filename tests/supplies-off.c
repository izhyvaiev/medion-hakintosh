/* the vote plan of a full collapse with this laptop's own list of buses and supplies, and the rule when the core supply may go. */
#include <stdio.h>
#include <stdlib.h>
#include <assert.h>
#include <unistd.h>
#include "x1e_rails_now.h"
#define os_atomic_load(p,o) (*(p))
#define os_atomic_store(p,v,o) (*(p)=(v))
#define os_atomic_or(p,v,o) (*(p)|=(v))
#define os_atomic_andnot(p,v,o) (*(p)&=~(v))
#define __builtin_arm_dsb(x) ((void)0)
static uint32_t gccmem[0xa3000/4]; static uint32_t wlanmem[0x400]; static uintptr_t ml_io_map(uint64_t p,uint32_t n){(void)n;return p==0x01C08000u?(uintptr_t)wlanmem:(uintptr_t)gccmem;}
static struct x1e_rpmh_db x1e_rpmh_db_inst; static volatile uint32_t *x1e_cmddb;
static struct x1e_aop_stats_snap x1e_aop_enter_snap, x1e_aop_wake_snap; static struct x1e_rpmh_flush_result x1e_rpmh_last_flush;
#include "x1e_collapse.h"
static uint8_t db[X1E_CMD_DB_SIZE] __attribute__((aligned(8))); static uint32_t reg[0x3000/4];
static uint32_t rd(void*c,uint32_t o){(void)c;return reg[o/4];} static void wr(void*c,uint32_t o,uint32_t v){(void)c;reg[o/4]=v;}
static void p16(size_t o,uint16_t v){memcpy(db+o,&v,2);} static void p32(size_t o,uint32_t v){memcpy(db+o,&v,4);}
static size_t dat=0x1000,eA,eB,aA,aB;
static void arc(const char*n,uint32_t a,const uint16_t*l){size_t e=144+eA++*24;memcpy(db+e,n,strlen(n));p32(e+16,a);p16(e+20,32);p16(e+22,aA);for(int i=0;i==0||l[i];i++)p16(144+dat+aA+2*i,l[i]);aA+=32;}
static void bcm(const char*n,uint32_t a,uint8_t vcd){size_t e=144+0x800+eB++*24;memcpy(db+e,n,strlen(n));p32(e+16,a);p16(e+20,8);p16(e+22,aB);db[144+dat+0x800+aB+6]=vcd;aB+=8;}
static int find(struct x1e_rpmh_tcs_batch*b,uint32_t a,uint32_t*d,int*set){for(int t=0;t<2;t++)for(uint32_t i=0;i<b[t].count;i++)if(b[t].cmds[i].addr==a){*d=b[t].cmds[i].data;*set=t;return 1;}return 0;}
static const struct{const char*n;uint32_t a;uint8_t d;uint32_t vote;}B[]={{"MC0",0x50000,0,0x210ca6ac},{"MC1",0x50074,0,0},{"MC2",0x5007c,0,0},{"SH0",0x50004,1,0x210ca6ac},{"SH1",0x50008,1,0x211f9356},{"SH2",0x50078,1,0},
 {"PC0",0x5000c,2,0},{"SN0",0x50010,3,0x20a08140},{"SN1",0x50014,3,0},{"SN2",0x50018,3,0},{"SN3",0x5001c,3,0},{"SN4",0x50020,3,0x2190c140},{"MM0",0x50024,4,0x2201d09f},{"MM1",0x50028,4,0x20040041},{"CN0",0x5002c,5,0x20000001},
 {"CN1",0x50030,5,0},{"CE0",0x50034,6,0},{"QUP0",0x50038,8,0},{"QUP1",0x5003c,8,0x20004001},{"QUP2",0x50040,8,0},{"CO0",0x50044,9,0},{"LP0",0x50048,10,0},{"ALC",0x5004c,11,0},{"ACV",0x50068,12,0x20000008}};
int main(void){
 const uint16_t cx[]={0,16,64,128,192,256,320,384,416,0},mx[]={0,16,64,128,192,224,256,320,384,416,0},ebi[]={0,16,128,256,416,0},g[]={0,56,64,128,192,224,256,320,384,416,432,448,452,456,0},dd[]={0,32,128,160,0},ln[]={0,32,0};
 arc("cx.lvl",0x30000,cx);arc("mx.lvl",0x30010,mx);arc("ebi.lvl",0x30020,ebi);arc("lcx.lvl",0x30030,cx);arc("lmx.lvl",0x30040,cx);arc("gfx.lvl",0x30050,g);arc("mss.lvl",0x30060,ln);arc("ddr.lvl",0x30070,dd);
 arc("mmcx.lvl",0x30080,cx);arc("nsp.lvl",0x30090,cx);arc("mxc.lvl",0x300a0,mx);arc("lnoc.lvl",0x300b0,ln);arc("gmxc.lvl",0x300c0,g);arc("xo2.lvl",0x300d0,ln);arc("xo.lvl",0x300e0,ln);
 for(size_t i=0;i<sizeof B/sizeof*B;i++)bcm(B[i].n,B[i].a,B[i].d);
 p32(4,X1E_CMD_DB_MAGIC);p16(8,3);p16(10,0);p16(12,dat);p16(14,eA);p16(24,5);p16(26,0x800);p16(28,dat+0x800);p16(30,eB);
 x1e_cmddb=(void*)db; assert(x1e_rpmh_parse_cmddb(&x1e_rpmh_db_inst,x1e_cmddb,sizeof db)); assert(x1e_rpmh_db_inst.res_count==39);
 for(uint32_t i=0;i<39;i++)for(size_t k=0;k<sizeof B/sizeof*B;k++)if(x1e_rpmh_db_inst.res[i].addr==B[k].a&&B[k].vote){x1e_rpmh_db_inst.res[i].has_boot_wake=1;x1e_rpmh_db_inst.res[i].boot_wake_val=B[k].vote;}
 struct x1e_rsc_io io={0,rd,wr,0}; reg[0]=0x30000; reg[3]=(7u<<12)|(16u<<27); for(int t=0;t<3;t++)reg[x1e_tcs_reg(t,X1E_TCS_STATUS)/4]=1;
 struct x1e_rpmh_plan p; struct x1e_rpmh_flush_result f; uint32_t v,w;int s,s2;
 /* switches */ assert(x1e_collapse_want()==15);
 assert(x1e_collapse_set(8)==22&&x1e_collapse_set(16)==22&&x1e_collapse_set(11)==22&&x1e_collapse_set(7)==0&&x1e_collapse_set(15)==0);
 x1e_rails_prepare(&x1e_rpmh_db_inst,x1e_cmddb,sizeof db);
 assert(X1E_COLLAPSE_MASK==0x1546); assert(x1e_rpmh_flush_irqs_off(&io,&x1e_rpmh_db_inst,X1E_COLLAPSE_MASK,false,&p,&f)==0&&!p.overflow);
 printf("full: %u commands asleep (%u+%u), %u on wake (%u+%u)\n",p.total_sleep,p.sleep[0].count,p.sleep[1].count,p.total_wake,p.wake[0].count,p.wake[1].count);
 const char*rest="SN1 SN2 SN3 PC0 CN1 CE0 CO0 LP0"; int commits_s[32]={0},commits_w[32]={0},dom_s[32]={0};
 for(size_t k=0;k<sizeof B/sizeof*B;k++){int in=find(p.sleep,B[k].a,&v,&s),iw=find(p.wake,B[k].a,&w,&s2);
  int isrest=strstr(rest,B[k].n)!=0; if(isrest)assert(in&&iw&&(v&~0x40000000u)==0&&(w&~0x40000000u)==0x20000001);
  assert(in==iw); /* a bus never goes off without coming back */ if(in){assert((v&~0x40000000u)==0);dom_s[B[k].d]++;commits_s[B[k].d]+=v>>30&1;commits_w[B[k].d]+=w>>30&1;if(B[k].vote)assert((w&~0x40000000u)==B[k].vote);}
  if(!strcmp(B[k].n,"MC1")||!strcmp(B[k].n,"MC2")||!strcmp(B[k].n,"SH2")||!strcmp(B[k].n,"ALC"))assert(!in);
  printf(" %-4s domain %2u asleep %s%08x awake %s%08x\n",B[k].n,B[k].d,in?"":"-",in?v:0,iw?"":"-",iw?w:0);}
 for(int d=0;d<32;d++)if(dom_s[d])assert(commits_s[d]==1&&commits_w[d]==1);
 assert(find(p.sleep,0x30000,&v,&s)&&v==0&&find(p.wake,0x30000,&w,&s)&&w==5);                       /* cx off, nominal on wake */
 for(uint32_t a=0x30030;a<=0x300e0;a+=0x10)if(a==0x30030||a==0x30040||a==0x30060||a==0x30080||a==0x300b0||a==0x300d0||a==0x300e0)assert(!find(p.sleep,a,&v,&s)); /* sound, display, lnoc, xo2, xo: never touched */
 /* without the new bit nothing of the eight appears */
 x1e_rpmh_disarm_sets(&io,&f); assert(x1e_rpmh_flush_irqs_off(&io,&x1e_rpmh_db_inst,0x546,false,&p,&f)==0&&!find(p.sleep,0x50014,&v,&s)&&!find(p.sleep,0x5000c,&v,&s));
 /* when may the core supply go */
 x1e_collapse_setup(); x1e_collapse_begin(); assert(gccmem[0x6b004/4]==1u<<11&&gccmem[0xa2018/4]==3u<<13); x1e_collapse_parked(1);x1e_collapse_parked(2);x1e_collapse_parked(4); assert(!x1e_collapse_ready()); /* Wi-Fi never said it rests */
 x1e_sleep_keep_buses(1,false); wlanmem[0x1b0/4]=0x11; assert(!x1e_collapse_ready()&&x1e_collapse_kept_last==0x100); wlanmem[0x1b0/4]=0x114; assert(x1e_collapse_ready());
 for(uint32_t b=1;b<=16;b<<=1){x1e_sleep_keep_buses(b,true);assert(!x1e_collapse_ready());x1e_sleep_keep_buses(b,false);}
 for(uint32_t m=0;m<7;m++){x1e_collapse_begin();x1e_collapse_parked(m);assert(!x1e_collapse_ready());}
 x1e_collapse_set(7);x1e_collapse_begin();x1e_collapse_parked(7);assert(!x1e_collapse_ready());
 x1e_collapse_report(1,19200000,1000); char b[256];x1e_collapse_format(b,sizeof b);puts(b);puts("ok");}
