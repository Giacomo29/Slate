#pragma once
#include <stdint.h>

// Show press feedback immediately, but only dispatch a gesture after
// multiple contact samples and a continuous no-contact interval.
class TouchRelease {
  bool pending=false;
  bool valid=false;
  uint32_t since=0;
  uint32_t firstContact=0;
public:
  static constexpr uint32_t releaseMs=36;
  static constexpr uint32_t confirmMs=10;
  bool confirmed() const{return valid;}
  bool stableDown(bool rawDown,bool wasDown,uint32_t now){
    if(rawDown){
      if(!wasDown){firstContact=now;valid=false;}
      else if(uint32_t(now-firstContact)>=confirmMs)valid=true;
      pending=false;return true;
    }
    if(!wasDown){pending=false;valid=false;return false;}
    if(!pending){pending=true;since=now;return true;}
    if(uint32_t(now-since)<releaseMs)return true;
    // Preserve confirmed() until the caller processes this release.
    pending=false;return false;
  }
};
