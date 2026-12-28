#pragma once
#include <stdint.h>
#include <string.h>

// Quick bar action identifiers (canonical strings)
constexpr const char* QUICK_ACTION_NONE = "none";
constexpr const char* QUICK_ACTION_PLAY = "play";
constexpr const char* QUICK_ACTION_MUTE = "mute";
constexpr const char* QUICK_ACTION_STANDBY = "standby";
constexpr const char* QUICK_ACTION_HOME = "home";
constexpr const char* QUICK_ACTION_NEXT = "next";
constexpr const char* QUICK_ACTION_PREVIOUS = "previous";
constexpr const char* QUICK_ACTION_VOLUME_DOWN = "volume_down";
constexpr const char* QUICK_ACTION_VOLUME_UP = "volume_up";

// Default actions by position
constexpr const char* QUICK_BAR_DEFAULTS[4] = {
  QUICK_ACTION_PLAY, QUICK_ACTION_MUTE, QUICK_ACTION_STANDBY, QUICK_ACTION_HOME
};

// Check if a string is a valid quick bar action
inline bool isValidQuickAction(const char* action) {
  return !strcmp(action, QUICK_ACTION_NONE) ||
         !strcmp(action, QUICK_ACTION_PLAY) ||
         !strcmp(action, QUICK_ACTION_MUTE) ||
         !strcmp(action, QUICK_ACTION_STANDBY) ||
         !strcmp(action, QUICK_ACTION_HOME) ||
         !strcmp(action, QUICK_ACTION_NEXT) ||
         !strcmp(action, QUICK_ACTION_PREVIOUS) ||
         !strcmp(action, QUICK_ACTION_VOLUME_DOWN) ||
         !strcmp(action, QUICK_ACTION_VOLUME_UP);
}

struct DeviceSettings {
  int standby=0,timeout=60,brightness=67,idleBrightness=20,sound=1,volume=30;
  bool showTime=true,showConnection=true,showBattery=true,showDate=true,hour24=true,showLabels=true,dots=true,quickBar=false;
  uint32_t background=0x101218,accent=0xF5F7FA;
  // Quick bar actions: 4 slots, each a canonical action string
  const char* quickBarActions[4] = {
    QUICK_ACTION_PLAY, QUICK_ACTION_MUTE, QUICK_ACTION_STANDBY, QUICK_ACTION_HOME
  };
};

struct TileConfig; // Arduino automatic prototype generation
