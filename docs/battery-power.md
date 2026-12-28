# Optional battery and slide switch

Slate works from USB-C without a battery or switch. This optional modification is
for the Freenove FNK0104B 2.8-inch board and the 22.8 mm
[enclosure with switch](../case/with-switch/). Check the exact board revision
and all components before assembly. The wiring below is a logical diagram,
not a connector or physical switch pinout.

## Components

| Part | Requirements |
| --- | --- |
| Battery | A protected, rechargeable **single-cell 3.7 V nominal LiPo**, compatible with the onboard charger and the maximum device current. A 403450-size cell (nominally 4 × 34 × 50 mm) is a possible physical format; confirm the complete protected pack, insulation, leads and connector actually fit. |
| Slide switch | The enclosure is modeled for the measured 23.35 mm mounting length and 18.30 mm screw-centre spacing. The switch must have a DC voltage/current rating adequate for the battery charging and peak discharge currents. Its electrical rating and physical terminal arrangement have not been verified. |
| Wiring | Correctly polarized matching two-contact battery harness; suitably rated insulated wire and insulated joints. |

<p align="center">
  <img src="images/slate-slide-switch.jpg" alt="Illustrative 3D render of a black slide switch with a two-hole mounting flange" width="48%">
  <img src="images/slate-optional-battery.jpg" alt="Illustrative 3D render of a silver pouch LiPo with two insulated leads" width="48%">
</p>

The switch rendering is based on the provided measurements and reference
photo; unmeasured geometry is illustrative. The battery rendering depicts a
generic pouch cell, not a particular battery, guaranteed capacity, connector,
or pin arrangement.

## Logical wiring

![Protected 1S LiPo positive lead through a slide switch shown open to BAT+; battery negative directly to ground; USB-C is a separate supply](images/slate-battery-wiring.svg)

The board already has its own charger and battery/USB power-selection circuit.
Use only the dedicated battery input, never a GPIO or the USB/5 V pins.

- Battery positive connects through one series on/off switch contact to the board's positive battery terminal (BAT+).
- Battery negative remains connected to the board's battery ground (BAT−/GND).
- The switch is shown open in the diagram. With a three-terminal SPDT switch, use the common contact and one throw that provide the desired ON/OFF positions. Identify the contacts with continuity testing on the completely disconnected switch, rather than assuming a physical terminal order. Insulate any unused contact.
- With USB disconnected, opening the switch disconnects the battery. With USB-C attached, the board may still operate even with the switch open. Opening the switch also disconnects the battery from the charger, so it cannot charge until the switch is closed.

This is a battery isolator, not a master switch for every power source.

## Before connecting

1. With the board and battery disconnected from all power, check the board
   manual, connector pitch and both terminal polarities on the exact hardware.
   Connector orientation and wire colours are not proof of polarity.
2. Check the switch contact continuity and its DC voltage/current rating.
   Only use components and insulation rated for the actual charging,
   operating and peak currents. Do not cut or solder directly to a pouch cell
   or work on an energized harness.
3. Check the battery manufacturer's specified charge voltage, permitted
   charge current and discharge limits against the exact board revision.
   The 2.8-inch LCDWIKI module documentation reports approximately 290 mA
   module charging current; the hardware schematic and battery data must
   agree before using that pack. The battery must be protected and suitable
   for the onboard charger. Do not use a damaged or swollen battery.
4. Print the [switch fit-test piece](../case/with-switch/Slate_test_interruttore_23_35.stl)
   first and verify actuator travel. Verify room for wires, fasteners, board
   and complete battery pack, without pinching wires, compressing a cell
   or allowing exposed contacts to touch other components. Do not force the
   cover closed. If electrical ratings or polarity are uncertain, leave
   the battery disconnected and use USB-C until they are confirmed.

## Hardware references

- [Freenove official board repository](https://github.com/Freenove/Freenove_ESP32_S3_Display)
- [Freenove 2.8-inch hardware schematic](https://github.com/Freenove/Freenove_ESP32_S3_Display/blob/main/Schematic/2.8inch_ESP32-S3_Display_Schematic.pdf)
- [LCDWIKI 2.8-inch ESP32-S3 module documentation and charging specifications](https://www.lcdwiki.com/2.8inch_ESP32-S3_Display)
- [LCDWIKI hardware user manual, §3.2(9), battery charge/discharge circuit](https://www.lcdwiki.com/res/ES3C28P/2.8inch_IPS_ESP32-S3_ES3C28P_ES3N28P_User_Manual.pdf)

The published board documentation was used to check the topology. Neither
the particular switch's contact assignment nor the pack's polarity, fit,
or charge compatibility has been physically tested.
