// Minimal beam-accurate ZX Spectrum 128K core for tests (built as a DLL, driven by tools/zx.py).
// Models: Z80 (documented + SLL/IXH..), ULA contention, beam-racing screen fetch, paging, keyboard, AY register log.
#include <stdint.h>
#include <string.h>
#define API __declspec(dllexport)
typedef uint8_t u8; typedef uint16_t u16; typedef int8_t s8; typedef uint32_t u32;
#define TFRAME 70908
#define TSCR 14364
#define TLINE 228
API u8 bank[8][16384], rom[2][16384], fb[192*256], keys[8], ay[16], border_px[312];
API u8 A,F,B,C,D,E,H,L,I,R,IFF,IM,halted,p7ffd,border; API u16 IX,IY,SP,PC,AF_,BC_,DE_,HL_;
API long long T; API int frame; API u32 prof[65536]; API int bp=-1, bp2=-1; API long long wrcount;
static u8*mp[4]; static int cont[4]; static int beam; static u8 aysel; static int eidelay;
static u8 par[256]; static int rec=0; API u8 *ayrec; API int ayreclen, ayreccap; API int profon;
API u8 fbattr;
static void remap(){mp[0]=rom[(p7ffd>>4)&1];mp[1]=bank[5];mp[2]=bank[2];mp[3]=bank[p7ffd&7];cont[1]=1;cont[3]=p7ffd&1;}
static void catchup(){ // render all cells the beam has fetched up to T
  int t=(int)T-TSCR; if(t<0)return; int l=t/TLINE, c=(t%TLINE)/4; if(c>32)c=32; int pos=l>=192?192*32:l*32+c;
  u8*s=bank[(p7ffd&8)?7:5];
  while(beam<pos){int y=beam>>5,x=beam&31;u8 b=s[((y&0xC0)<<5)|((y&7)<<8)|((y&0x38)<<2)|x],a=s[6144+((y>>3)<<5)+x];
    if((a&128)&&(frame&16))b=~b; u8 br=(a&64)>>3,ink=(a&7)|br,pap=((a>>3)&7)|br; u8*d=fb+y*256+x*8;
    for(int i=0;i<8;i++)d[i]=(b&(128>>i))?ink:pap; beam++;}
}
static inline void contend(u16 a){ if(!cont[a>>14])return; int t=(int)(T%TFRAME)-(TSCR-3); if(t<0)return; int l=t/TLINE; if(l>=192)return; int c=t%TLINE; if(c>=128)return; static const u8 d[8]={6,5,4,3,2,1,0,0}; T+=d[c&7]; }
static inline u8 rd(u16 a){contend(a);T+=3;return mp[a>>14][a&16383];}
static inline void wr(u16 a,u8 v){contend(a);T+=3;if(a<0x4000)return;u8*p=&mp[a>>14][a&16383]; if(*p==v)return; if(a<0x5B00||a>=0xC000)catchup();*p=v;}
static inline u8 fetch(){contend(PC);T+=4;R=(R&128)|((R+1)&127);u8 v=mp[PC>>14][PC&16383];PC++;return v;}
static inline u8 imm(){return rd(PC++);} static inline u16 imm16(){u16 l=imm();return l|(imm()<<8);}
static inline u16 rd16(u16 a){u16 l=rd(a);return l|(rd(a+1)<<8);} static inline void wr16(u16 a,u16 v){wr(a,v);wr(a+1,v>>8);}
static inline void push(u16 v){T++;wr(--SP,v>>8);wr(--SP,v);} static inline u16 pop(){u16 v=rd16(SP);SP+=2;return v;}
static u8 in(u16 p){T+=4; if(!(p&1)){u8 v=0xFF;for(int i=0;i<8;i++)if(!((p>>8)&(1<<i)))v&=keys[i];return (v&0x1F)|0xA0;} if((p&0xC002)==0xC000)return ay[aysel&15]; if((p&0xE0)==0)return 0;
  if(p&1){int t=(int)T-TSCR; if(t>=0){int l=t/TLINE,c=t%TLINE; if(l<192&&c<128&&(c&7)<4){int x=(c>>3)*2+((c>>1)&1); u8*s=bank[(p7ffd&8)?7:5]; /* floating bus */
    return (c&1)?s[6144+((l>>3)<<5)+x]:s[((l&0xC0)<<5)|((l&7)<<8)|((l&0x38)<<2)|x];}}} return 0xFF;}
