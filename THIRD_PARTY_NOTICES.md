# Third-Party Notices

## Vehicle Console LCD Fonts, Theme Design & Tactile Sound Formulas
- **Source**: [jimbruges/car-computer](https://github.com/jimbruges/car-computer)
- **License**: Mozilla Public License Version 2.0 (MPL-2.0)
- **Usage in RS Digital Cockpit**:
  - `assets/fonts/vehicle-lcd-matrix.ttf` and `assets/fonts/vehicle-lcd-segments.ttf` are derived from the original open-source LCD glyph artwork and `scripts/build-console-fonts.py` (extended with Spanish diacritics and UI glyphs).
  - R.S. Monitor (orange dot-matrix on charcoal/black) and Renault LCD (amber backlight inside charcoal bezel) palettes and tactile button sound synthesis parameters (`soft`, `lcd`, `chime`) are adapted from `apps/vehicle-console/assets/`.
  - Original Mozilla Public License 2.0 terms apply to covered derived font/design files. No proprietary Renault fonts, logos, or OEM assets are included.

## Android USB Serial Drivers
- **Source**: [mik3y/usb-serial-for-android](https://github.com/mik3y/usb-serial-for-android) (`v3.9.0`)
- **License**: MIT License
- **Usage in RS Digital Cockpit**:
  - Used in Android native layer (`ObdUsbSerialBridge.kt`) to communicate with USB-to-Serial OBD-II adapters (FTDI / Vgate vLinker FS USB, CH340/CH341, CP210x, PL2303, and CDC/ACM).
