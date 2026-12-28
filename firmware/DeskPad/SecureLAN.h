#pragma once
#include <Arduino.h>
#include <WiFi.h>
#include <atomic>
#include <ESPmDNS.h>
#include <Preferences.h>
#include <esp_system.h>
#include <mbedtls/md.h>

// Authenticated LAN transport. USB provisioning only. Frames are authenticated, not encrypted.
class SecureLAN {
  static constexpr uint16_t port=45820;
  WiFiServer server{port}; WiFiClient client;
  String secret, nonce, line; bool listening=false, dropping=false, authenticated=false;
  bool mdnsReady=false;
  IPAddress listenerIP;
  Preferences* savedSettings=nullptr;
  bool diagnosticPending=false;
  std::atomic<uint8_t> lastDisconnect{0};
  std::atomic<bool> joinedAP{false};
  enum class Scan { None, Searching, Found, Missing, Unavailable };
  Scan networkScan=Scan::None;
  String scanSSID;
  uint32_t lastMDNSAttempt=0,joinStarted=0;
  uint32_t rx=0,tx=0,lastClient=0;
  static bool equal(const String& a,const String& b){if(a.length()!=b.length())return false;unsigned char d=0;for(size_t i=0;i<a.length();i++)d|=a[i]^b[i];return d==0;}
  static String hex(const uint8_t* b,size_t n){String s;s.reserve(n*2);const char* h="0123456789abcdef";for(size_t i=0;i<n;i++){s+=h[b[i]>>4];s+=h[b[i]&15];}return s;}
  String mac(char direction,uint32_t seq,const String& payload){
    String data=String(direction)+"|"+nonce+"|"+String(seq)+"|"+payload;uint8_t digest[32];
    if(mbedtls_md_hmac(mbedtls_md_info_from_type(MBEDTLS_MD_SHA256),(const unsigned char*)secret.c_str(),secret.length(),(const unsigned char*)data.c_str(),data.length(),digest))return "";
    return hex(digest,sizeof digest);
  }
  void disconnect(){client.stop();line="";dropping=false;rx=tx=0;nonce="";authenticated=false;}
  void stopListener(){
    disconnect();
    if(listening)server.end();
    if(mdnsReady)MDNS.end();
    listening=false;mdnsReady=false;
  }
  void start(const String& ssid,const String& pass){
    stopListener();
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    lastDisconnect=0;
    joinedAP=false;
    joinStarted=millis();
    WiFi.begin(ssid.c_str(),pass.c_str());
  }
  void join(const String& ssid,const String& pass){
    scanSSID=ssid;
    networkScan=Scan::None;
    diagnosticPending=true;
    start(ssid,pass);
  }
  void scanAfterFailedJoin(){
    diagnosticPending=false;
    stopListener();
    WiFi.setAutoReconnect(false);
    WiFi.mode(WIFI_OFF);
    WiFi.mode(WIFI_STA);
    lastDisconnect=0;
    joinedAP=false;
    networkScan=Scan::Searching;
    WiFi.scanNetworks(true,true,false,120,0,scanSSID.c_str());
  }
  void finishScan(int16_t count){
    networkScan=count<0?Scan::Unavailable:Scan::Missing;
    // The scan is already filtered by the requested SSID.
    for(int16_t i=0;i<count&&i<256;i++){
      if(WiFi.SSID(i)==scanSSID){networkScan=Scan::Found;break;}
    }
    WiFi.scanDelete();
    start(scanSSID,savedSettings->getString("lan_pass",""));
  }

public:
  static bool validKey(const String& k){if(k.length()!=64)return false;for(size_t i=0;i<k.length();i++)if(!((k[i]>='0'&&k[i]<='9')||(k[i]>='a'&&k[i]<='f')))return false;return true;}
  void begin(Preferences& p){
    WiFi.onEvent([this](arduino_event_id_t event,arduino_event_info_t info){
      if(event==ARDUINO_EVENT_WIFI_STA_DISCONNECTED){
        joinedAP=false;
        lastDisconnect=info.wifi_sta_disconnected.reason;
      }
      if(event==ARDUINO_EVENT_WIFI_STA_CONNECTED||event==ARDUINO_EVENT_WIFI_STA_GOT_IP){
        joinedAP=true;
        lastDisconnect=0;
      }
    });
    savedSettings=&p;
    secret=p.getString("lan_key","");
    const String ssid=p.getString("lan_ssid","");
    if(validKey(secret)&&ssid.length())join(ssid,p.getString("lan_pass",""));
  }
  bool retrySaved(Preferences& p){
    const String ssid=p.getString("lan_ssid","");
    if(!validKey(secret)||ssid.isEmpty())return false;
    if(networkScan==Scan::Searching)return false;
    stopListener();
    WiFi.mode(WIFI_OFF);
    join(ssid,p.getString("lan_pass",""));
    return true;
  }
  bool configure(Preferences& p,const String& ssid,const String& pass,const String& key){
    if(networkScan==Scan::Searching||ssid.isEmpty()||ssid.length()>32||
       pass.length()<8||pass.length()>63||!validKey(key))return false;
    if(!p.putString("lan_ssid",ssid)||!p.putString("lan_pass",pass)||!p.putString("lan_key",key))return false;
    secret=key;
    join(ssid,pass);
    return true;
  }
  void clear(Preferences& p){
    stopListener();WiFi.disconnect(true);WiFi.scanDelete();
    diagnosticPending=false;networkScan=Scan::None;scanSSID="";secret="";
    p.remove("lan_key");p.remove("lan_ssid");p.remove("lan_pass");
  }
  bool connected(){return client.connected()&&authenticated;}
  String hostname()const{
    uint64_t id=ESP.getEfuseMac();
    char name[19];
    snprintf(name,sizeof name,"slate-%04x%08x",unsigned((id>>32)&0xffff),unsigned(id&0xffffffff));
    return String(name);
  }
  String localName(){return validKey(secret)?hostname()+".local":String();}
  const char* scanState()const{
    switch(networkScan){
      case Scan::Searching:return "searching";
      case Scan::Found:return "found";
      case Scan::Missing:return "missing";
      case Scan::Unavailable:return "unavailable";
      default:return "";
    }
  }
  const String& checkedSSID()const{return scanSSID;}
  const char* authenticationState()const{
    if(!validKey(secret)||networkScan==Scan::Searching)return "pending";
    if(joinedAP.load())return "accepted";
    switch(lastDisconnect.load()){
      case WIFI_REASON_AUTH_FAIL:return "rejected";
      case WIFI_REASON_AUTH_EXPIRE:return "timeout";
      case WIFI_REASON_4WAY_HANDSHAKE_TIMEOUT:
      case WIFI_REASON_HANDSHAKE_TIMEOUT:return "handshake_timeout";
      default:return "pending";
    }
  }
  const char* radioState(){
    if(!validKey(secret))return "unconfigured";
    switch(WiFi.status()){
      case WL_CONNECTED:return "connected";
      case WL_NO_SSID_AVAIL:return "network_missing";
      case WL_CONNECT_FAILED:return "join_failed";
      case WL_CONNECTION_LOST:return "lost";
      case WL_IDLE_STATUS:return "joining";
      default:return "disconnected";
    }
  }
  const char* disconnectReason(){
    const uint8_t reason=lastDisconnect.load();
    return reason?WiFi.STA.disconnectReasonName(static_cast<wifi_err_reason_t>(reason)):"";
  }
  int signal(){return WiFi.RSSI();}
  String ip(){return WiFi.status()==WL_CONNECTED?WiFi.localIP().toString():String("");}
  void send(const String& payload){if(!connected()||!rx||tx==UINT32_MAX)return;uint32_t n=++tx;String sig=mac('S',n,payload);if(sig.length()!=64){disconnect();return;}String out=String(n)+":"+sig+":"+payload+"\n";if(client.print(out)!=out.length())disconnect();}
  template<class Callback> void poll(Callback receive){
    if(!validKey(secret))return;
    if(networkScan==Scan::Searching){
      const int16_t result=WiFi.scanComplete();
      if(result!=WIFI_SCAN_RUNNING)finishScan(result);
      return;
    }
    if(WiFi.status()!=WL_CONNECTED){
      if(listening)stopListener();
      // Let the driver's normal connection run before interrupting it to scan.
      if(diagnosticPending&&!joinedAP.load()&&millis()-joinStarted>=15000)scanAfterFailedJoin();
      return;
    }
    diagnosticPending=false;
    const IPAddress currentIP=WiFi.localIP();
    if(listening&&currentIP!=listenerIP)stopListener();
    if(!listening){
      listenerIP=currentIP;
      server.begin();listening=true;lastMDNSAttempt=millis()-5000;
    }
    if(!mdnsReady&&millis()-lastMDNSAttempt>=5000){
      lastMDNSAttempt=millis();
      const String name=hostname();
      if(MDNS.begin(name)){
        MDNS.setInstanceName(name);
        mdnsReady=MDNS.addService("slate","tcp",port);
        if(!mdnsReady)MDNS.end();
      }
    }
    if(!client.connected()){disconnect();WiFiClient candidate=server.accept();if(candidate){client=candidate;client.setNoDelay(true);uint8_t r[16];esp_fill_random(r,sizeof r);nonce=hex(r,sizeof r);lastClient=millis();client.print("HELLO "+nonce+"\n");}}
    if(!client.connected())return;
    if(millis()-lastClient>12000){disconnect();return;}
    for(int count=0;count<3072&&client.available();count++){
      char c=client.read();if(c=='\n'){
        if(dropping){disconnect();return;}
        if(!authenticated){
          // Bind both peers' freshly generated nonces before processing signed frames.
          if(line.length()!=102||!line.startsWith("AUTH ")||line[37]!=' '){disconnect();return;}
          String peer=line.substring(5,37),sig=line.substring(38);for(size_t i=0;i<peer.length();i++)if(!((peer[i]>='0'&&peer[i]<='9')||(peer[i]>='a'&&peer[i]<='f'))){disconnect();return;}
          nonce+="|"+peer;
          if(!equal(sig,mac('A',0,""))){disconnect();return;}
          authenticated=true;lastClient=millis();line="";continue;
        }
        int a=line.indexOf(':'),b=line.indexOf(':',a+1);if(a<1||a>10||b!=a+65){disconnect();return;}
        String seq=line.substring(0,a);uint32_t n=(uint32_t)strtoul(seq.c_str(),nullptr,10);String payload=line.substring(b+1);String sig=line.substring(a+1,b);
        if(rx==UINT32_MAX||n!=rx+1||seq!=String(n)||!equal(sig,mac('C',n,payload))){disconnect();return;}
        rx=n;lastClient=millis();line="";receive(payload.c_str());
      }else if(c!='\r'){if(line.length()<7900)line+=c;else dropping=true;}
    }
  }
};
