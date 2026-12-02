# ESP32-P4-PC User Manual (Olimex) — Markdown conversion

> Converted from `../ESP32-P4-PC-user-manual.pdf` (14 pages, Document 2.0, September 2026, www.olimex.com).
> Body text is verbatim from the PDF. Sections marked **[transcribed from schematic image]** are
> my reading of the schematic pictures embedded in the PDF — the PDF contains that information only as
> bitmaps. Check the referenced image (or the full schematic on GitHub) before relying on a detail
> marked *(uncertain)*.
>
> - `pages/page-NN.png` — every PDF page rendered whole (170 dpi)
> - `images/` — the embedded figures at native resolution

## Quick reference: GPIO assignments found in this manual

Only what the manual's figures show; the full pin map is in the GitHub schematic.

| GPIO | Function | Where |
|---|---|---|
| GPIO3 | SD card detect (`SD_DET`) | microSD |
| GPIO4 | SPI SCK | UEXT pin 9 |
| GPIO5 | SPI CSn | UEXT pin 10 |
| GPIO6 | `CODEC_PWR_DIS#` — audio codec LDO enable (4.7k pull-up to 3.3V) | Audio |
| GPIO7 | I2C SDA (shared: CSI connector, DSI connector, ES8311 codec) | CSI/DSI/Audio |
| GPIO8 | I2C SCL (shared: CSI connector, DSI connector, ES8311 codec) | CSI/DSI/Audio |
| GPIO9 | I2S DSDIN (data to codec) | Audio |
| GPIO10 | I2S LRCK | Audio |
| GPIO11 | I2S ASDOUT (data from codec) | Audio |
| GPIO12 | I2S SCLK | Audio |
| GPIO13 | I2S MCLK | Audio |
| GPIO20 | Battery charge measurement (optional, not connected by default) | Power |
| GPIO22 | I2C_SDA2 (2.2k pull-up) | UEXT pin 6 |
| GPIO23 | I2C_SCL2 (2.2k pull-up) | UEXT pin 5 |
| GPIO32 | External power (+5V-EXT) sense via divider (optional, not connected by default) | Power |
| GPIO53 | SPI TX (MOSI) | UEXT pin 8 |
| GPIO54 | SPI RX (MISO) | UEXT pin 7 |
| — | UART0_TX / UART0_RX (GPIO numbers not shown in the figure) | UEXT pins 3 / 4 |
| — | SD1_CLK, SD1_CMD, SD1_D0–D3, SD1_PWR_EN (GPIO numbers not shown in the figure) | microSD |

ES8311 codec I2C address: **0x18**.

---

## What is ESP32-P4-PC  *(PDF p.3)*

![Board photo](images/p01-board-photo.png)

