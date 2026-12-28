#include <cassert>
#include "../firmware/DeskPad/FirmwareRoute.h"
int main() {
  using namespace FirmwareRoute;
  for(int online=0;online<2;++online)
    for(int owner=0;owner<2;++owner)
      for(int source=0;source<2;++source)
        for(int reboot=0;reboot<2;++reboot)
          assert(accepts(online,owner,source,reboot)==(online && owner==source && !reboot));
  assert(linkAlive(false,false,true));
  assert(!linkAlive(false,true,false));
  assert(linkAlive(true,true,false));
  assert(!linkAlive(true,false,true));
  using R=StopReason;
  assert(otaStopReason(false,false,1000,0)==R::None);
  assert(otaStopReason(false,true,29999,0)==R::None);
  assert(otaStopReason(false,false,30000,0)==R::IdleTimeout);
  assert(otaStopReason(true,false,100,0)==R::LanDisconnected);
  assert(otaStopReason(true,true,29999,0)==R::None);
  assert(otaStopReason(true,true,30000,0)==R::IdleTimeout);
  assert(otaStopReason(false,false,15,UINT32_MAX-10)==R::None);
  assert(otaStopReason(false,false,29989,UINT32_MAX-10)==R::IdleTimeout);
}