static void out(u16 p,u8 v){T+=4; if(!(p&1))border=v&7; if(!(p&0x8002)&&!(p7ffd&32)){catchup();p7ffd=v;remap();} if((p&0xC002)==0xC000)aysel=v; else if((p&0xC002)==0x8000)ay[aysel&15]=v;}
#define SF 128
#define ZF 64
#define HF 16
#define PF 4
#define NF 2
#define CF 1
#define SZ(v) (((v)&0xA8)|((v)?0:ZF))
static u8 inc8(u8 v){u8 r=v+1;F=(F&CF)|SZ(r)|((r&15)?0:HF)|(r==0x80?PF:0);return r;}
static u8 dec8(u8 v){u8 r=v-1;F=(F&CF)|SZ(r)|((v&15)?0:HF)|(v==0x80?PF:0)|NF;return r;}
static void alu(int op,u8 v){int r;switch(op){
 case 0:case 1:r=A+v+(op==1?F&1:0);F=SZ((u8)r)|((A^v^r)&HF)|(((A^~v)&(A^r)&128)>>5)|(r>>8);A=r;break;
 case 2:case 3:case 7:r=A-v-(op==3?F&1:0);F=SZ((u8)r)|((A^v^r)&HF)|(((A^v)&(A^r)&128)>>5)|((r>>8)&1)|NF;if(op!=7)A=r;else F=(F&~0x28)|(v&0x28);break;
 case 4:A&=v;F=SZ(A)|HF|par[A];break; case 5:A^=v;F=SZ(A)|par[A];break; case 6:A|=v;F=SZ(A)|par[A];break;}}
static u8 rot(int op,u8 v){u8 c,r;switch(op){case 0:c=v>>7;r=v<<1|c;break;case 1:c=v&1;r=v>>1|c<<7;break;case 2:c=v>>7;r=v<<1|(F&1);break;case 3:c=v&1;r=v>>1|(F&1)<<7;break;
 case 4:c=v>>7;r=v<<1;break;case 5:c=v&1;r=(v>>1)|(v&128);break;case 6:c=v>>7;r=v<<1|1;break;default:c=v&1;r=v>>1;} F=SZ(r)|par[r]|c;return r;}
static u16 add16(u16 a,u16 b){u32 r=a+b;F=(F&(SF|ZF|PF))|((r>>8)&0x28)|(((a^b^r)>>8)&HF)|(r>>16);T+=7;return r;}
#define BC ((u16)(B<<8|C))
#define DE ((u16)(D<<8|E))
#define HL ((u16)(H<<8|L))
#define SBC(v) do{u16 q=v;B=q>>8;C=q;}while(0)
#define SDE(v) do{u16 q=v;D=q>>8;E=q;}while(0)
#define SHL(v) do{u16 q=v;H=q>>8;L=q;}while(0)
static int ixm; static u16*ix; // ixm: DD/FD prefix active
static u16 gHL(){return ixm?*ix:HL;} static void pHL(u16 v){if(ixm)*ix=v;else SHL(v);}
static u16 ea(){if(!ixm)return HL;s8 d=imm();T+=5;return *ix+d;}
static u8 g8(int r,int plain){switch(r){case 0:return B;case 1:return C;case 2:return D;case 3:return E;case 4:return ixm&&!plain?*ix>>8:H;case 5:return ixm&&!plain?*ix&255:L;}return A;}
static void s8_(int r,u8 v,int plain){switch(r){case 0:B=v;break;case 1:C=v;break;case 2:D=v;break;case 3:E=v;break;case 4:if(ixm&&!plain)*ix=(*ix&255)|v<<8;else H=v;break;case 5:if(ixm&&!plain)*ix=(*ix&0xFF00)|v;else L=v;break;default:A=v;}}
static u16 g16(int r){return r==0?BC:r==1?DE:r==2?gHL():SP;} static void p16(int r,u16 v){if(r==0)SBC(v);else if(r==1)SDE(v);else if(r==2)pHL(v);else SP=v;}
static int cc(int c){static const u8 m[4]={ZF,CF,PF,SF};int s=(F&m[c>>1])!=0;return (c&1)?s:!s;}
static void cb(){u16 a=0;u8 op;if(ixm){s8 d=imm();a=*ix+d;op=imm();T+=2;}else op=fetch();
 int r=op&7,y=(op>>3)&7,x=op>>6;u8 v; if(ixm){v=rd(a);T++;}else if(r==6){a=HL;v=rd(a);T++;}else v=g8(r,1);
 if(x==1){F=(F&CF)|HF|((v&(1<<y))?0:(ZF|PF))|(y==7?v&128:0)|(v&0x28);return;}
 if(x==0)v=rot(y,v);else if(x==2)v&=~(1<<y);else v|=1<<y; if(ixm||r==6)wr(a,v);if(r!=6)s8_(r,v,1);}
