#pragma once
#include <Arduino.h>
#include <esp_ota_ops.h>
#include <esp_err.h>
#include <mbedtls/sha256.h>
#include "FirmwareRoute.h"
#include "OTAChunk.h"

// The active USB/authenticated LAN session owns the update.
// SHA-256 checks integrity, not publisher identity.
class FirmwareUpdate {
  esp_ota_handle_t handle=0;const esp_partition_t* partition=nullptr;mbedtls_sha256_context sha;
  String expected,lastChunk;
  uint8_t decodedChunk[OTAChunk::binaryLimit]; // fixed buffer; not on the loop task stack
  bool lastBase64=false;
  size_t total=0,offset=0,lastPosition=0;
  uint32_t activity=0;bool running=false,recoverable=false;
  const char* reason="";const char* abortReason="";esp_err_t errorCode=ESP_OK;
  static int digit(char c){return c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:-1;}
  static String hex(const uint8_t* b,size_t n){String s;const char* h="0123456789abcdef";for(size_t i=0;i<n;i++){s+=h[b[i]>>4];s+=h[b[i]&15];}return s;}
  void clearError(){reason="";errorCode=ESP_OK;recoverable=false;}
  bool fail(const char* why,esp_err_t code=ESP_OK,bool retry=false){reason=why;errorCode=code;recoverable=retry;return false;}
public:
  bool active()const{return running;}
  size_t position()const{return offset;}
  size_t imageSize()const{return total;}
  const char* error()const{return reason;}
  const char* errorName()const{return esp_err_to_name(errorCode);}
  bool retryable()const{return recoverable;}
  void abort(const char* cause=""){
    if(running){
      if(cause[0])abortReason=cause;
      esp_ota_abort(handle);mbedtls_sha256_free(&sha);
    }
    running=false;lastChunk="";
  }
  bool begin(size_t size,const String& digest){
    clearError();
    if(running)return fail("update_busy");
    offset=0;lastChunk="";abortReason="";
    if(digest.length()!=64||size<1024)return fail("invalid_image_metadata");
    for(size_t i=0;i<digest.length();i++)if(digit(digest[i])<0)return fail("invalid_digest");
    partition=esp_ota_get_next_update_partition(nullptr);
    if(!partition)return fail("no_ota_partition");
    if(size>partition->size)return fail("image_too_large");
    esp_err_t result=esp_ota_begin(partition,size,&handle);
    if(result!=ESP_OK)return fail("ota_begin",result);
    mbedtls_sha256_init(&sha);
    if(mbedtls_sha256_starts(&sha,0)){esp_ota_abort(handle);mbedtls_sha256_free(&sha);return fail("sha256_init");}
    expected=digest;total=size;activity=millis();running=true;return true;
  }
  bool write(size_t pos,const char* data,const char* encoding="hex"){
    clearError();
    if(!running)return fail(abortReason[0]?abortReason:"update_not_active");
    bool base64=!strcmp(encoding,"base64");
    if(!base64&&strcmp(encoding,"hex")){activity=millis();return fail("invalid_chunk_encoding",ESP_OK,true);}
    // Lost ACK: only a byte-for-byte identical frame may be acknowledged twice.
    if(lastChunk.length()&&pos==lastPosition&&lastBase64==base64&&lastChunk==data){activity=millis();return true;}
    if(pos!=offset){activity=millis();return fail("unexpected_offset",ESP_OK,true);}
    size_t n=0;
    if(!OTAChunk::decode(data,base64,decodedChunk,sizeof decodedChunk,n)){
      activity=millis();return fail(base64?"invalid_chunk_base64":"invalid_chunk_hex",ESP_OK,true);
    }
    if(n>total-offset){activity=millis();return fail("invalid_chunk_length",ESP_OK,true);}
    esp_err_t result=esp_ota_write(handle,decodedChunk,n);
    if(result!=ESP_OK)return fail("flash_write",result);
    if(mbedtls_sha256_update(&sha,decodedChunk,n))return fail("sha256_update");
    lastPosition=pos;lastChunk=data;lastBase64=base64;offset+=n;activity=millis();return true;
  }
  bool finish(){
    clearError();
    if(!running)return fail(abortReason[0]?abortReason:"update_not_active");
    if(offset!=total)return fail("image_incomplete");
    uint8_t digest[32];
    if(mbedtls_sha256_finish(&sha,digest)||hex(digest,32)!=expected){abort();return fail("sha256_mismatch");}
    mbedtls_sha256_free(&sha);running=false;lastChunk="";
    esp_err_t result=esp_ota_end(handle);
    if(result!=ESP_OK)return fail("image_validation",result);
    result=esp_ota_set_boot_partition(partition);
    return result==ESP_OK ? true : fail("boot_partition",result);
  }
  void poll(bool ownerLAN,bool lanConnected){
    if(!running)return;
    const auto stop=FirmwareRoute::otaStopReason(ownerLAN,lanConnected,millis(),activity);
    if(stop==FirmwareRoute::StopReason::LanDisconnected)abort("ota_lan_disconnected");
    else if(stop==FirmwareRoute::StopReason::IdleTimeout)abort("ota_idle_timeout");
  }
};
