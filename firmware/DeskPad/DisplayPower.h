#pragma once
#include <stdint.h>
namespace DisplayPower {
constexpr int clampPercent(int p){return p<0?0:p>100?100:p;}
constexpr int duty(int p){return (clampPercent(p)*255+50)/100;}
constexpr bool shouldIdle(int mode,bool finger,uint32_t now,uint32_t last,int seconds){return mode!=3&&!finger&&uint32_t(now-last)>=uint32_t(seconds)*1000u;}
constexpr int level(int normal,int idle,int mode,bool sleeping){return !sleeping||mode==3?normal:mode==1?0:normal<idle?normal:idle;}
}
