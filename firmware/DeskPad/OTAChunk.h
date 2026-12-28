#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>

// Text framing remains newline-delimited JSON. Base64 encodes 3 bytes
// in 4 characters, allowing 3072 bytes in the original 4096-char limit.
// No flash write occurs until the entire chunk has been decoded.
namespace OTAChunk {
constexpr size_t textLimit=4096, hexLimit=2048, binaryLimit=3072;
inline int hexDigit(char c){return c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:-1;}
inline int b64Digit(char c){
  if(c>='A'&&c<='Z')return c-'A';
  if(c>='a'&&c<='z')return c-'a'+26;
  if(c>='0'&&c<='9')return c-'0'+52;
  if(c=='+')return 62;
  if(c=='/')return 63;
  return -1;
}
inline bool decode(const char* text,bool base64,uint8_t* output,size_t capacity,size_t& written){
  written=0;
  if(!text||!output)return false;
  size_t n=strlen(text);
  if(!n||n>textLimit)return false;
  if(!base64){
    if(n%2||n/2>hexLimit||n/2>capacity)return false;
    for(size_t i=0;i<n;i+=2){
      int a=hexDigit(text[i]),b=hexDigit(text[i+1]);
      if(a<0||b<0)return false;
      output[i/2]=uint8_t((a<<4)|b);
    }
    written=n/2;return true;
  }
  if(n%4)return false;
  size_t pos=0;
  for(size_t i=0;i<n;i+=4){
    int a=b64Digit(text[i]),b=b64Digit(text[i+1]);
    bool pad2=text[i+2]=='=',pad3=text[i+3]=='=';
    int c=pad2?0:b64Digit(text[i+2]),d=pad3?0:b64Digit(text[i+3]);
    if(a<0||b<0||c<0||d<0||(pad2&&!pad3))return false;
    if((pad2||pad3)&&i+4!=n)return false;
    if((pad2&&(b&15))||(!pad2&&pad3&&(c&3)))return false; // canonical unused bits
    size_t count=pad2?1:pad3?2:3;
    if(pos+count>capacity||pos+count>binaryLimit)return false;
    output[pos++]=uint8_t((a<<2)|(b>>4));
    if(!pad2)output[pos++]=uint8_t((b<<4)|(c>>2));
    if(!pad3)output[pos++]=uint8_t((c<<6)|d);
  }
  written=pos;return pos>0;
}
}