[ESP32-P4-PC](https://www.olimex.com/Products/IoT/ESP32-P4/ESP32-P4-PC/open-source-hardware) is complete all in one computer based on ESP32-P4NRW32 Dual core RISC-V processor from Espressif.

The features of ESP32-P4-PC are:

- Espressif ESP32-P4NRW32 processor:
  - Dual core 400Mhz RISC-V
  - 768KB RAM
  - 32MB PSRAM
- SPI Flash external 16MB
- USB JTAG for programming and debugging
- Ethernet MACPHY and connector with POE option via [extension](https://www.olimex.com/Products/IoT/ESP32-P4/POEv3/open-source-hardware)
- Camera CSI interface
- LCD Display DSI interface
- HDMI converter and output
- Audio output 3.5mm jack
- LiPo battery charger and step up converter for LiPo battery operation
- MicroSD card
- Boot and Reset buttons
- UEXT connector
- All free GPIOs available on 0.1″ 2.54 mm 20 pin connector
- Three mounting holes 3.3mm diameter
- Dimensions: (90 x 60)mm

ESP32-P4-PC is Open Source Hardware, all CAD files and firmware are available, so people can study and modify.

**+ Important notice:** Do not place ESP32-P4-PC on metal surface when powered, nor drop metal objects on the top of the PCB! This will lead to hardware damage. Consider plastic box to avoid hardware damage.

**+ Important notice:** Most users associate ESP32 with wireless support but ESP32-P4 chip has no WIFI nor Bluetooth!

## Order codes for ESP32-P4-PC and accessories  *(PDF p.4)*

| Order code | Description |
|---|---|
| [ESP32-P4-PC](https://www.olimex.com/Products/IoT/ESP32-P4/ESP32-P4-PC/open-source-hardware) | ESP32-P4 all-in-one computer with 4 USB hosts and HDMI display |
| [CAMERA-OV5647-5MPIX](https://www.olimex.com/Products/Components/Camera/CAMERA-OV5647-5MPIX/) | MIPI CSI compatible camera |
| [MIPI-LCD2.8-640x480](https://www.olimex.com/Products/RaspberryPi/MIPI-LCD2.8-640x480/) | MIPI DSI compatible display |
| [POEv3](https://www.olimex.com/Products/IoT/ESP32-P4/POEv3/open-source-hardware) | POE module compatible with ESP32-P4-PC |
| [BOX-ESP32-P4-PC](https://www.olimex.com/Products/IoT/ESP32-P4/BOX-ESP32-P4-PC/) | Plastic box designed specifically for ESP32-P4-PC |
| [CABLE-IDC10-15CM](https://www.olimex.com/Products/Modules/Adapters/CABLE-IDC10-15cm/) | UEXT cable |
| [USB-KEYBOARD-PS2](https://www.olimex.com/Products/USB-Modules/USB-KEYBOARD-PS2/) | USB keyboard which is compatible with ESP32-P4-PC |
| [USB-CABLE-AM-USB3-C](https://www.olimex.com/Products/Components/Cables/USB-CABLE-AM-USB3-C/) | High speed, high current cable for power supply and programming |
| [CABLE-HDMI-50CM](https://www.olimex.com/Products/Components/Cables/CABLE-HDMI-50CM/) | HDMI cable |
| [UEXT modules](https://www.olimex.com/Products/Modules/) | many UEXT modules |
| [BATTERY-LiPo 1400mAh](https://www.olimex.com/Products/Power-Supply/Lipo-battery/BATTERY-LIPO1400mAh/) | LiPo battery compatible with the board |

---

# HARDWARE

## ESP32-P4-PC layout  *(PDF p.5)*

![Annotated board layout](images/p05-board-layout-annotated.png)

(Unlabelled photo: `images/p05-board-layout-raw.png`.)

**[described from image]** Board viewed from the top, with the Ethernet jack at bottom-left and USB-A stacks on the right:

| Location | Part |
|---|---|
| Top edge, far left | Audio 3.5mm jack |
| Top edge, left of centre | UEXT (2×5 boxed header) |
| Top edge, centre — upper of the two FPC connectors | Display MIPI |
| Just below it — lower of the two FPC connectors | Camera MIPI |
| Top edge, right of centre (white JST, `BAT1`) | LiPo battery |
| Right edge, upper stacked USB-A | USB 3-4 |
| Right edge, lower stacked USB-A | USB 1-2 |
| Right edge, bottom corner | USB-C (USB-Serial/JTAG + power) |
| Bottom edge, right | Micro SD card |
| Bottom edge, centre (2×10 pin header) | GPIO extension |
| Just above the GPIO header, left button | Reset button |
| Just above the GPIO header, right button | Boot button |
| Bottom edge, left of centre (white 4-pin connector) | POEv3 connector |
| Bottom-left corner | Ethernet 10/100Mb |
| Left edge, middle | HDMI |
| Centre | ESP32-P4 (large QFN); LT8912B HDMI bridge is the QFN to its left |

## UEXT connector  *(PDF p.6)*

UEXT connector stands for Universal EXTension connector and contain +3.3V, GND, I2C, SPI, UART signals.

UEXT connector can be in different shapes.

The original UEXT connector is 0.1” 2.54mm step boxed plastic connector. All signals are with 3.3V levels.

Olimex has developed number of [MODULES](https://www.olimex.com/Products/Modules/) with this connector. There are temperature, humidity, pressure, magnetic field, light sensors. Modules with LCDs, LED matrix, Relays, Bluetooth, Zigbee, WiFi, GSM, GPS, RFID, RTC, EKG, sensors and etc.

### ESP32-P4-PC UEXT connector

![UEXT schematic](images/p06-uext-schematic.png)

**[transcribed from schematic image]** `UEXT1` (P-B-V-10-LF, 2×5):

| Pin | Signal | Pin | Signal |
|---|---|---|---|
| 1 | +3.3V | 2 | GND |
| 3 | UART0_TX | 4 | UART0_RX |
| 5 | GPIO23 / I2C_SCL2 | 6 | GPIO22 / I2C_SDA2 |
| 7 | GPIO54 \ SPI_RX (MISO) | 8 | GPIO53 \ SPI_TX (MOSI) |
| 9 | GPIO4 \ SPI_SCK (CLK) | 10 | GPIO5 \ SPI_CSn (CS#) |

I2C pull-ups on board: R92 2.2k (GPIO23/SCL2 → +3.3V), R93 2.2k (GPIO22/SDA2 → +3.3V).

## SD-card interface  *(PDF p.7)*

The ESP32-P4-PC microSD socket is wired as a native 4-bit SD/SDMMC interface.

![SD card schematic](images/p07-sdcard-schematic.png)

**[transcribed from schematic image]** Socket `MICRO_SD1` (TFC-WPAPR-08-LF):

| Socket pin | Socket name | Net | Notes |
|---|---|---|---|
| 1 | DAT2/RES | SD1_D2 | 4.7k pull-up (RM1B) |
| 2 | CD/DAT3/CS | SD1_D3 | 4.7k pull-up (RM1A) |
| 3 | CMD/DI | SD1_CMD | 4.7k pull-up (R11) |
| 4 | VDD | SD1_VDD | switched +3.3V, see below |
| 5 | CLK/SCLK | SD1_CLK | no pull-up |
| 6 | VSS | GND | |
| 7 | DAT0/DO | SD1_D0 | 4.7k pull-up (RM1D) |
| 8 | DAT1/RES | SD1_D1 | 4.7k pull-up (RM1C) |
| 9 | card-detect switch | GPIO3 \ SD_DET | via R16 22R; 4.7k pull-up (R12) |
| 13 | card-detect switch (other side) | GND | so SD_DET presumably reads low with a card inserted *(uncertain — switch polarity not readable)* |

- All pull-ups go to `ESP_LDO_VO4`, labelled `VDDIO(1.8V/3.3V)`.
- **Card power switch:** `FET1` IRLML6402 (P-MOSFET, SOT-23) switches +3.3V → `VDD_SD` → L1 (600 Ohm ferrite, 2A) → `SD1_VDD`, with C14 47uF to GND. The gate is driven by `SD1_PWR_EN` with R3 10k pull-down to GND, so the card is **powered by default** and driving `SD1_PWR_EN` high turns the card power off (P-FET, active-low enable).
- Schematic note: "VFB/VO4: External power supply pin, outputting 0.2A current. The power consumption of microSD cards varies by manufacturer, but appears to be in the range of 66–330 mW (20–100 mA at a supply voltage of 3.3 V). Specifications from TwinMos technologies list a maximum of 149 mW (45 mA) during transfer."

## HDMI  *(PDF p.7)*

HDMI is possible due to LT8912B(QFN64) converter. HDMI and external MIPI-DSI are not independent displays. They share the ESP32-P4’s same DSI clock/data lanes. Users should normally select either the onboard HDMI bridge or an external DSI panel. Simultaneous independent output is not possible.

HDMI is video-only. No audio on the HDMI connector.

The maximum possible resolution for the HDMI output is:

- 1920×1080 at 30 Hz
- 1280×800 at 60 Hz

## MIPI CSI and MIPI DSI connectors  *(PDF p.8)*

**+ Important notice:** Power down the board before inserting/removing CSI or DSI ribbon cables and double check the cable-contact orientation.

**+ Important notice:** HDMI and external MIPI-DSI are shared (they use the same DSI clock/data lanes). You can use either the onboard HDMI bridge or an external DSI panel. Simultaneous independent output is not possible.

![MIPI CSI/DSI schematic](images/p08-mipi-csi-dsi-schematic.png)

**[transcribed from schematic image]** Both connectors are FPA-VZA2-15-LF, 15-pin FPC, 2 data lanes, "Raspberry Pi 1,2,3 and 4 Compatible! Replace for the TE's 1-1734248-5." Differential pairs are Zdiff=100R. Pins 16–30 of the symbol are unconnected.

| Pin | `MIPI-CSI1` (camera) | `MIPI-DSI1` (display) |
|---|---|---|
| 1 | GND | GND |
| 2 | CSI_DATA0N | DSI_DATA1N |
| 3 | CSI_DATA0P | DSI_DATA1P |
| 4 | GND | GND |
| 5 | CSI_DATA1N | DSI_CLKN |
| 6 | CSI_DATA1P | DSI_CLKP |
| 7 | GND | GND |
| 8 | CSI_CLKN | DSI_DATA0N |
| 9 | CSI_CLKP | DSI_DATA0P |
| 10 | GND | GND |
| 11 | CSI_IO0 \ Reset (R27 10k pull-up to +3.3V) | GPIO8 \ I2C_SCL |
| 12 | CSI_IO1 \ Strobe (R28 pull-up not populated) | GPIO7 \ I2C_SDA |
| 13 | GPIO8 \ I2C_SCL (R29 2.2k pull-up **not populated**) | GND |
| 14 | GPIO7 \ I2C_SDA (R30 2.2k pull-up **not populated**) | +3.3V |
| 15 | +3.3V | +3.3V |

- The camera, the DSI display and the audio codec all share the same I2C bus (GPIO8 = SCL, GPIO7 = SDA).
- Which ESP32-P4 GPIOs drive `CSI_IO0\Reset` and `CSI_IO1\Strobe` is not shown in this figure.
- Decoupling: C29 10uF + C30 100nF (CSI 3.3V), C56 10uF + C57 100nF (DSI 3.3V).

## Audio connector  *(PDF p.9)*

The audio is handled by ES8311 mono audio codec. There is 3.5mm output jack.

![Audio schematic](images/p09-audio-schematic.png)

**[transcribed from schematic image]** Codec `U8` ES8311 (QFN-20), jack `HEADSETS1` (PJ-320D).

Control / data signals:

| ESP32-P4 net | ES8311 pin | Notes |
|---|---|---|
| GPIO8 \ I2C_SCL | 1 CCLK/SCL | through FET3/FET4 (BSS138) isolation + 33R series; 2.2k pull-ups to +3.3VA on the codec side |
| GPIO7 \ I2C_SDA | 19 CDATA/SDA | same |
| GPIO13 \ I2S_MCLK | 2 MCLK | 33R series (R60) |
| GPIO12 \ I2S_SCLK | 6 SCLK/DMIC_SCL | 33R series (RM2A) |
| GPIO10 \ I2S_LRCK | 8 LRCK | 33R series (RM2C) |
| GPIO9 \ I2S_DSDIN | 9 DSDIN | 33R series (RM2D) — playback data, ESP → codec |
| GPIO11 \ I2S_ASDOUT | 7 ASDOUT | 33R series (RM2B) — capture data, codec → ESP |
| GPIO6 \ CODEC_PWR_DIS# | — | CE of VR2 (AP1231-3.3V LDO, +5V → +3.3VA). R49 4.7k pull-up to +3.3V, so the codec is **powered by default**; drive GPIO6 low to cut codec power. |

- **I2C address 0x18**: CE/AD0 (pin 20) is tied low via R64 10k (R63 to +3.3VA not populated). Schematic note: "The Seven-bit Chip Address must be: 0011 00x where 'x' equals CE (input pin: 1 being connected to supply and 0 being connected to ground). Then, in hex format: 0x18".
- "The two FETs prevent powering the Codec when its power supply is disabled." "The transfer rate of I2C can be up to 400 kbps."
- **Output:** OUTP (pin 12) and OUTN (pin 13) are AC-coupled through C103 / C102 (22uF each) to nets HP-L (jack pin 4, "L") and HP-R (jack pin 3, "R"). Jack pin 2 = GNDA. The codec is mono, so both channels carry the same programme *(uncertain which of OUTP/OUTN lands on L vs R; if so the two channels are opposite polarity)*.
- **Microphone:** jack pin 1 (MIC) feeds the MIC1P/MIC1N inputs (pins 18/17) through C98/C97 (1uF) with a bias network from ADCVREF (R79 200R, R80/R82 2.2k, C104 1uF; R78 and R81 not populated) *(uncertain — exact bias topology hard to read)*. So a headset microphone input appears to be wired, even though the manual text only mentions output.
- Other notes on the schematic: "I2S/PCM digital serial audio port with Master or Slave mode." "DMIC is supported only in master mode." "Note 3: recommend VDDP and VDDD power supply turn on or off within 10 ms of each other; VDDD must be on when VDDA is on."

## USB-C connector  *(PDF p.10)*

USB-C is 5-V power plus the built-in USB Serial/JTAG interface. It is not another host port, has no USB-PD negotiation. It’s used for power supply, serial port programming and JTAG/debugging:

![USB-C schematic](images/p10-usbc-schematic.png)

**[transcribed from schematic image]** Connector `USB-Serial/JTAG1` (USB-C-16P-F, A40-00119-A52-12):

| Connector pins | Net |
|---|---|
| VBUS (A4, B9, B4, A9) | +5V_USB1 / +5V_USB |
| DN1/DN2 (A7, B7) | USB1P1_0N (Zdiff = 90R) |
| DP1/DP2 (A6, B6) | USB1P1_0P (Zdiff = 90R) |
| CC1 (A5) | R6 5.1k/1% to GND |
| CC2 (B5) | R5 5.1k/1% to GND |
| SBU1/SBU2 (A8, B8) | not connected |
| GND (A1, B12, B1, A12), SHELL | GND |

The 5.1k CC pull-downs make the board a plain 5V USB sink (device); no PD.

## Power supply  *(PDF p.11)*

ESP32-P4-PC can be powered by USB-C connector or Ethernet POE (if you have [POEv3](https://www.olimex.com/Products/IoT/ESP32-P4/POEv3/open-source-hardware) additional board attached), the USB-C connector has priority i.e. if both are present the power will be taken from the USB-C connector. The board can be also powered from 3.7V Li-Po battery attached to the BAT1 connector. The LiPo battery is used only if no other external power supply is available. In this case step up U14 powers all 5V peripherals and everything is working even when no external power supply is present.

**+ Important notice:** If not using with Olimex-made battery, double check the polarity of the connector since these are not standard, ensure “+” of battery goes to “+” of connector and “–” of battery goes to the “–” of connector!

The voltage is labeled +5V-EXT and is used to charge LiPo battery. There is an option to detect this voltage with GPIO32 via voltage divider, but it is not connected by default to keep GPIO32 free for other apps if the external power sense is not necessary.

GPIO20 can be used to measure the battery charge. By default this port is not connected so GPIO20 is free for other applications if no battery sense is necessary.

## ESP32-P4-PC schematics  *(PDF p.12)*

ESP32-P4-PC latest schematic is on [GitHub](https://github.com/OLIMEX/ESP32-P4-PC/tree/main/HARDWARE): <https://github.com/OLIMEX/ESP32-P4-PC/tree/main/HARDWARE>

(The manual does not include the full schematic, the 20-pin GPIO extension header pinout, the Ethernet PHY wiring, or the USB hub wiring — get those from the GitHub schematic.)

---

# SOFTWARE  *(PDF p.13)*

ESP32-P4-PC can be programmed with Espressif IDF or Arduino IDE.

- ESP-IDF demos: <https://github.com/OLIMEX/ESP32-P4-PC/tree/main/SOFTWARE/ESP-IDF>
- Arduino IDE demos: <https://github.com/OLIMEX/ESP32-P4-PC/tree/main/SOFTWARE/Arduino>

---

# Document revision history  *(PDF p.14)*

**Revision 2.0 September 2026**

- clarified the PoE powering
- added info about the HDMI converter
- add info about SD card and audio
- fixed links

**Revision 1.0 February 2026**
