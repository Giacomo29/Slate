#pragma once
#include <stdint.h>
#include <string.h>

// The values are local to the renderer; the wire protocol uses action names.
namespace SlateGlyph {
enum Media : uint8_t { None, PlayPause, Next, Previous, VolumeDown, VolumeUp, Mute };
enum Transport : uint8_t { Offline, USB, WiFi };
inline Media media(const char* target) {
  if (!strcmp(target,"music_next") || !strcmp(target,"spotify_next")) return Next;
  if (!strcmp(target,"music_prev") || !strcmp(target,"spotify_prev")) return Previous;
  if (!strcmp(target,"volume_down")) return VolumeDown;
  if (!strcmp(target,"volume_up")) return VolumeUp;
  if (!strcmp(target,"mute")) return Mute;
  return PlayPause;
}
inline Transport transport(bool online, bool lan) { return !online ? Offline : lan ? WiFi : USB; }

template<class Display>
void drawMedia(Display& d, Media m, int x, int y, uint16_t c) {
  // 28 x 28 visual space, centered around x/y.
  switch(m) {
    case PlayPause:
      d.fillTriangle(x-12,y-10,x-12,y+10,x+1,y,c);
      d.fillRoundRect(x+4,y-10,4,21,1,c);
      d.fillRoundRect(x+10,y-10,4,21,1,c);
      break;
    case Next:
      d.fillTriangle(x-11,y-11,x-11,y+11,x+7,y,c);
      d.fillRoundRect(x+9,y-11,4,23,1,c);
      break;
    case Previous:
      d.fillTriangle(x+11,y-11,x+11,y+11,x-7,y,c);
      d.fillRoundRect(x-13,y-11,4,23,1,c);
      break;
    case VolumeDown: case VolumeUp: case Mute:
      d.fillRoundRect(x-13,y-5,6,11,1,c);
      d.fillTriangle(x-8,y-5,x+0,y-11,x+0,y+11,c);
      d.fillTriangle(x-8,y-5,x-8,y+5,x+0,y+11,c);
      if(m==Mute) {
        d.drawLine(x+5,y-4,x+13,y+4,c); d.drawLine(x+5,y-3,x+13,y+5,c);
        d.drawLine(x+5,y+4,x+13,y-4,c); d.drawLine(x+5,y+5,x+13,y-3,c);
      } else {
        d.drawLine(x+4,y-5,x+7,y-2,c); d.drawLine(x+7,y-2,x+7,y+2,c);
        d.drawLine(x+7,y+2,x+4,y+5,c);
        if(m==VolumeUp) {
          d.drawLine(x+8,y-10,x+11,y-7,c); d.drawLine(x+11,y-7,x+13,y-3,c);
          d.drawLine(x+13,y-3,x+13,y+3,c); d.drawLine(x+13,y+3,x+11,y+7,c);
          d.drawLine(x+11,y+7,x+8,y+10,c);
        }
      }
      break;
    default: break;
  }
}
// Compact transport glyph: no more than 15 x 15 px, centered in the header.
constexpr int transportRadius=7;
template<class Display>
void drawTransport(Display& d, Transport t, int x, int y, uint16_t c) {
  if(t==USB) {
    // The supplied thunder SVG rasterized at 15 × 15, one run per row.
    d.fillRect(x-2,y-7,6,1,c);
    d.fillRect(x-2,y-6,6,1,c);
    d.fillRect(x-3,y-5,7,1,c);
    d.fillRect(x-3,y-4,6,1,c);
    d.fillRect(x-4,y-3,8,1,c);
    d.fillRect(x-4,y-2,10,1,c);
    d.fillRect(x-4,y-1,10,1,c);
    d.fillRect(x-5,y,10,1,c);
    d.fillRect(x-4,y+1,8,1,c);
    d.fillRect(x-1,y+2,4,1,c);
    d.fillRect(x-2,y+3,4,1,c);
    d.fillRect(x-2,y+4,4,1,c);
    d.fillRect(x-2,y+5,3,1,c);
    d.fillRect(x-2,y+6,2,1,c);
    d.fillRect(x-2,y+7,1,1,c);
  } else {
    // Two fine arcs and a dot rather than the previous heavy, 26px symbol.
    d.drawLine(x-7,y-3,x-4,y-6,c);
    d.drawLine(x-4,y-6,x-2,y-7,c);
    d.drawLine(x-2,y-7,x+2,y-7,c);
    d.drawLine(x+2,y-7,x+4,y-6,c);
    d.drawLine(x+4,y-6,x+7,y-3,c);
    d.drawLine(x-4,y,x-2,y-2,c);
    d.drawLine(x-2,y-2,x+2,y-2,c);
    d.drawLine(x+2,y-2,x+4,y,c);
    d.fillCircle(x,y+3,1,c);
    if(t==Offline)d.drawLine(x-7,y-7,x+7,y+7,c);
  }
}
}
