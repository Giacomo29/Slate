#include <cassert>
#include <cstdlib>
#include "../firmware/DeskPad/TouchRelease.h"
#include "../firmware/DeskPad/AudioPulse.h"

int main(){
  using namespace AudioPulse;
  int16_t pcm[maxFrames*2];
  assert(render(0,100,pcm)==0);
  assert(render(1,0,pcm)==0);
  assert(render(4,100,pcm)==0);
  for(int style=1;style<=3;style++){
    for(int16_t &sample:pcm)sample=1234;
    size_t frames=render(style,100,pcm);
    const size_t n=rate*(style==1?9:style==2?15:22)/1000;
    assert(frames<=maxFrames&&frames%dmaFrames==0&&frames>=n+dmaFrames);
    assert(pcm[0]==0&&pcm[1]==0);
    int peak=0;
    for(size_t i=0;i<frames;i++){
      assert(pcm[2*i]==pcm[2*i+1]);
      int value=abs(int(pcm[2*i]));
      if(value>peak)peak=value;
      if(i>=n-1)assert(value==0);
    }
    assert(peak>4000&&peak<=6500);
    assert(render(style,10,pcm)==frames);
    for(size_t i=0;i<frames*2;i++)assert(abs(int(pcm[i]))<=650);
    assert(render(style,200,pcm)==frames);
    for(size_t i=0;i<frames*2;i++)assert(abs(int(pcm[i]))<=6500);
  }
  // Every click, including the longest style, fits between releases that
  // the touch filter can distinguish. No second audio debounce is needed.
  for(int style=1;style<=3;style++){
    assert(render(style,100,pcm)*1000 < rate*TouchRelease::releaseMs);
  }
}
