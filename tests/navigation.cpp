#include "../firmware/DeskPad/Navigation.h"
#include <cassert>
int main(){
 using namespace DeskNav;
 for(int p=1;p<=maxPages;p++){
  uint64_t mask=0;
  for(int page=0;page<p;page++)for(int slot=0;slot<9;slot++)mask|=1ULL<<globalSlot(page,slot);
  assert(mask==fullMask(p));assert((mask & ~(1ULL<<(p*9-1)))!=fullMask(p));
 }
 assert(globalSlot(5,8)==53);
 assert(swipe(-70,4)==1); assert(swipe(70,-4)==-1);
 assert(swipe(10,0)==0);assert(swipe(50,60)==0);
 assert(boundedPage(0,-1,6)==0);assert(boundedPage(5,1,6)==5);assert(boundedPage(1,-1,6)==0);
  assert(DeskNav::tileMask(0,2,2)==0x1B);
  assert(DeskNav::tileMask(9,2,2)==(0x1BULL<<9));
  assert(DeskNav::tileMask(8,1,2)==0 && DeskNav::tileMask(2,2,1)==0);
  assert(DeskNav::tileMask(45,3,3)==(0x1FFULL<<45));
  const auto wide=DeskNav::tileRect(0,2,1);
  assert(wide.contains(110,40) && wide.contains(150,40));
  assert(!wide.contains(210,40) && !wide.contains(110,95));
  const auto tall=DeskNav::tileRect(1,1,2);
  assert(tall.contains(120,94) && tall.contains(120,120) && !tall.contains(120,154));
  const auto compact=DeskNav::tileRect(0,3,3,true);
  assert(compact.contains(61,7) && compact.contains(310,211));
  assert(!compact.contains(54,80));
  for(int i=0;i<DeskNav::quickCount;i++){
    const auto button=DeskNav::quickRect(i);
    assert(button.x+button.width<=compact.x && button.y>=50);
    assert(button.x+button.width<=320 && button.y+button.height<=218);
    if(i>0)assert(DeskNav::quickRect(i-1).y+button.height<=button.y);
  }
}
