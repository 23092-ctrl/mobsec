MCU    ?= atmega328p
F_CPU  ?= 16000000UL
PORT   ?= /dev/ttyUSB0
CFLAGS  = -mmcu=$(MCU) -DF_CPU=$(F_CPU) -Os -Wall -Wextra -std=c11

all: firmware.hex size

firmware.elf: main.c
	avr-gcc $(CFLAGS) -o $@ $^

firmware.hex: firmware.elf
	avr-objcopy -O ihex -R .eeprom $< $@

size: firmware.elf
	avr-size --format=berkeley $<

flash: firmware.hex
	avrdude -c arduino -p $(MCU) -P $(PORT) -b 115200 -U flash:w:$<

clean:
	rm -f firmware.elf firmware.hex

.PHONY: all size flash clean
