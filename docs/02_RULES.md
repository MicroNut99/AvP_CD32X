# 02 - The console's rules (Mega EverDrive PRO + 32X, MD+)

Each is console-measured on the owner's hardware; where from is in docs/reference.

1. **Cart registers need RV = 1.** With the 32X on, the EverDrive PRO takes writes to 0xA130F0-FE only while RV
   (0xA15107 bit 0) is 1. With RV = 1 the cart moves to 0x000000 and leaves 0x880000, so the 68000 code that does
   it runs from work RAM. (bootcamp_12, rayman_EVERDRIVE_FINDINGS)
2. **SH2s must not read the cart while RV = 1.** They get garbage - for code, a crash. The SH2 that asks waits in
   SDRAM; the other one must not be running cart code meanwhile. (`RAMCODE` in cart.h; docs/03 section 5)
3. **The palette is written only in a blank.** The 32X keeps a CRAM write only while PEN = 1. (docs/03 section 1)
4. **The W bit (CTRL0 0x2000) only around a write to the cart's RAM**, then off again.
5. **14 MB at most: banks 0-27.** Banks 28-30 are the EverDrive's; bank 31 is the save.
6. **Saves:** the header declares save RAM, and the save goes to bank 31. (bootcamp_14_SAVING_TO_THE_SD_CARD)
7. **MD+:** a `.cue` named as the ROM beside it turns it on. 0xCD54 to 0x03F7FA opens its registers; the command
   goes to 0x03F7FE (0x11tt once, 0x12tt repeat, 0x1300 stop). Keep 0x03F7F6-0x03FFFF of bank 0 free. Never
   write 0xA12000 (it puts MD+ in its Mega-CD mode). (bootcamp_14_MD_PLUS_AND_NO_SEGA_CD, draculax_257-259)
8. **ares is not the console.** ares (MicroNut99/ares_android) uses its EverDrive model only when the header's
   `RA` entry is blanked - blank it in a test copy, never in the ROM for the console.

## docs/reference

| File | What |
|---|---|
| bootcamp_06_HARDWARE_RULES | the CD32X stack's console rules |
| bootcamp_10_EVERDRIVE_TEST, bootcamp_12_CARTRIDGE_BOOT | the EverDrive PRO with the 32X: RV, the banks |
| bootcamp_14_MD_PLUS_AND_NO_SEGA_CD | MD+ without a Sega CD |
| bootcamp_14_SAVING_TO_THE_SD_CARD, bootcamp_MegaEverDrivePro_SDCARD | saves and the SD card |
| bootcamp_ledger_40_MDPLUS | the MD+ command in the ledger |
| bootcamp_ADDENDUM_OUTRUN | OutRun's findings |
| draculax_257-259 | MD+ music from the SD card, run on the console |
| metalslug_13_EDCD, _14_FPGA_COPROCESSOR, _15_USBLOG | the EverDrive PRO from Metal Slug CD32X |
| rayman_SAVES_SEGA_CD, _EVERDRIVE_FINDINGS, _EVERDRIVE_REPLY | saves and the EverDrive from Rayman |
