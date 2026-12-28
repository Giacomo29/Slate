#include "../firmware/DeskPad/DisplayPower.h"
#include <cassert>
int main(){using namespace DisplayPower;
 assert(duty(0)==0 && duty(100)==255 && duty(20)==51 && duty(50)==128);
 assert(duty(-1)==0 && duty(101)==255);
 assert(level(67,20,0,true)==20);assert(level(67,20,1,true)==0);assert(level(67,20,2,true)==20);assert(level(67,20,3,true)==67);
 assert(level(10,20,2,true)==10);assert(level(67,20,0,false)==67);
 assert(!shouldIdle(0,false,14999,0,15));assert(shouldIdle(0,false,15000,0,15));assert(!shouldIdle(3,false,999999,0,15));assert(!shouldIdle(2,true,999999,0,15));
 assert(shouldIdle(2,false,10000u,0xffffd8f0u,15));
}
