#pragma once
#include <stdint.h>
namespace FirmwareRoute {
  constexpr bool accepts(bool online, bool ownerLAN, bool fromLAN, bool rebootPending) {
    return online && ownerLAN==fromLAN && !rebootPending;
  }
  constexpr bool linkAlive(bool ownerLAN, bool lanConnected, bool usbConnected) {
    return ownerLAN ? lanConnected : usbConnected;
  }
  enum class StopReason { None, LanDisconnected, IdleTimeout };
  constexpr uint32_t otaIdleMs=30000;
  // USB HWCDC's connection indicator can transiently be false.
  // Keep the USB update bounded by actual acknowledged progress instead.
  // A disconnected authenticated LAN session still ends immediately.
  constexpr StopReason otaStopReason(bool ownerLAN,bool lanConnected,uint32_t now,uint32_t lastActivity){
    return ownerLAN&&!lanConnected ? StopReason::LanDisconnected :
      uint32_t(now-lastActivity)>=otaIdleMs ? StopReason::IdleTimeout : StopReason::None;
  }
}
