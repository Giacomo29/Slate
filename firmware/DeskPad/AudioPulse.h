#pragma once
#include <stdint.h>
#include <stddef.h>
#include <math.h>

namespace AudioPulse {
constexpr int rate=16000;
constexpr int dmaFrames=128;
constexpr int maxFrames=512;
// Complete DMA blocks, including at least one full block of silence.
// Both stereo slots carry the same click. The first and last samples
// of the tone are zero, with a smooth envelope to avoid hard edges.
inline size_t render(int style,int volume,int16_t (&pcm)[maxFrames*2]){
  if(style<1||style>3||volume<=0)return 0;
  if(volume>100)volume=100;
  const int n=rate*(style==1?9:style==2?15:22)/1000;
  const int total=((n+dmaFrames+dmaFrames-1)/dmaFrames)*dmaFrames;
  const float freq=style==1?1700.f:style==2?800.f:1050.f;
  for(int i=0;i<total;i++){
    int16_t sample=0;
    if(i>0&&i<n-1){
      float u=float(i)/float(n-1);
      float window=sinf(3.14159265f*u);
      float tone=sinf(6.2831853f*freq*float(i)/rate);
      sample=int16_t(6500.f*(volume/100.f)*window*window*tone);
    }
    pcm[2*i]=pcm[2*i+1]=sample;
  }
  return size_t(total);
}
}
