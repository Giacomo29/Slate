#pragma once
#include <Arduino.h>
#include "DisplayPower.h"
// FNK0104B, active-high backlight. No second LGFX driver on this pin.
class Backlight {
  static constexpr uint8_t PIN=45;
  bool attached=false, healthy=false;
  int requested=-1;
public:
  void begin(){pinMode(PIN,OUTPUT);digitalWrite(PIN,LOW);attached=ledcAttach(PIN,5000,8);healthy=attached;}
  void set(int p){
    p=DisplayPower::clampPercent(p);
    if(p==requested && healthy)return;
    requested=p;
    if(attached && ledcWrite(PIN,DisplayPower::duty(p))){healthy=true;return;}
    if(attached){ledcDetach(PIN);attached=false;}
    healthy=false;pinMode(PIN,OUTPUT);digitalWrite(PIN,p?HIGH:LOW);
  }
  bool ready()const{return healthy;}
  int percent()const{return healthy?requested:-1;}
  int dutyRead()const{return healthy?(int)ledcRead(PIN):-1;}
};
