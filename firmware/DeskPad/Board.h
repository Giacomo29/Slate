#pragma once
#include <LovyanGFX.hpp>
// Hardware configuration adapted from Rui Santos & Sara Santos, Random Nerd Tutorials.
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files. The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
// FNK0104B only. Pin mapping: Freenove documentation and FNK0104B hardware reference.
class DeskDisplay : public lgfx::LGFX_Device {
  lgfx::Panel_ILI9341 panel;
  lgfx::Bus_SPI spi;
  lgfx::Touch_FT5x06 touch;
public:
  DeskDisplay() {
    auto s = spi.config();
    s.spi_host=SPI2_HOST; s.spi_mode=0; s.freq_write=40000000; s.freq_read=16000000;
    s.spi_3wire=false; s.use_lock=true; s.dma_channel=SPI_DMA_CH_AUTO;
    s.pin_sclk=12; s.pin_mosi=11; s.pin_miso=13; s.pin_dc=46;
    spi.config(s); panel.setBus(&spi);
    auto p=panel.config();
    p.pin_cs=10; p.pin_rst=-1; p.pin_busy=-1; p.panel_width=240; p.panel_height=320;
    p.offset_x=0; p.offset_y=0; p.offset_rotation=2; p.readable=true;
    p.invert=true; p.rgb_order=false; p.dlen_16bit=false; p.bus_shared=false;
    panel.config(p);
    // Backlight is managed exclusively by Arduino LEDC (Backlight.h).
    auto t=touch.config(); t.x_min=239; t.x_max=0; t.y_min=319; t.y_max=0;
    t.pin_int=17; t.pin_rst=18; t.bus_shared=false; t.offset_rotation=0;
    t.i2c_port=1; t.i2c_addr=0x38; t.pin_sda=16; t.pin_scl=15; t.freq=400000;
    touch.config(t); panel.setTouch(&touch); setPanel(&panel);
  }
};
