#include <mbedtls/base64.h>
#include <algorithm>
#include <Arduino.h>
#include <ArduinoJson.h>
#include <Preferences.h>
#include <esp_heap_caps.h>
#include "Board.h"
#include "Backlight.h"
#include "Wallpaper.h"
#include "Navigation.h"
#include "ClickAudio.h"
#include "DeviceSettings.h"
#include "Glyphs.h"
#include <time.h>
#include "SecureLAN.h"
#include "FirmwareUpdate.h"
#include "FirmwareRoute.h"
#include "TouchRelease.h"
constexpr const char* SLATE_FIRMWARE_VERSION="0.6.6";
SecureLAN lan; FirmwareUpdate updater; bool hostLAN=false; uint32_t rebootAt=0;

DeskDisplay lcd;
lgfx::LGFX_Sprite headerBuffer(&lcd),widgetBuffer(&lcd),pageGlyphBuffer(&lcd);
constexpr int PAGE_GLYPH_SOURCE_SIDE=32;
bool headerBuffered=false,widgetBuffered=false,headerValid=false;
char drawnTime[16]="";
int drawnConnection=-2,drawnBattery=-3,drawnStandbyConnection=-2;
int drawnWidgets[9]={-2,-2,-2,-2,-2,-2,-2,-2,-2};
Backlight backlight;
Wallpaper wallpaper;
char settingsRevision[33]="";
Preferences prefs;
constexpr int BAT_PIN=9;
constexpr uint8_t ROTATION=1;  // 3 = opposite landscape orientation
constexpr uint32_t MUTED=0xA6ADBB;
DeviceSettings settings,pendingSettings;
uint32_t BG=0x101218,FG=0xF5F7FA;
ClickAudio audio;
uint32_t clockMillis=0,clockRemainder=0; int64_t localEpoch=0;
bool clockValid=false; int lastClockMinute=-1;
void tickClock(uint32_t now){if(!clockValid)return;uint32_t elapsed=now-clockMillis;clockMillis=now;uint64_t total=(uint64_t)clockRemainder+elapsed;localEpoch+=total/1000;clockRemainder=total%1000;}
void syncClock(int64_t epoch){if(epoch<1700000000LL||epoch>4102444800LL)return;localEpoch=epoch;clockMillis=millis();clockRemainder=0;clockValid=true;}
void formatTime(char* out,size_t n){if(!clockValid){strlcpy(out,"--:--",n);return;}time_t e=(time_t)localEpoch;struct tm t;gmtime_r(&e,&t);if(settings.hour24)snprintf(out,n,"%02d:%02d",t.tm_hour,t.tm_min);else snprintf(out,n,"%d:%02d %s",t.tm_hour%12?t.tm_hour%12:12,t.tm_min,t.tm_hour<12?"AM":"PM");}
DeviceSettings parseSettings(JsonVariantConst j){DeviceSettings d;const char* mode=j["standby"]|"clock";d.standby=!strcmp(mode,"off")?1:!strcmp(mode,"dim")?2:!strcmp(mode,"never")?3:0;
  d.timeout=constrain(j["timeout"]|60,15,1800);d.brightness=constrain(j["brightness"]|67,10,100);d.idleBrightness=constrain(j["idle_brightness"]|20,5,100);const char* sound=j["sound"]|"click";d.sound=!strcmp(sound,"off")?0:!strcmp(sound,"pop")?2:!strcmp(sound,"soft")?3:1;d.volume=constrain(j["volume"]|30,0,100);
  d.showTime=j["show_time"]|true;d.showConnection=true;d.showBattery=j["show_battery"]|true;d.showDate=j["show_date"]|true;d.hour24=j["hour24"]|true;d.showLabels=j["show_labels"]|true;d.dots=j["dots"]|true;d.quickBar=j["quick_bar"]|false;d.background=(j["background"]|0x101218u)&0xffffff;d.accent=(j["accent"]|0xF5F7FAu)&0xffffff;
  // Parse quick_bar_actions array with allowlist validation
  if(j["quick_bar_actions"].is<JsonArrayConst>()){
    for(int i=0;i<4;i++){
      const char* action=j["quick_bar_actions"][i]|"";
      if(isValidQuickAction(action)){
        // Store canonical string pointer
        if(!strcmp(action,QUICK_ACTION_NONE))d.quickBarActions[i]=QUICK_ACTION_NONE;
        else if(!strcmp(action,QUICK_ACTION_PLAY))d.quickBarActions[i]=QUICK_ACTION_PLAY;
        else if(!strcmp(action,QUICK_ACTION_MUTE))d.quickBarActions[i]=QUICK_ACTION_MUTE;
        else if(!strcmp(action,QUICK_ACTION_STANDBY))d.quickBarActions[i]=QUICK_ACTION_STANDBY;
        else if(!strcmp(action,QUICK_ACTION_HOME))d.quickBarActions[i]=QUICK_ACTION_HOME;
        else if(!strcmp(action,QUICK_ACTION_NEXT))d.quickBarActions[i]=QUICK_ACTION_NEXT;
        else if(!strcmp(action,QUICK_ACTION_PREVIOUS))d.quickBarActions[i]=QUICK_ACTION_PREVIOUS;
        else if(!strcmp(action,QUICK_ACTION_VOLUME_DOWN))d.quickBarActions[i]=QUICK_ACTION_VOLUME_DOWN;
        else if(!strcmp(action,QUICK_ACTION_VOLUME_UP))d.quickBarActions[i]=QUICK_ACTION_VOLUME_UP;
      }
      // Invalid/unknown entries keep the default from struct initialization
    }
  }
  return d;
}
void loadSettings(){String raw=prefs.getString("appearance","");if(raw.length()){JsonDocument d;if(!deserializeJson(d,raw))settings=parseSettings(d.as<JsonVariantConst>());}BG=settings.background;FG=settings.accent;}
void persistSettings(){JsonDocument d;d["standby"]=settings.standby==1?"off":settings.standby==2?"dim":settings.standby==3?"never":"clock";d["timeout"]=settings.timeout;d["brightness"]=settings.brightness;d["idle_brightness"]=settings.idleBrightness;d["sound"]=settings.sound==0?"off":settings.sound==2?"pop":settings.sound==3?"soft":"click";d["volume"]=settings.volume;d["show_time"]=settings.showTime;d["show_connection"]=settings.showConnection;d["show_battery"]=settings.showBattery;d["show_date"]=settings.showDate;d["hour24"]=settings.hour24;d["show_labels"]=settings.showLabels;d["dots"]=settings.dots;d["quick_bar"]=settings.quickBar;d["background"]=BG;d["accent"]=FG;
  // Persist quick_bar_actions as array of canonical strings
  JsonArray actions=d.createNestedArray("quick_bar_actions");
  for(int i=0;i<4;i++)actions.add(settings.quickBarActions[i]);
  String raw;serializeJson(d,raw);if(raw!=prefs.getString("appearance",""))prefs.putString("appearance",raw);}

