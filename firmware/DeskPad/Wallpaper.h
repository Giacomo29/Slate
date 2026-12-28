#pragma once
#include <Arduino.h>
#include <esp_heap_caps.h>
#include <mbedtls/sha256.h>
class Wallpaper {
  static constexpr size_t SIZE=320*240*2;
  uint16_t* images[2]={nullptr,nullptr};
  String hashes[2];
  uint8_t* staged=nullptr; int slot=-1; size_t offset=0; String expected; uint32_t touched=0;
  static int digit(char c){return c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:-1;}
public:
  const uint16_t* image(int s)const{return s>=0&&s<2?images[s]:nullptr;}
  const char* hash(int s)const{return s>=0&&s<2?hashes[s].c_str():"";}
  size_t position()const{return offset;}
  void abort(){if(staged)free(staged);staged=nullptr;slot=-1;offset=0;expected="";}
  void poll(){if(staged&&millis()-touched>25000)abort();}
  bool begin(int s,const char* digest){
    if(s<0||s>1||strlen(digest)!=64)return false;
    for(int i=0;i<64;i++)if(digit(digest[i])<0)return false;
    abort();staged=(uint8_t*)heap_caps_malloc(SIZE,MALLOC_CAP_SPIRAM|MALLOC_CAP_8BIT);if(!staged)return false;
    slot=s;expected=digest;touched=millis();return true;
  }
  bool chunk(int s,const char* digest,size_t pos,const char* data){
    if(!staged||s!=slot||expected!=digest||pos!=offset)return false;
    size_t n=strlen(data);if(!n||n>4096||n%2||offset+n/2>SIZE)return false;
    for(size_t i=0;i<n/2;i++){int a=digit(data[2*i]),b=digit(data[2*i+1]);if(a<0||b<0)return false;staged[offset+i]=(a<<4)|b;}
    offset+=n/2;touched=millis();return true;
  }
  bool commit(int s,const char* digest){
    if(!staged||s!=slot||expected!=digest||offset!=SIZE)return false;
    uint8_t result[32];if(mbedtls_sha256(staged,SIZE,result,0))return false;
    const char* h="0123456789abcdef";for(int i=0;i<32;i++)if(digest[2*i]!=h[result[i]>>4]||digest[2*i+1]!=h[result[i]&15])return false;
    free(images[s]);images[s]=(uint16_t*)staged;hashes[s]=expected;staged=nullptr;abort();return true;
  }
  bool clear(int s){if(s<0||s>1)return false;if(slot==s)abort();free(images[s]);images[s]=nullptr;hashes[s]="";return true;}
};
