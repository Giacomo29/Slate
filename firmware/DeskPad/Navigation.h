#pragma once
#include <stdint.h>
#include <stdlib.h>
namespace DeskNav {
constexpr int maxPages=6, slotsPerPage=9;
constexpr uint64_t fullMask(int pages){return (1ULL<<(pages*slotsPerPage))-1ULL;}
constexpr int globalSlot(int page,int slot){return page*slotsPerPage+slot;}
constexpr uint64_t tileMask(int index,int columns,int rows){
  if(index<0||index>=maxPages*slotsPerPage||columns<1||rows<1)return 0;
  const int slot=index%slotsPerPage;
  if(columns>3-slot%3||rows>3-slot/3)return 0;
  uint64_t mask=0;
  for(int row=0;row<rows;row++){
    mask|=((1ULL<<columns)-1)<<(index+row*3);
  }
  return mask;
}
struct TileRect {
  int x,y,width,height;
  bool contains(int px,int py)const{return px>=x&&px<x+width&&py>=y&&py<y+height;}
};
constexpr TileRect tileRect(int slot,int columns,int rows,bool quickBar=false){
  const int step=quickBar?85:103;
  const int rowStep=quickBar?70:62;
  return {(quickBar?61:8)+(slot%3)*step,(quickBar?7:35)+(slot/3)*rowStep,
          columns*step-5,rows*rowStep-5};
}
constexpr int quickCount=4;
constexpr TileRect quickRect(int index){
  return {12,54+index*40,34,34};
}
inline int swipe(int dx,int dy){return abs(dx)>=45 && abs(dx)*2>abs(dy)*3 ? (dx<0?1:-1) : 0;}
constexpr int boundedPage(int page,int delta,int pages){return page+delta>=0 && page+delta<pages? page+delta:page;}
}