const char* ids[]={"finder","safari","terminal","music","play","next","volume_down","volume_up","mute"};
const char* labels[]={"Finder","Safari","Terminal","Music","Play / pause","Next","Volume -","Volume +","Mute"};
const char* symbols[]={"F","S",">_","M","","","","",""};
const SlateGlyph::Media factoryGlyphs[]={SlateGlyph::None,SlateGlyph::None,SlateGlyph::None,SlateGlyph::None,SlateGlyph::PlayPause,SlateGlyph::Next,SlateGlyph::VolumeDown,SlateGlyph::VolumeUp,SlateGlyph::Mute};
const uint32_t colors[]={0x275CB3,0x236A9A,0x373D49,0xA13F62,0x6246A6,0x6246A6,0x286D65,0x286D65,0x414758};
// 0 = unknown, 1 = user confirms installed, 2 = user confirms absent.
int batteryMode=0, millivolts=0, percent=-1;
bool hostOnline=false;
uint32_t lastPing=0,lastSample=0,lastTouch=0;
int active=-1; bool finger=false, sleeping=false;
TouchRelease touchRelease;
bool startupAnimating=false;
uint32_t startupStarted=0;
int startupTilesDrawn=0;
constexpr int LEGACY_ICON_SIDE=32, DETAILED_ICON_SIDE=40, LARGE_ICON_SIDE=52;
constexpr int ICON_PIXELS=LARGE_ICON_SIDE*LARGE_ICON_SIDE;
constexpr uint16_t TRANSPARENT=1;
constexpr int MAX_PAGES=DeskNav::maxPages, MAX_TILES=MAX_PAGES*DeskNav::slotsPerPage;
struct TileConfig { char label[16]; uint32_t bg; bool occupied,nativeApp; char symbol[8]; uint8_t widget,columns,rows,iconSide; SlateGlyph::Media glyph; uint16_t icon[ICON_PIXELS]; };
TileConfig fallback[9];
TileConfig *tiles=fallback, *staging=nullptr;
int pages=1, pendingPages=1, page=0, capacity=9;
int startX=0,startY=0,endX=0,endY=0; bool cancelled=false, woke=false;
char revision[33]="factory", pendingRevision[33]="";
uint64_t receivedMask=0,coveredCells=0;
char incoming[7800]; size_t used=0; bool dropping=false;
void initTiles(){for(int i=0;i<9;i++){strlcpy(tiles[i].label,labels[i],sizeof tiles[i].label);tiles[i].bg=colors[i];tiles[i].iconSide=0;tiles[i].occupied=true;tiles[i].nativeApp=i<4;tiles[i].columns=tiles[i].rows=1;tiles[i].glyph=factoryGlyphs[i];strlcpy(tiles[i].symbol,symbols[i],sizeof tiles[i].symbol);}}
int hexDigit(char c){if(c>='0'&&c<='9')return c-'0';if(c>='a'&&c<='f')return c-'a'+10;if(c>='A'&&c<='F')return c-'A'+10;return -1;}
bool validRevision(const char* r){size_t n=strlen(r);if(n!=32)return false;for(size_t i=0;i<n;i++)if(hexDigit(r[i])<0)return false;return true;}
bool decodeIcon(const char* data,const char* encoding,TileConfig& t){
  t.iconSide=0;
  const size_t size=strlen(data);
  if(!size)return true;
  const int iconSide=!strcmp(encoding,"rgb565_b64_52")?LARGE_ICON_SIDE:
                     !strcmp(encoding,"rgb565_b64")?DETAILED_ICON_SIDE:0;
  if(iconSide){
    const size_t pixels=iconSide*iconSide, bytes=pixels*2;
    if(size!=4*((bytes+2)/3))return false;
    auto* raw=reinterpret_cast<unsigned char*>(t.icon);
    size_t written=0;
    if(mbedtls_base64_decode(raw,bytes,&written,reinterpret_cast<const unsigned char*>(data),size)!=0
        ||written!=bytes)return false;
    for(size_t i=0;i<pixels;i++)t.icon[i]=uint16_t((raw[2*i]<<8)|raw[2*i+1]);
    t.iconSide=iconSide;
    return true;
  }
  constexpr int pixels=LEGACY_ICON_SIDE*LEGACY_ICON_SIDE;
  if(strcmp(encoding,"hex")||size!=pixels*4)return false;
  for(int i=0;i<pixels;i++){
    uint16_t value=0;
    for(int j=0;j<4;j++){
      int digit=hexDigit(data[i*4+j]);
      if(digit<0)return false;
      value=(value<<4)|digit;
    }
    t.icon[i]=value;
  }
  t.iconSide=LEGACY_ICON_SIDE;
  return true;
}

