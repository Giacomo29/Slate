#include "../firmware/DeskPad/Glyphs.h"
#include <cassert>
#include <set>
#include <string>
#include <vector>

// Mock LCD validates that every glyph fits its reserved layout area and is distinct.
struct MockLCD {
    int cx,cy,r;
    std::string strokes;
    MockLCD(int x,int y,int radius):cx(x),cy(y),r(radius){}
    void point(int x,int y) { assert(x>=cx-r&&x<=cx+r&&y>=cy-r&&y<=cy+r);strokes+=std::to_string(x)+","+std::to_string(y)+";"; }
    void drawLine(int x,int y,int a,int b,uint16_t) {point(x,y);point(a,b);}
    void fillTriangle(int x,int y,int a,int b,int e,int f,uint16_t) {point(x,y);point(a,b);point(e,f);}
    void fillRect(int x,int y,int w,int h,uint16_t) {point(x,y);point(x+w-1,y+h-1);}
    void fillRoundRect(int x,int y,int w,int h,int,uint16_t c) {fillRect(x,y,w,h,c);}
    void drawRoundRect(int x,int y,int w,int h,int,uint16_t c) {fillRect(x,y,w,h,c);}
    void fillCircle(int x,int y,int radius,uint16_t) {point(x-radius,y-radius);point(x+radius,y+radius);}
};
int main(){
    using namespace SlateGlyph;
    assert(media("music_next")==Next&&media("spotify_next")==Next);
    assert(media("music_prev")==Previous&&media("spotify_prev")==Previous);
    assert(media("music_play")==PlayPause&&media("spotify_play")==PlayPause);
    assert(media("volume_down")==VolumeDown&&media("volume_up")==VolumeUp&&media("mute")==Mute);
    assert(transport(false,false)==Offline&&transport(false,true)==Offline);
    assert(transport(true,false)==USB&&transport(true,true)==WiFi);
    std::set<std::string> unique;
    for(auto m : {PlayPause,Next,Previous,VolumeDown,VolumeUp,Mute}) {
        MockLCD lcd(49,19,14); drawMedia(lcd,m,49,19,65535);
        assert(!lcd.strokes.empty()); assert(unique.insert(lcd.strokes).second);
    }
    unique.clear();
    for(auto t:{Offline,USB,WiFi}) {
        MockLCD lcd(160,15,transportRadius); drawTransport(lcd,t,160,15,65535);
        assert(!lcd.strokes.empty()); assert(unique.insert(lcd.strokes).second);
    }
}