static void ed(){u8 op=fetch();int y=(op>>3)&7,z=op&7;if((op>>6)==1){switch(z){
 case 0:{u8 v=in(BC);F=(F&CF)|SZ(v)|par[v];if(y!=6)s8_(y,v,1);break;} case 1:out(BC,y==6?0:g8(y,1));break;
 case 2:{u16 h=HL,v=g16(y>>1);int r;if(y&1){r=h+v+(F&1);F=((r>>8)&0xA8)|((r&0xFFFF)?0:ZF)|(((h^v^r)>>8)&HF)|(((h^~v)&(h^r)&0x8000)>>13)|((r>>16)&1);}else{r=h-v-(F&1);F=((r>>8)&0xA8)|((r&0xFFFF)?0:ZF)|(((h^v^r)>>8)&HF)|(((h^v)&(h^r)&0x8000)>>13)|((r>>16)&1)|NF;}SHL(r);T+=7;break;}
 case 3:{u16 a=imm16();if(y&1)p16(y>>1,rd16(a));else wr16(a,g16(y>>1));break;} case 4:{u8 v=A;A=0;alu(2,v);break;} case 5:PC=pop();IFF=IFF?1:IFF;break;
 case 6:IM=(y&3)==2?1:(y&3)==3?2:0;break; case 7:switch(y){case 0:T++;I=A;break;case 1:T++;R=A;break;case 2:T++;A=I;F=(F&CF)|SZ(A)|(IFF?PF:0);break;case 3:T++;A=R;F=(F&CF)|SZ(A)|(IFF?PF:0);break;
  case 4:{u8 v=rd(HL);T+=4;wr(HL,v>>4|A<<4);A=(A&0xF0)|(v&15);F=(F&CF)|SZ(A)|par[A];break;}case 5:{u8 v=rd(HL);T+=4;wr(HL,v<<4|(A&15));A=(A&0xF0)|(v>>4);F=(F&CF)|SZ(A)|par[A];break;}}}return;}
 if((op>>6)==2&&z<4&&y>=4){int d=(y&1)?-1:1;int rep=y>=6;switch(z){
  case 0:{u8 v=rd(HL);wr(DE,v);T+=2;SHL(HL+d);SDE(DE+d);SBC(BC-1);F=(F&(SF|ZF|CF))|(BC?PF:0);if(rep&&BC){PC-=2;T+=5;}break;}
  case 1:{u8 v=rd(HL);T+=5;u8 r=A-v;SHL(HL+d);SBC(BC-1);F=(F&CF)|SZ(r)|((A^v^r)&HF)|(BC?PF:0)|NF;if(rep&&BC&&r){PC-=2;T+=5;}break;}
  case 2:{T++;u8 v=in(BC);wr(HL,v);B--;SHL(HL+d);F=SZ(B)|NF;if(rep&&B){PC-=2;T+=5;}break;}
  case 3:{T++;u8 v=rd(HL);B--;out(BC,v);SHL(HL+d);F=SZ(B)|NF;if(rep&&B){PC-=2;T+=5;}break;}}}}
