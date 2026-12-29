#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "X1EGpr.h"
#include "X1EAudioReach.h"
/* every headphone packet = speaker packet with only the IDs and the interface number changed */
static unsigned ids(uint32_t v){ switch(v){case 0x4005:return 0x4006;case 0x4002:return 0x4003;case 0x6010:return 0x6020;case 0x6011:return 0x6021;case 0x6012:return 0x6022;case 0x6052:return 0x6062;
 case 0x4018:return 0x4010;case 0x4004:return 0x4007;case 0x6180:return 0x6090;case 0x6032:return 0x6042;case 0x6033:return 0x6043;case 0x6034:return 0x6044;} return v; }
static void same(const char*n,uint8_t*a,uint32_t la,uint8_t*b,uint32_t lb,int intf){
    uint32_t x,y,d=0; assert(la&&la==lb&&la<=512&&!(la&3)); X1EGprPacket g; assert(x1e_gpr_decode(b,lb,&g)==X1EGprOk);
    for(uint32_t i=0;i<la;i+=4){memcpy(&x,a+i,4);memcpy(&y,b+i,4); if(x!=y){d++; if(ids(x)!=y){assert(intf);if(intf==1){assert(x==2&&y==1);intf=0;}else if(intf==2){assert(x==3&&y==1);intf=3;}else{assert(x==1&&y==4);intf=0;}}} else assert(ids(x)==x);}
    assert(!intf&&d); printf("  %s: %u bytes, %u words differ, all expected\n",n,la,d); }
int main(void){ uint8_t a[X1E_GPR_MAX_PACKET],b[X1E_GPR_MAX_PACKET]; X1EArFormat f={48000,16,2};
#define P(n,i,s,h) same(n,a,s,b,h,i)
    P("open device",0,x1e_ar_open_speaker_device(a,sizeof a,0x2001,1),x1e_ar_open_phones_device(b,sizeof b,0x2001,1));
    P("config device",1,x1e_ar_config_speaker_device(a,sizeof a,0x2001,1,&f,3),x1e_ar_config_phones_device(b,sizeof b,0x2001,1,&f,3));
    P("open stream",0,x1e_ar_open_playback_stream(a,sizeof a,0x2001,1),x1e_ar_open_phones_stream(b,sizeof b,0x2001,1));
    P("config stream",0,x1e_ar_config_playback_stream(a,sizeof a,0x2001,1,&f),x1e_ar_config_phones_stream(b,sizeof b,0x2001,1,&f));
    P("config input",0,x1e_ar_config_playback_shmem(a,sizeof a,0x2001,1,&f),x1e_ar_config_phones_shmem(b,sizeof b,0x2001,1,&f));
    P("write",0,x1e_ar_write(a,sizeof a,0x2001,1,0x111000000ull,9,1920),x1e_ar_write_phones(b,sizeof b,0x2001,1,0x111000000ull,9,1920));
    P("open mic device",0,x1e_ar_open_mic_device(a,sizeof a,0x2001,1),x1e_ar_open_hsmic_device(b,sizeof b,0x2001,1));
    P("config mic device",2,x1e_ar_config_mic_device(a,sizeof a,0x2001,1,&f,1),x1e_ar_config_hsmic_device(b,sizeof b,0x2001,1,&f,1));
    P("open mic stream",0,x1e_ar_open_capture_stream(a,sizeof a,0x2001,1),x1e_ar_open_hsmic_stream(b,sizeof b,0x2001,1));
    f.channels=1; P("config mic stream",0,x1e_ar_config_capture_stream(a,sizeof a,0x2001,1,&f),x1e_ar_config_hsmic_stream(b,sizeof b,0x2001,1,&f));
    P("read",0,x1e_ar_read(a,sizeof a,0x2001,1,0x111018000ull,9,960),x1e_ar_read_hsmic(b,sizeof b,0x2001,1,0x111018000ull,9,960));
    puts("packet test OK"); return 0; }
