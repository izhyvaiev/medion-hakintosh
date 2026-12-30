// planar yuv420p / yuv420p10le on stdin -> checksum per picture, same layout as macOS' NV12 / 10-bit biplanar buffers
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
int main(int c,char**v){size_t w=atoi(v[1]),h=atoi(v[2]);int t=atoi(v[3])==10;size_t n=w*h*3/2,b=t?2:1;uint8_t*p=malloc(n*b);
 while(fread(p,b,n,stdin)==n){uint64_t f=0xCBF29CE484222325ULL;
#define P(i) if(t){uint16_t x=((uint16_t*)p)[i]<<6;f^=x&255;f*=0x100000001B3ULL;f^=x>>8;f*=0x100000001B3ULL;}else{f^=p[i];f*=0x100000001B3ULL;}
 for(size_t i=0;i<w*h;i++){P(i)} for(size_t i=0;i<w*h/4;i++){P(w*h+i) P(w*h*5/4+i)} printf("%llx\n",(unsigned long long)f);}return 0;}
