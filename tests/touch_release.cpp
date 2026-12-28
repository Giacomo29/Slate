#include <cassert>
#include "../firmware/DeskPad/TouchRelease.h"

int main(){
  TouchRelease filter;
  bool down=false;
  unsigned releases=0,gestures=0;
  auto sample=[&](bool raw,uint32_t t){
    bool next=filter.stableDown(raw,down,t);
    if(down&&!next){
      ++releases;
      if(filter.confirmed())++gestures;
    }
    down=next;
  };
  sample(true,0); assert(down&&!filter.confirmed());
  sample(false,12); assert(down);
  sample(true,24); assert(down&&filter.confirmed()&&releases==0);
  sample(false,36); sample(false,48); sample(false,60); assert(down);
  sample(false,72); assert(!down&&releases==1&&gestures==1);
  // A brief ghost contact is not a valid command.
  sample(true,75); assert(down&&!filter.confirmed());
  sample(false,87);sample(false,123);
  assert(!down&&releases==2&&gestures==1);
  // A long hold with intermittent missing reads is still one press.
  sample(true,200);
  for(uint32_t t=212;t<500;t+=24){sample(false,t);sample(true,t+12);}
  assert(down&&releases==2);
  sample(false,500);sample(false,536);assert(!down&&releases==3&&gestures==2);
  // A new deliberate tap shortly after release is still accepted.
  sample(true,548);sample(true,560);sample(false,572);sample(false,608);
  assert(!down&&gestures==3);
  // Unsigned millisecond wraparound.
  sample(true,UINT32_MAX-50);sample(true,UINT32_MAX-38);
  sample(false,UINT32_MAX-12);sample(false,5);assert(down);
  sample(false,23);assert(!down&&gestures==4);
}