static void step(){u8 op;ixm=0;op=fetch();while(op==0xDD||op==0xFD){ixm=1;ix=op==0xDD?&IX:&IY;op=fetch();}
 int x=op>>6,y=(op>>3)&7,z=op&7;
 if(op==0xCB){cb();return;} if(op==0xED){ixm=0;ed();return;}
 if(x==1){if(op==0x76){halted=1;return;}if(y==6){u16 a=ea();wr(a,g8(z,1));}else if(z==6){u16 a=ea();s8_(y,rd(a),1);}else s8_(y,g8(z,0),0);return;}
 if(x==2){alu(y,z==6?rd(ea()):g8(z,0));return;}
 if(x==0)switch(z){
  case 0:if(y==0)return;if(y==1){u16 t=A<<8|F;A=AF_>>8;F=AF_;AF_=t;return;}if(y==2){T++;s8 d=imm();if(--B){PC+=d;T+=5;}return;}{s8 d=imm();if(y==3||cc(y-4)){PC+=d;T+=5;}}return;
  case 1:if(y&1)pHL(add16(gHL(),g16(y>>1)));else p16(y>>1,imm16());return;
  case 2:switch(y){case 0:wr(BC,A);return;case 1:A=rd(BC);return;case 2:wr(DE,A);return;case 3:A=rd(DE);return;case 4:wr16(imm16(),gHL());return;case 5:pHL(rd16(imm16()));return;case 6:wr(imm16(),A);return;case 7:A=rd(imm16());return;}
  case 3:T+=2;p16(y>>1,g16(y>>1)+((y&1)?-1:1));return;
  case 4:if(y==6){u16 a=ea();u8 v=rd(a);T++;wr(a,inc8(v));}else s8_(y,inc8(g8(y,0)),0);return;
  case 5:if(y==6){u16 a=ea();u8 v=rd(a);T++;wr(a,dec8(v));}else s8_(y,dec8(g8(y,0)),0);return;
  case 6:if(y==6){if(ixm){s8 d=imm();u8 v=imm();T+=2;wr(*ix+d,v);}else{u8 v=imm();wr(HL,v);}}else s8_(y,imm(),0);return;
  case 7:switch(y){case 0:{u8 c=A>>7;A=A<<1|c;F=(F&(SF|ZF|PF))|(A&0x28)|c;return;}case 1:{u8 c=A&1;A=A>>1|c<<7;F=(F&(SF|ZF|PF))|(A&0x28)|c;return;}
   case 2:{u8 c=A>>7;A=A<<1|(F&1);F=(F&(SF|ZF|PF))|(A&0x28)|c;return;}case 3:{u8 c=A&1;A=A>>1|(F&1)<<7;F=(F&(SF|ZF|PF))|(A&0x28)|c;return;}
   case 4:{u8 a=0,c=F&1;if((F&HF)||(A&15)>9)a=6;if(c||A>0x99){a|=0x60;c=1;}u8 r=(F&NF)?A-a:A+a;F=(F&NF)|SZ(r)|par[r]|((A^r)&HF)|c;A=r;return;}
   case 5:A=~A;F|=HF|NF;return;case 6:F=(F&(SF|ZF|PF))|(A&0x28)|CF;return;case 7:F=(F&(SF|ZF|PF))|(A&0x28)|((F&1)?HF:CF);return;}}
 switch(z){
  case 0:T++;if(cc(y))PC=pop();return;
  case 1:if(!(y&1)){u16 v=pop();int r=y>>1;if(r==3){A=v>>8;F=v;}else p16(r,v);}else switch(y>>1){case 0:PC=pop();return;case 1:{u16 t=BC;SBC(BC_);BC_=t;t=DE;SDE(DE_);DE_=t;t=HL;SHL(HL_);HL_=t;return;}case 2:PC=gHL();return;case 3:T+=2;SP=gHL();return;}return;
  case 2:{u16 a=imm16();if(cc(y))PC=a;return;}
  case 3:switch(y){case 0:PC=imm16();return;case 2:{u8 n=imm();out(A<<8|n,A);return;}case 3:{u8 n=imm();A=in(A<<8|n);return;}case 4:{u16 v=rd16(SP);T+=3;wr16(SP,gHL());pHL(v);return;}case 5:{u16 t=DE;SDE(HL);SHL(t);return;}case 6:IFF=0;return;case 7:IFF=1;eidelay=1;return;}return;
  case 4:{u16 a=imm16();if(cc(y)){push(PC);PC=a;}return;}
  case 5:if(!(y&1)){int r=y>>1;push(r==3?A<<8|F:g16(r));}else{u16 a=imm16();push(PC);PC=a;}return;
  case 6:alu(y,imm());return; case 7:push(PC);PC=y*8;return;}
}
API void reset(){memset(keys,0xFF,8);for(int i=0;i<256;i++){int p=i;p^=p>>4;p^=p>>2;p^=p>>1;par[i]=(p&1)?0:PF;}remap();T=0;beam=0;frame=0;halted=0;eidelay=0;}
API void setmap(){remap();}
API u8 peek(u16 a){return mp[a>>14][a&16383];} API void poke(u16 a,u8 v){mp[a>>14][a&16383]=v;}
// run until frame end or breakpoint; returns 1 on breakpoint
API int run(){static int skip;int n=0;
 for(;;){
  if(T>=TFRAME){catchup();T-=TFRAME;frame++;beam=0;return 0;}
  if(T<36&&IFF&&!eidelay){IFF=0;if(halted)halted=0;T+=7;push(PC);if(IM==2){u16 v=rd16(I<<8|255);PC=v;}else PC=0x38;}
  eidelay=0;
  if(halted){T+=4;continue;}
  if((PC==bp||PC==bp2)&&!(skip==PC+1)){skip=PC+1;return 1;} skip=0;
  if(profon){long long t0=T;u16 p=PC;step();prof[p]+=T-t0;}else step();
 }}
// single-step n instructions (interrupts and frame wrap ignored), recording PCs; stops when PC leaves [lo,hi]
API int trace(u16*out,int n,u16 lo,u16 hi){for(int i=0;i<n;i++){out[i]=PC;if(PC<lo||PC>hi)return i;step();}return n;}
