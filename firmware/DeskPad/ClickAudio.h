#pragma once
#include <Arduino.h>
#include <Wire.h>
#include <freertos/FreeRTOS.h>
#include <freertos/task.h>
#include <driver/i2s_std.h>
#include "AudioPulse.h"

// FNK0104B: ES8311 + active-low amplifier enable. Initialise before LGFX
// claims the shared touch/codec I2C pins, release Wire before LCD startup.
class ClickAudio {
  i2s_chan_handle_t tx=nullptr;
  bool enabled=false;
  bool ok=false;
  TaskHandle_t worker=nullptr;

  static void playbackTask(void* context){
    auto& audio=*static_cast<ClickAudio*>(context);
    static int16_t pcm[AudioPulse::maxFrames*2];
    for(;;){
      uint32_t request=0;
      if(xTaskNotifyWait(0,UINT32_MAX,&request,portMAX_DELAY)!=pdTRUE)continue;
      int style=request>>8, volume=request&0xff;
      size_t frames=AudioPulse::render(style,volume,pcm);
      const uint8_t* next=reinterpret_cast<const uint8_t*>(pcm);
      size_t remaining=frames*2*sizeof(int16_t);
      while(remaining){
        size_t written=0;
        esp_err_t result=i2s_channel_write(audio.tx,next,remaining,&written,40);
        if(!written||(result!=ESP_OK&&result!=ESP_ERR_TIMEOUT))break;
        next+=written;
        remaining-=written;
      }
    }
  }

  bool reg(uint8_t r,uint8_t v){
    Wire.beginTransmission(0x18);Wire.write(r);Wire.write(v);
    return Wire.endTransmission()==0;
  }
  void stopI2S(){
    if(tx){
      if(enabled)i2s_channel_disable(tx);
      i2s_del_channel(tx);
      tx=nullptr;
    }
    enabled=false;
  }
  bool startI2S(){
    i2s_chan_config_t channel=I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_AUTO,I2S_ROLE_MASTER);
    channel.dma_desc_num=4;
    channel.dma_frame_num=AudioPulse::dmaFrames;
    // Keep clocks and amplifier running, but transmit zeros when idle
    // instead of allowing an old DMA buffer to repeat.
    channel.auto_clear=true;
    if(i2s_new_channel(&channel,&tx,nullptr)!=ESP_OK){tx=nullptr;return false;}
    i2s_std_config_t config{};
    i2s_std_clk_config_t clk=I2S_STD_CLK_DEFAULT_CONFIG(AudioPulse::rate);
    i2s_std_slot_config_t slot=I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT,I2S_SLOT_MODE_STEREO);
    config.clk_cfg=clk;config.slot_cfg=slot;
    config.gpio_cfg.mclk=GPIO_NUM_4;
    config.gpio_cfg.bclk=GPIO_NUM_5;
    config.gpio_cfg.ws=GPIO_NUM_7;
    config.gpio_cfg.dout=GPIO_NUM_8;
    config.gpio_cfg.din=I2S_GPIO_UNUSED;
    if(i2s_channel_init_std_mode(tx,&config)!=ESP_OK){stopI2S();return false;}
    if(i2s_channel_enable(tx)!=ESP_OK){stopI2S();return false;}
    enabled=true;return true;
  }
public:
  bool ready() const{return ok;}
  void begin(){
    pinMode(1,OUTPUT);digitalWrite(1,HIGH);
    if(!startI2S())return;
    if(!Wire.begin(16,15,100000)){stopI2S();return;}
    bool result=reg(0x00,0x1f);delay(20);
    const uint8_t config[][2]={{0x00,0x00},{0x00,0x80},{0x01,0x3f},{0x02,0x00},{0x03,0x10},{0x04,0x10},{0x05,0x00},{0x06,0x03},{0x07,0x00},{0x08,0xff},{0x09,0x0c},{0x0a,0x0c},{0x0d,0x01},{0x0e,0x02},{0x12,0x00},{0x13,0x10},{0x1c,0x6a},{0x37,0x08},{0x32,0xc0}};
    if(result)for(auto &entry:config){if(!reg(entry[0],entry[1])){result=false;break;}}
    Wire.end();
    if(result)ok=xTaskCreate(playbackTask,"Slate click",4096,this,2,&worker)==pdPASS;
    if(ok)digitalWrite(1,LOW);else stopI2S();
  }
  void play(int style,int volume){
    if(!ok||style<1||style>3||volume<=0)return;
    const uint32_t request=(uint32_t(style)<<8)|uint32_t(volume>100?100:volume);
    // Keep at most one waiting click. A burst cannot build up delayed sounds.
    xTaskNotify(worker,request,eSetValueWithOverwrite);
  }
};