uint16_t color(uint32_t c){return lcd.color565(c>>16,(c>>8)&255,c&255);}
int estimatePercent(int mv){
  // Approximate open-circuit LiPo curve. Not a fuel gauge; load/charging changes readings.
  const int v[]={3300,3500,3600,3700,3800,3900,4000,4100,4200};
  const int p[]={0,5,10,20,45,65,80,92,100};
  if(mv<=v[0]) return 0;
  for(int i=1;i<9;i++) if(mv<=v[i]) return p[i-1]+(mv-v[i-1])*(p[i]-p[i-1])/(v[i]-v[i-1]);
  return 100;
}
void sampleBattery(){
  uint32_t sum=0; for(int i=0;i<16;i++) sum+=analogReadMilliVolts(BAT_PIN);
  int measured=(sum*2+8)/16;
  millivolts=millivolts? (3*millivolts+measured)/4 : measured;
  percent=(batteryMode==1 && millivolts>=2800 && millivolts<=4350)?estimatePercent(millivolts):-1;
}
template<class Surface>
void drawText(Surface& g,const char* s,int x,int y,uint32_t c,const lgfx::IFont& font=lgfx::fonts::DejaVu12){
  g.setFont(&font);g.setTextSize(1);g.setTextColor(color(c));g.setTextDatum(middle_center);g.drawString(s,x,y);
}
void textAt(const char* s,int x,int y,uint32_t c,const lgfx::IFont& font=lgfx::fonts::DejaVu12){
  drawText(lcd,s,x,y,c,font);
}
void photoRegion(int slot,int y,int h){
  const uint16_t* pixels=wallpaper.image(slot);
  if(!pixels){lcd.fillRect(0,y,320,h,color(BG));return;}
  // RGB565 little-endian numeric pixels; LovyanGFX accepts uint16_t native RGB565.
  // Wallpapers arrive as native little-endian RGB565. Explicitly identify
  // the source pixel type so LovyanGFX converts to the panel byte order.
  lcd.pushImage(0,y,320,h,reinterpret_cast<const lgfx::rgb565_t*>(pixels+y*320));
}
int visibleConnection(){return static_cast<int>(SlateGlyph::transport(hostOnline,hostLAN));}
uint32_t mixEdge(uint32_t base,uint32_t accent){
  return (((((base>>16)&255)*7+((accent>>16)&255))/8)<<16)|
         (((((base>>8)&255)*7+((accent>>8)&255))/8)<<8)|
         (((base&255)*7+(accent&255))/8);
}
int visibleBattery(){return (!settings.showBattery||batteryMode==2||(percent<0&&batteryMode!=1))?-2:percent;}
constexpr uint32_t QUICK_BAR_BG=0x151D2D;
void quickBarStatus(const char* timeText,int connection,int battery){
  lcd.startWrite();
  lcd.fillRect(7,7,44,43,color(QUICK_BAR_BG));
  if(settings.showTime){
    if(const char* period=strchr(timeText,' ')){
      char hour[6];
      snprintf(hour,sizeof hour,"%.*s",int(period-timeText),timeText);
      textAt(hour,29,12,0xF5F7FA);
      textAt(period+1,29,22,MUTED,lgfx::fonts::DejaVu9);
    }else{
      textAt(timeText,29,15,0xF5F7FA);
    }
  }
  SlateGlyph::drawTransport(lcd,static_cast<SlateGlyph::Transport>(connection),
      battery==-2?29:16,32,color(connection?0x51D399:0xA6ADBB));
  if(battery>=0){
    const uint16_t ink=color(battery<=20?0xF06A6A:0x8FF3DF);
    lcd.drawRoundRect(29,27,17,9,2,ink);
    lcd.drawFastVLine(46,29,5,ink);
    if(battery>0)lcd.fillRect(31,29,(13*battery+99)/100,5,ink);
    char percentText[8];snprintf(percentText,sizeof percentText,"%d%%",battery);
    textAt(percentText,36,43,0xF5F7FA,lgfx::fonts::DejaVu9);
  }else if(battery==-1){
    textAt("?",37,32,0xA6ADBB);
  }
  lcd.endWrite();
}
void header(){
  char timeText[16]="";
  if(settings.showTime)formatTime(timeText,sizeof timeText);
  int connection=visibleConnection(),battery=visibleBattery();
  auto draw=[&](auto& g){
    g.fillRect(0,0,320,31,color(BG));
    if(settings.showTime)drawText(g,timeText,settings.hour24?37:53,15,FG,lgfx::fonts::DejaVu18);
    SlateGlyph::drawTransport(g,static_cast<SlateGlyph::Transport>(connection),160,15,color(connection?0x51D399:0x777D88));
    g.drawFastHLine(8,30,304,color(mixEdge(BG,FG)));
    if(battery==-1)drawText(g,"BAT ?",284,15,FG);
    else if(battery>=0){
      char s[20];snprintf(s,sizeof s,"~%d%%",battery);uint32_t c=battery<=20?0xF06A6A:FG;
      drawText(g,s,265,15,c);g.drawRoundRect(289,9,24,12,2,color(c));g.fillRect(313,12,2,6,color(c));g.fillRect(291,11,20*battery/100,8,color(c));
    }
  };
  if(settings.quickBar){quickBarStatus(timeText,connection,battery);}
  else if(headerBuffered){draw(headerBuffer);headerBuffer.pushSprite(0,0);}
  else{lcd.startWrite();draw(lcd);lcd.endWrite();}
  strlcpy(drawnTime,timeText,sizeof drawnTime);drawnConnection=connection;drawnBattery=battery;headerValid=true;
}
void standbyConnection(){
  int connection=visibleConnection();
  lcd.startWrite();
  lcd.fillRoundRect(149,6,22,19,4,color(BG));
  SlateGlyph::drawTransport(lcd,static_cast<SlateGlyph::Transport>(connection),160,15,color(connection?0x51D399:0x777D88));
  lcd.endWrite();drawnStandbyConnection=connection;
}
void clockScreen(){photoRegion(1,0,240);standbyConnection();char t[16];formatTime(t,sizeof t);if(wallpaper.image(1))textAt(t,162,105,0,lgfx::fonts::FreeSansBold24pt7b);textAt(t,160,103,FG,lgfx::fonts::FreeSansBold24pt7b);
  if(settings.showDate&&clockValid){time_t e=(time_t)localEpoch;struct tm date;gmtime_r(&e,&date);char d[24];snprintf(d,sizeof d,"%02d / %02d / %04d",date.tm_mday,date.tm_mon+1,date.tm_year+1900);textAt(d,160,154,FG,lgfx::fonts::FreeSans12pt7b);}
  if(!clockValid)textAt("Collega il Mac per sincronizzare l'ora",160,156,FG);
  if(settings.showBattery&&percent>=0){char b[20];snprintf(b,sizeof b,"Batteria ~%d%%",percent);textAt(b,160,186,FG);}
  textAt("Tocca per riattivare",160,220,FG);
}
int cpuMetric=-1,ramMetric=-1,thermalMetric=-1;
int visibleWidget(int kind){return !hostOnline?-1:kind==1?cpuMetric:kind==2?ramMetric:kind==3?thermalMetric:-1;}
uint32_t keyInk(uint32_t bg){
  int brightness=299*((bg>>16)&255)+587*((bg>>8)&255)+114*(bg&255);
  return brightness>=145000?0x101419:0xFFFFFF;
}
template<class Surface>
void iconWell(Surface& g,int x,int y,int size,uint32_t base){
  g.fillSmoothRoundRect(x,y,size,size,size/4,color(base));
}
template<class Surface>
void actionGlyph(Surface& g,const char* symbol,int x,int y,uint16_t ink,uint16_t cutout){
  if(!strcmp(symbol,"BACK")){
    g.fillRoundRect(x-9,y-1,20,3,1,ink);
    g.fillTriangle(x-13,y,x-5,y-8,x-5,y+8,ink);
  }else if(!strcmp(symbol,"DIR")){
    g.fillRoundRect(x-13,y-5,26,15,3,ink);
    g.fillRoundRect(x-13,y-10,12,8,2,ink);
    g.drawFastHLine(x-10,y-2,20,cutout);
  }else if(!strcmp(symbol,"APP")||!strcmp(symbol,">_")){
    g.fillRoundRect(x-13,y-10,26,20,4,ink);
    g.fillRoundRect(x-11,y-5,22,13,2,cutout);
    g.fillCircle(x-9,y-8,1,cutout);
    g.drawLine(x-7,y-2,x-3,y+1,ink);
    g.drawLine(x-3,y+1,x-7,y+4,ink);
    g.drawFastHLine(x+1,y+4,6,ink);
  }else if(!strcmp(symbol,"WEB")){
    g.drawCircle(x,y,11,ink);g.drawCircle(x,y,10,ink);
    g.drawEllipse(x,y,5,10,ink);
    g.drawFastHLine(x-10,y,21,ink);
    g.drawFastHLine(x-8,y-5,17,ink);g.drawFastHLine(x-8,y+5,17,ink);
  }else if(!strcmp(symbol,"FILE")){
    g.fillRoundRect(x-8,y-12,16,24,3,ink);
    g.fillTriangle(x+2,y-12,x+8,y-12,x+8,y-6,cutout);
    for(int row=0;row<3;row++)g.drawFastHLine(x-4,y-3+4*row,8,cutout);
  }else if(!strcmp(symbol,"KEY")){
    g.fillRoundRect(x-14,y-8,28,16,4,ink);
    for(int row=0;row<2;row++)for(int col=0;col<5;col++){
      g.fillRoundRect(x-10+4*col,y-5+4*row,3,3,1,cutout);
    }
    g.drawFastHLine(x-6,y+4,13,cutout);
  }else if(!strcmp(symbol,"RUN")){
    g.fillTriangle(x-7,y-12,x+12,y,x-7,y+12,ink);
    g.fillCircle(x-8,y,3,ink);
  }else{
    g.setFont(&lgfx::fonts::DejaVu18);g.setTextDatum(middle_center);g.setTextColor(ink);g.setTextSize(1);
    g.drawString(symbol,x,y);
  }
}
template<class Surface>
void drawTileFace(Surface& g,const TileConfig& t,int x,int y,int width,int height,bool pressed){
  if(!t.occupied&&!t.iconSide&&!t.label[0]&&!t.symbol[0])return;
  const bool caption=settings.showLabels&&t.label[0];
  const int centerX=x+width/2;
  const bool bitmap=t.iconSide && !t.widget;
  const int availableHeight=height-(caption?(bitmap?13:15):0);
  const int iconY=y+availableHeight/2;
  const int size=t.widget?(t.rows>1?54:42):min(t.rows>1?54:50,min(width,availableHeight));
  const uint32_t base=pressed?mixEdge(t.bg,keyInk(t.bg)):t.bg;
  const uint16_t ink=color(keyInk(base));
  if(!bitmap){
    iconWell(g,centerX-size/2,iconY-size/2,size,base);
  }
  g.setTextDatum(middle_center);
  if(t.widget){
    const int n=visibleWidget(t.widget);
    const char* names[]={"OK","FAIR","HOT","CRIT"};
    char value[8];
    if(n<0)strlcpy(value,"--",sizeof value);
    else if(t.widget==3)strlcpy(value,n<4?names[n]:"--",sizeof value);
    else snprintf(value,sizeof value,"%d%%",n);
    g.setFont(strlen(value)>3?&lgfx::fonts::DejaVu12:&lgfx::fonts::DejaVu18);
    g.setTextSize(1);g.setTextColor(ink);g.drawString(value,centerX,iconY);
  }else if(bitmap){
    // Bitmap tiles can already contain their own rounded background.
    const int displaySide=min(LARGE_ICON_SIDE,min(width,availableHeight));
    if(pressed){
      iconWell(g,centerX-displaySide/2,iconY-displaySide/2,displaySide,t.nativeApp?mixEdge(BG,FG):base);
    }
    const float zoom=float(displaySide)/t.iconSide;
    g.pushImageRotateZoom(centerX,iconY,t.iconSide*0.5f,t.iconSide*0.5f,0,zoom,zoom,
                          t.iconSide,t.iconSide,reinterpret_cast<const lgfx::rgb565_t*>(t.icon),
                          lgfx::rgb565_t(TRANSPARENT));
  }else{
    const uint16_t cutout=color(base);
    auto drawGlyph=[&](auto& surface,int gx,int gy){
      if(t.glyph!=SlateGlyph::None)SlateGlyph::drawMedia(surface,t.glyph,gx,gy,ink);
      else actionGlyph(surface,t.symbol,gx,gy,ink,cutout);
    };
    if(const auto* pixels=static_cast<const lgfx::rgb565_t*>(pageGlyphBuffer.getBuffer())){
      pageGlyphBuffer.fillSprite(cutout);
      const int origin=PAGE_GLYPH_SOURCE_SIDE/2;
      drawGlyph(pageGlyphBuffer,origin,origin);
      constexpr float zoom=1.18f;
      g.pushImageRotateZoom(centerX,iconY,origin,origin,0,zoom,zoom,
                            PAGE_GLYPH_SOURCE_SIDE,PAGE_GLYPH_SOURCE_SIDE,pixels,lgfx::rgb565_t(cutout));
    }else{
      drawGlyph(g,centerX,iconY);
    }
  }
  if(caption){
    char label[sizeof t.label];
    strlcpy(label,t.label,sizeof label);
    g.setFont(&lgfx::fonts::DejaVu12);g.setTextSize(1);
    if(g.textWidth(label)>width-4){
      int prefix=int(strlen(label))-3;
      while(prefix>=0){
        strcpy(label+prefix,"...");
        if(g.textWidth(label)<=width-4)break;
        prefix--;
      }
    }
    g.setTextColor(color(0x080C16));g.drawString(label,centerX+1,y+height-6);
    g.setTextColor(color(0xF5F7FA));g.drawString(label,centerX,y+height-7);
  }
}
void tile(int i,bool pressed=false){
  const int slot=DeskNav::globalSlot(page,i);
  if(coveredCells&(1ULL<<slot))return;
  const TileConfig& t=tiles[slot];
  const auto rect=DeskNav::tileRect(i,t.columns,t.rows,settings.quickBar);
  if(t.widget&&widgetBuffered&&!settings.quickBar&&t.columns==1&&t.rows==1){
    const uint16_t* photo=wallpaper.image(0);
    if(photo){
      for(int row=0;row<rect.height;row++){
        widgetBuffer.pushImage(0,row,rect.width,1,reinterpret_cast<const lgfx::rgb565_t*>(photo+(rect.y+row)*320+rect.x));
      }
    }else{
      widgetBuffer.fillSprite(color(BG));
    }
    drawTileFace(widgetBuffer,t,0,0,rect.width,rect.height,pressed);
    widgetBuffer.pushSprite(rect.x,rect.y);
  }else{
    lcd.startWrite();
    // Clear the old face before redrawing widgets or transparent bitmaps.
    if(t.widget||t.iconSide){
      const uint16_t* photo=wallpaper.image(0);
      if(photo){
        for(int row=0;row<rect.height;row++){
          lcd.pushImage(rect.x,rect.y+row,rect.width,1,reinterpret_cast<const lgfx::rgb565_t*>(photo+(rect.y+row)*320+rect.x));
        }
      }else{
        lcd.fillRect(rect.x,rect.y,rect.width,rect.height,color(BG));
      }
    }
    drawTileFace(lcd,t,rect.x,rect.y,rect.width,rect.height,pressed);
    lcd.endWrite();
  }
  drawnWidgets[i]=t.widget?visibleWidget(t.widget):-2;
}
void refreshWidgets(){
  if(startupAnimating||finger||(sleeping&&settings.standby!=2))return;
  for(int i=0;i<9;i++){
    int kind=tiles[DeskNav::globalSlot(page,i)].widget;
    if(kind&&drawnWidgets[i]!=visibleWidget(kind))tile(i);
  }
}
void footer(const char* msg){lcd.fillRect(0,222,320,18,color(BG));textAt(msg,160,231,MUTED);}
void navigation(){
  lcd.fillRect(0,218,320,22,color(BG));
  const int leftX=settings.quickBar?77:14,center=settings.quickBar?185:160;
  uint16_t left=color(page>0?FG:0x50545A),right=color(page+1<pages?FG:0x50545A);
  for(int k=0;k<2;k++){
    lcd.drawLine(leftX+6+k,223,leftX+k,229,left);lcd.drawLine(leftX+k,229,leftX+6+k,235,left);
    lcd.drawLine(299+k,223,305+k,229,right);lcd.drawLine(305+k,229,299+k,235,right);
  }
  if(settings.dots){
    for(int i=0;i<pages;i++){
      int x=center-(pages-1)*7+i*14;
      if(i==page)lcd.fillRoundRect(x-5,227,11,5,2,color(FG));
      else lcd.fillCircle(x,229,2,color(MUTED));
    }
  }else{char s[25];snprintf(s,sizeof s,"Page %d / %d",page+1,pages);textAt(s,center,229,FG);}
}
void quickBar(){
  if(!settings.quickBar)return;
  constexpr uint32_t hues[]={0xB72766,0xB84C36,0x245CB8,0x3D4770};
  lcd.startWrite();
  lcd.fillRoundRect(3,3,52,213,13,color(QUICK_BAR_BG));

  for(int i=0;i<DeskNav::quickCount;i++){
    const auto rect=DeskNav::quickRect(i);
    const int x=rect.x+rect.width/2,y=rect.y+rect.height/2;
    const char* action=settings.quickBarActions[i];

    // "none" action: empty slot, no icon
    if(!strcmp(action,QUICK_ACTION_NONE)){
      // Draw empty well with disabled color
      iconWell(lcd,rect.x,rect.y,rect.width,0x303849);
      continue;
    }

    // Determine if action is enabled based on type
    bool enabled;
    if(!strcmp(action,QUICK_ACTION_HOME)){
      enabled=true; // Home is always enabled
    }else if(!strcmp(action,QUICK_ACTION_STANDBY)){
      enabled=settings.standby!=3; // Standby disabled if "never"
    }else{
      // Media actions require host online
      enabled=hostOnline;
    }

    const uint32_t base=enabled?hues[i]:0x303849;
    iconWell(lcd,rect.x,rect.y,rect.width,base);
    const uint16_t ink=color(enabled?0xF8FAFF:0x9FAABD);

    // Render icon based on action
    if(!strcmp(action,QUICK_ACTION_PLAY)){
      lcd.fillSmoothCircle(x,y,10,ink);
      lcd.fillTriangle(x-3,y-5,x-3,y+5,x+6,y,color(base));
    }else if(!strcmp(action,QUICK_ACTION_MUTE)){
      lcd.fillSmoothRoundRect(x-10,y-4,5,9,1,ink);
      lcd.fillTriangle(x-6,y-4,x+1,y-9,x+1,y+9,ink);
      lcd.fillTriangle(x-6,y-4,x-6,y+5,x+1,y+9,ink);
      lcd.drawWideLine(x+5,y-3,x+10,y+3,1,ink);
      lcd.drawWideLine(x+5,y+3,x+10,y-3,1,ink);
    }else if(!strcmp(action,QUICK_ACTION_STANDBY)){
      lcd.drawArc(x,y+1,10,8,303,360,ink);
      lcd.drawArc(x,y+1,10,8,0,237,ink);
      lcd.drawWideLine(x,y-10,x,y-1,1.2f,ink);
    }else if(!strcmp(action,QUICK_ACTION_HOME)){
      for(int row=0;row<2;row++)for(int col=0;col<2;col++){
        lcd.fillSmoothRoundRect(x-9+10*col,y-9+10*row,8,8,2,ink);
      }
    }else if(!strcmp(action,QUICK_ACTION_NEXT)){
      // Next: triangle pointing right with bar
      lcd.fillTriangle(x-8,y-8,x-8,y+8,x+4,y,ink);
      lcd.fillRoundRect(x+6,y-8,3,16,1,ink);
    }else if(!strcmp(action,QUICK_ACTION_PREVIOUS)){
      // Previous: triangle pointing left with bar
      lcd.fillTriangle(x+8,y-8,x+8,y+8,x-4,y,ink);
      lcd.fillRoundRect(x-9,y-8,3,16,1,ink);
    }else if(!strcmp(action,QUICK_ACTION_VOLUME_DOWN)){
      // Volume down: speaker with minus
      lcd.fillSmoothRoundRect(x-8,y-3,4,7,1,ink);
      lcd.fillTriangle(x-5,y-3,x,y-7,x,y+7,ink);
      lcd.fillTriangle(x-5,y-3,x-5,y+3,x,y+7,ink);
      lcd.drawWideLine(x+4,y,x+9,y,1.5f,ink);
    }else if(!strcmp(action,QUICK_ACTION_VOLUME_UP)){
      // Volume up: speaker with plus
      lcd.fillSmoothRoundRect(x-8,y-3,4,7,1,ink);
      lcd.fillTriangle(x-5,y-3,x,y-7,x,y+7,ink);
      lcd.fillTriangle(x-5,y-3,x-5,y+3,x,y+7,ink);
      lcd.drawWideLine(x+4,y,x+9,y,1.5f,ink);
      lcd.drawWideLine(x+6.5f,y-2.5f,x+6.5f,y+2.5f,1.5f,ink);
    }
  }
  lcd.endWrite();
}
void drawAll(){photoRegion(0,0,240);quickBar();header();for(int i=0;i<9;i++)tile(i);navigation();}
void renderPower(){
  backlight.set(DisplayPower::level(settings.brightness,settings.idleBrightness,settings.standby,sleeping));
  if(startupAnimating&&!sleeping)return;
  startupAnimating=false;
  if(!sleeping||settings.standby==2)drawAll();
  else if(settings.standby==0)clockScreen();
  else lcd.fillScreen(0);
}
void wakeDisplay(){sleeping=false;lastTouch=millis();renderPower();}
void enterStandby(){if(settings.standby==3)return;sleeping=true;renderPower();}
void applyAppearance(){BG=settings.background;FG=settings.accent;persistSettings();
  sleeping=DisplayPower::shouldIdle(settings.standby,finger,millis(),lastTouch,settings.timeout);
  renderPower();
}
void refreshHeader(){
  if(startupAnimating)return;
  if(sleeping&&settings.standby!=2){
    if(settings.standby==0 && drawnStandbyConnection!=visibleConnection())standbyConnection();
    return;
  }
  char timeText[16]="";if(settings.showTime)formatTime(timeText,sizeof timeText);
  if(!headerValid||drawnConnection!=visibleConnection())quickBar();
  if(!headerValid||strcmp(drawnTime,timeText)||drawnConnection!=visibleConnection()||drawnBattery!=visibleBattery())header();
}
void changePage(int delta){int next=DeskNav::boundedPage(page,delta,pages);if(next!=page){page=next;active=-1;drawAll();}}
int hit(int x,int y){
  for(int i=0;i<DeskNav::slotsPerPage;i++){
    const int slot=DeskNav::globalSlot(page,i);
    if(coveredCells&(1ULL<<slot))continue;
    const TileConfig& t=tiles[slot];
    if(DeskNav::tileRect(i,t.columns,t.rows,settings.quickBar).contains(x,y))return i;
  }
  return -1;
}
void sendUSBPacket(JsonDocument& d,bool ota=false){
  // Write a complete JSON frame instead of serializing byte by byte.
  // An OTA frame starts with a delimiter to recover after a partial ACK.
  String out;out.reserve(measureJson(d)+2);if(ota)out+='\n';serializeJson(d,out);out+='\n';
  Serial.write(reinterpret_cast<const uint8_t*>(out.c_str()),out.length());
}
void sendPacket(JsonDocument& d){if(hostLAN){String out;serializeJson(d,out);lan.send(out);}else if(Serial){sendUSBPacket(d);}}
void emitStatus(){
  if(!hostLAN&&!Serial) return;
  JsonDocument d; d["v"]=1; d["type"]="status"; d["firmware"]=6;d["firmware_version"]=SLATE_FIRMWARE_VERSION;d["media_glyphs"]=true;d["tile_spans"]=true;d["quick_bar_supported"]=true;d["quick_bar_actions_supported"]=true;d["icon_40"]=true;d["icon_52"]=true;d["plain_app_icons"]=true;d["wifi_retry_supported"]=true;d["ota_usb"]=true;d["ota_retry"]=true;d["ota_fast"]=true;d["ota_base64"]=true;d["settings_revision"]=settingsRevision;d["home_photo"]=wallpaper.hash(0);d["lock_photo"]=wallpaper.hash(1);d["pwm_ready"]=backlight.ready();d["brightness_applied"]=backlight.percent();d["pwm_duty"]=backlight.dutyRead();d["standby_active"]=sleeping;d["audio_ready"]=audio.ready();d["pages"]=pages;d["page"]=page;d["max_pages"]=capacity/9; d["revision"]=revision; d["battery_mv"]=millivolts;
  d["battery_mode"]=batteryMode==1?"installed":batteryMode==2?"absent":"unknown";
  if(percent>=0)d["battery_percent"]=percent;else d["battery_percent"]=nullptr;
  d["charging"]=nullptr;
  const String wifiIP=lan.ip();
  d["wifi_ip"]=wifiIP;
  d["wifi_name"]=lan.localName();
  d["wifi_state"]=lan.radioState();
  d["wifi_scan"]=lan.scanState();
  d["wifi_ssid"]=lan.checkedSSID();
  d["wifi_auth"]=lan.authenticationState();
  if(!wifiIP.isEmpty())d["wifi_rssi"]=lan.signal();
  else if(const char* reason=lan.disconnectReason();reason&&*reason)d["wifi_reason"]=reason;
  d["transport"]=hostLAN?"wifi":"usb";sendPacket(d);
}
bool runQuickAction(int x,int y,int endX,int endY){
  if(!settings.quickBar)return false;
  for(int i=0;i<DeskNav::quickCount;i++){
    const auto rect=DeskNav::quickRect(i);
    if(!rect.contains(x,y)||!rect.contains(endX,endY))continue;
    const char* action=settings.quickBarActions[i];
    // "none" action: consume tap but do nothing (no sound, no action)
    if(!strcmp(action,QUICK_ACTION_NONE)){
      return true; // Consumes the tap, returns true to prevent other handlers
    }
    if(!strcmp(action,QUICK_ACTION_STANDBY)){
      if(settings.standby!=3){enterStandby();emitStatus();}
      return true;
    }
    if(!strcmp(action,QUICK_ACTION_HOME)){
      if(page!=0)changePage(-page);
      if(hostOnline){
        JsonDocument d;d["v"]=1;d["type"]="quick_action";d["action"]="home";
        sendPacket(d);
      }
      return true;
    }
    // Media actions: play, mute, next, previous, volume_down, volume_up
    if(hostOnline){
      const char* hostAction;
      if(!strcmp(action,QUICK_ACTION_PLAY))hostAction="play";
      else if(!strcmp(action,QUICK_ACTION_MUTE))hostAction="mute";
      else if(!strcmp(action,QUICK_ACTION_NEXT))hostAction="next";
      else if(!strcmp(action,QUICK_ACTION_PREVIOUS))hostAction="previous";
      else if(!strcmp(action,QUICK_ACTION_VOLUME_DOWN))hostAction="volume_down";
      else if(!strcmp(action,QUICK_ACTION_VOLUME_UP))hostAction="volume_up";
      else hostAction="play"; // fallback
      JsonDocument d;d["v"]=1;d["type"]="quick_action";d["action"]=hostAction;
      sendPacket(d);
    }
    return true;
  }
  return false;
}
void sendTap(int i){if(!hostOnline||updater.active()||rebootAt)return;JsonDocument d;d["v"]=1;d["type"]="tap";d["slot"]=DeskNav::globalSlot(page,i);d["page"]=page;d["revision"]=revision;sendPacket(d);}
void setBatteryMode(int mode){batteryMode=mode;prefs.putUChar("battery",mode);sampleBattery();refreshHeader();emitStatus();}
void otaResponse(const char* type){JsonDocument d;d["v"]=1;d["type"]=type;d["offset"]=updater.position();
  if(!strcmp(type,"ota_error")||!strcmp(type,"ota_retry")){d["reason"]=updater.error();d["esp_error"]=updater.errorName();}
  if(hostLAN)sendPacket(d);else sendUSBPacket(d,true);
}
void photoResponse(const char* type,int slot,const char* digest){JsonDocument r;r["v"]=1;r["type"]=type;r["slot"]=slot;r["digest"]=digest;r["offset"]=wallpaper.position();sendPacket(r);}
void processLine(const char* input,bool fromLAN){
  JsonDocument d;if(deserializeJson(d,input))return;
  if((d["v"]|0)!=1)return;
  const char* type=d["type"]|"";
  if(rebootAt)return; // A verified update is awaiting reboot.
  if(!strcmp(type,"wifi_config")&&!fromLAN){if(updater.active())return;hostLAN=false;hostOnline=true;lastPing=millis();refreshHeader();bool ok=lan.configure(prefs,String(d["ssid"]|""),String(d["password"]|""),String(d["key"]|""));JsonDocument r;r["v"]=1;r["type"]="wifi_result";r["ok"]=ok;sendPacket(r);return;}
  if(!strcmp(type,"wifi_retry")&&!fromLAN){
    if(updater.active())return;
    if(lan.retrySaved(prefs))emitStatus();
    return;
  }
  if(!strcmp(type,"wifi_clear")&&!fromLAN){if(updater.active())return;lan.clear(prefs);return;}
  if(!strcmp(type,"ping")){if(updater.active()&&fromLAN!=hostLAN)return;if(fromLAN!=hostLAN){pendingRevision[0]=0;receivedMask=0;wallpaper.abort();hostLAN=fromLAN;}hostOnline=true;lastPing=millis();if(d["local_epoch"].is<int64_t>())syncClock(d["local_epoch"].as<int64_t>());if(!updater.active()){refreshHeader();emitStatus();}return;}
  if(!FirmwareRoute::accepts(hostOnline,hostLAN,fromLAN,rebootAt!=0))return;
  if(!strcmp(type,"ota_begin")){
    if(updater.active()){updater.begin(0,"");otaResponse("ota_error");return;}
    wallpaper.abort();pendingRevision[0]=0;receivedMask=0;
    if(updater.begin(d["size"]|0,String(d["sha256"]|"")))otaResponse("ota_ack");else otaResponse("ota_error");return;
  }
  if(!strcmp(type,"ota_chunk")){if(updater.write(d["offset"]|0,d["data"]|"",d["encoding"]|"hex"))otaResponse("ota_ack");else if(updater.retryable())otaResponse("ota_retry");else{updater.abort();otaResponse("ota_error");}return;}
  if(!strcmp(type,"ota_finish")){if(updater.finish()){otaResponse("ota_done");rebootAt=millis()+700;}else{updater.abort();otaResponse("ota_error");}return;}
  if(!strcmp(type,"ota_abort")){updater.abort("ota_cancelled");return;}
  if(updater.active()||rebootAt)return;
  if(!strncmp(type,"photo_",6)){
    int slot=d["slot"]|-1;const char* digest=d["digest"]|"";
    bool ok=false,done=false;
    if(!strcmp(type,"photo_begin"))ok=wallpaper.begin(slot,digest);
    else if(!strcmp(type,"photo_chunk"))ok=wallpaper.chunk(slot,digest,d["offset"]|0,d["data"]|"");
    else if(!strcmp(type,"photo_commit")){ok=wallpaper.commit(slot,digest);done=ok;}
    else if(!strcmp(type,"photo_clear")){ok=wallpaper.clear(slot);done=ok;}
    if(!ok){wallpaper.abort();photoResponse("photo_error",slot,digest);}
    else if(done){renderPower();photoResponse("photo_done",slot,digest);emitStatus();}
    else photoResponse("photo_ack",slot,digest);
    return;
  }
  if(!strcmp(type,"device_settings")){
    const char* r=d["settings_revision"]|"";
    if(!validRevision(r)||!d["settings"].is<JsonObject>())return;
    settings=parseSettings(d["settings"]);strlcpy(settingsRevision,r,sizeof settingsRevision);
    applyAppearance();
    const char* mode=d["battery"]|"keep";
    if(!strcmp(mode,"installed"))setBatteryMode(1);
    else if(!strcmp(mode,"absent"))setBatteryMode(2);
    else if(!strcmp(mode,"unknown"))setBatteryMode(0);
    emitStatus();return;
  }
  if(!strcmp(type,"standby_test")){if(!finger&&settings.standby!=3){enterStandby();emitStatus();}return;}
  if(!strcmp(type,"display_wake")){wakeDisplay();emitStatus();return;}
  if(!strcmp(type,"metrics")){
    cpuMetric=constrain(d["cpu"]|-1,-1,100);ramMetric=constrain(d["ram"]|-1,-1,100);thermalMetric=constrain(d["thermal"]|-1,-1,3);
    // Refresh changed widget values in the main loop, not every metric packet.
  }else if(!strcmp(type,"config_begin")){
    const char* r=d["revision"]|"";int n=d["pages"]|1;if(!validRevision(r)||!staging||n<1||n*9>capacity)return;
    pendingSettings=parseSettings(d["settings"]);pendingPages=n;strlcpy(pendingRevision,r,sizeof pendingRevision);receivedMask=0;
  }else if(!strcmp(type,"config_tile")){
    const char* r=d["revision"]|"";int i=d["slot"]|-1;
    if(!pendingRevision[0]||strcmp(r,pendingRevision)||i<0||i>=pendingPages*9)return;
    receivedMask &= ~(1ULL<<i);
    const char* label=d["label"]|"";const char* icon=d["icon"]|"";
    uint32_t bg=d["color"]|0x373D49u;
    if(strlen(label)>15||bg>0xFFFFFF)return;
    for(const char* c=label;*c;c++)if(*c<32||*c>126)return;
    TileConfig& t=staging[i];strlcpy(t.label,label,sizeof t.label);t.bg=bg;
    const char* kind=d["kind"]|"none";const char* widget=d["widget"]|"";
    t.occupied=strcmp(kind,"none")!=0;t.nativeApp=!strcmp(kind,"app");
    int columns=t.occupied?(d["columns"]|1):1,rows=t.occupied?(d["rows"]|1):1;
    if(!DeskNav::tileMask(i,columns,rows))return;
    t.columns=columns;t.rows=rows;
    t.widget=!strcmp(kind,"widget")?(!strcmp(widget,"cpu")?1:!strcmp(widget,"ram")?2:!strcmp(widget,"thermal")?3:0):0;
    t.glyph=!strcmp(kind,"media")?SlateGlyph::media(d["media"]|""):SlateGlyph::None;
    const char* symbol=!strcmp(kind,"app")?"APP":!strcmp(kind,"url")?"WEB":!strcmp(kind,"file")?"FILE":!strcmp(kind,"shortcut")?"KEY":!strcmp(kind,"mac_shortcut")?"RUN":!strcmp(kind,"folder")?"DIR":!strcmp(kind,"back")?"BACK":"";
    strlcpy(t.symbol,symbol,sizeof t.symbol);
    if(!decodeIcon(icon,d["icon_encoding"]|"hex",t))return;
    receivedMask |= 1ULL<<i;
  }else if(!strcmp(type,"config_commit")){
    const char* r=d["revision"]|"";
    if(!pendingRevision[0]||strcmp(r,pendingRevision)||receivedMask!=DeskNav::fullMask(pendingPages)){
      JsonDocument err;err["v"]=1;err["type"]="config_error";err["revision"]=r;
      err["reason"]=(!pendingRevision[0]||strcmp(r,pendingRevision))?"config_begin missing":"missing tiles";
      int missing=0;for(int i=0;i<pendingPages*9;i++)if(!(receivedMask&(1ULL<<i)))missing++;
      err["missing"]=missing;sendPacket(err);return;
    }
    if(!strcmp(revision,r)){pendingRevision[0]=0;receivedMask=0;emitStatus();return;}
    uint64_t occupied=0,anchors=0;
    for(int i=0;i<pendingPages*DeskNav::slotsPerPage;i++){
      const TileConfig& t=staging[i];
      if(!t.occupied)continue;
      const uint64_t mask=DeskNav::tileMask(i,t.columns,t.rows);
      if(occupied&mask){
        JsonDocument error;error["v"]=1;error["type"]="config_error";error["revision"]=r;
        error["reason"]="overlapping tiles";sendPacket(error);
        return;
      }
      occupied|=mask;
      anchors|=1ULL<<i;
    }
    coveredCells=occupied&~anchors;
    TileConfig* old=tiles;tiles=staging;staging=old;pages=pendingPages;if(page>=pages)page=0;strlcpy(revision,r,sizeof revision);
    pendingRevision[0]=0;receivedMask=0;active=-1;cancelled=true;woke=true;
    // Appearance has its own acknowledged packet; a profile change never restarts inactivity.
    renderPower();emitStatus();
  }
  else if(!strcmp(type,"battery")){
    const char* mode=d["mode"]|"";
    if(!strcmp(mode,"installed"))setBatteryMode(1);
    else if(!strcmp(mode,"absent"))setBatteryMode(2);
    else if(!strcmp(mode,"unknown"))setBatteryMode(0);
  }
}
void readSerial(){
  int budget=(updater.active()||pendingRevision[0])?sizeof(incoming):1024;
  uint8_t batch[256];
  while(budget>0){
    int available=Serial.available();
    if(available<=0)return;
    size_t requested=std::min({available,budget,int(sizeof batch)});
    size_t count=Serial.read(batch,requested);
    if(!count||count>requested)return;
    budget-=count;
    for(size_t i=0;i<count;i++){
      char c=batch[i];
      if(c=='\n'){
        if(!dropping){incoming[used]=0;processLine(incoming,false);}
        used=0;dropping=false;
      }else if(c!='\r'&&!dropping){
        if(used<sizeof(incoming)-1)incoming[used++]=c;
        else dropping=true;
      }
    }
  }
}
void drawStartupTiles(uint32_t now){
  constexpr uint32_t stepMs=75;
  constexpr uint32_t durationMs=800;
  constexpr int tileCount=6;
  const uint32_t elapsed=now-startupStarted;
  if(elapsed>=durationMs){
    startupAnimating=false;
    renderPower();
    return;
  }
  const int visible=std::min(tileCount,1+int(elapsed/stepMs));
  if(visible==startupTilesDrawn)return;
  lcd.startWrite();
  for(int i=startupTilesDrawn;i<visible;i++){
    const int x=109+(i%3)*36, y=57+(i/3)*36;
    lcd.fillRoundRect(x,y,30,30,7,color(i==4?0x8FF3DF:0x344354));
    if(i==4){
      lcd.fillTriangle(x+9,y+8,x+23,y+8,x+20,y+13,color(0x10141B));
      lcd.fillRect(x+10,y+11,10,2,color(0x10141B));
      lcd.fillTriangle(x+7,y+16,x+21,y+16,x+18,y+21,color(0x10141B));
      lcd.fillRect(x+8,y+19,10,2,color(0x10141B));
    }
  }
  lcd.endWrite();
  startupTilesDrawn=visible;
}
void setup(){
  Serial.setRxBufferSize(8192);Serial.begin(115200);pinMode(BAT_PIN,INPUT);analogReadResolution(12);analogSetPinAttenuation(BAT_PIN,ADC_11db);
  pinMode(0,INPUT_PULLUP);prefs.begin("deskpad",false);batteryMode=prefs.getUChar("battery",0);if(batteryMode>2)batteryMode=0;loadSettings();lan.begin(prefs);
  // Both buffers in PSRAM, preserving the active layout until a full commit.
  TileConfig* a=(TileConfig*)heap_caps_calloc(MAX_TILES,sizeof(TileConfig),MALLOC_CAP_SPIRAM|MALLOC_CAP_8BIT);
  TileConfig* b=(TileConfig*)heap_caps_calloc(MAX_TILES,sizeof(TileConfig),MALLOC_CAP_SPIRAM|MALLOC_CAP_8BIT);
  if(a&&b){tiles=a;staging=b;capacity=MAX_TILES;}else{if(a)free(a);if(b)free(b);static TileConfig backup[9];staging=backup;}
  initTiles();audio.begin();lcd.init();lcd.setRotation(ROTATION);
  headerBuffer.setColorDepth(16);headerBuffered=headerBuffer.createSprite(320,31)!=nullptr;
  widgetBuffer.setColorDepth(16);widgetBuffered=widgetBuffer.createSprite(98,57)!=nullptr;
  pageGlyphBuffer.setColorDepth(16);pageGlyphBuffer.createSprite(PAGE_GLYPH_SOURCE_SIDE,PAGE_GLYPH_SOURCE_SIDE);
  backlight.begin();
  sampleBattery();
  lcd.fillScreen(color(0x10141B));
  textAt("Slate",160,156,0xF5F7FA,lgfx::fonts::DejaVu24);
  lastTouch=startupStarted=millis();
  startupAnimating=true;
  drawStartupTiles(startupStarted);
  backlight.set(settings.brightness);
}
void refreshUpdateDisplay(){
  static int drawnStep=-1;
  if(updater.active()){
    startupAnimating=false;
    int step=int(20*updater.position()/updater.imageSize());
    if(step==drawnStep)return;
    if(drawnStep<0){
      backlight.set(settings.brightness);
      lcd.fillScreen(color(BG));
      textAt("Aggiornamento firmware",160,96,FG,lgfx::fonts::DejaVu18);
      lcd.drawRect(59,127,202,10,color(MUTED));
    }
    lcd.fillRect(60,128,step*10,8,color(FG));
    drawnStep=step;
  }else if(drawnStep>=0&&!rebootAt){
    drawnStep=-1;
    renderPower();
  }
}
void loop(){
  wallpaper.poll();readSerial();lan.poll([](const char* data){processLine(data,true);});updater.poll(hostLAN,lan.connected());if(rebootAt&&(int32_t)(millis()-rebootAt)>=0)ESP.restart();uint32_t now=millis();tickClock(now);
  refreshUpdateDisplay();
  if(updater.active()||rebootAt){delay(2);return;} // Pause touch, audio and standby while writing flash.
  int minute=clockValid?(int)(localEpoch/60):-1;if(minute!=lastClockMinute){lastClockMinute=minute;if(sleeping&&settings.standby==0)clockScreen();else refreshHeader();}
  if(hostOnline&&now-lastPing>6500){hostOnline=false;refreshHeader();}
  if(now-lastSample>=2000){lastSample=now;sampleBattery();refreshHeader();}
  static bool bootDown=false; static uint32_t bootStart=0; bool boot=digitalRead(0)==LOW;
  if(boot&&!bootDown){bootDown=true;bootStart=now;}
  if(!boot&&bootDown){bootDown=false;if(now-bootStart>=40){setBatteryMode((batteryMode+1)%3);wakeDisplay();}}
  lgfx::touch_point_t pts[1];bool rawDown=lcd.getTouch(pts,1)>0;
  const bool dismissStartup=startupAnimating&&rawDown;
  if(dismissStartup){
    startupAnimating=false;
    renderPower();
  }else if(startupAnimating){
    drawStartupTiles(now);
  }
  bool down=touchRelease.stableDown(rawDown,finger,millis());
  if(down&&!finger){finger=true;lastTouch=now;startX=endX=pts[0].x;startY=endY=pts[0].y;cancelled=false;woke=sleeping||dismissStartup;
    if(sleeping){wakeDisplay();active=-1;}
    else if(dismissStartup){active=-1;}
    else {active=hit(startX,startY);if(active>=0){const TileConfig& t=tiles[DeskNav::globalSlot(page,active)];if(!t.widget&&!t.iconSide&&t.glyph==SlateGlyph::None&&!t.label[0]&&!t.symbol[0])active=-1;else tile(active,true);}}
  }else if(down&&finger&&rawDown){
    endX=pts[0].x;endY=pts[0].y;
    if(abs(endX-startX)>14||abs(endY-startY)>14){cancelled=true;if(active>=0){tile(active);active=-1;}}
  }else if(!down&&finger){finger=false;lastTouch=now;
    int dx=endX-startX,dy=endY-startY;
    if(active>=0)tile(active);
    if(!woke&&touchRelease.confirmed()){
      if(DeskNav::swipe(dx,dy))changePage(DeskNav::swipe(dx,dy));
      else if(!cancelled&&startY>=218){
        if(settings.quickBar?startX>=61&&startX<113:startX<65)changePage(-1);
        else if(startX>255)changePage(1);
      }
      else if(!cancelled&&runQuickAction(startX,startY,endX,endY)){audio.play(settings.sound,settings.volume);}
      else if(!cancelled&&active>=0&&!tiles[DeskNav::globalSlot(page,active)].widget){sendTap(active);audio.play(settings.sound,settings.volume);}
    }
    active=-1;
  }
  refreshWidgets();
  if(!sleeping&&DisplayPower::shouldIdle(settings.standby,finger,millis(),lastTouch,settings.timeout)){enterStandby();emitStatus();}
  delay(12);
}
