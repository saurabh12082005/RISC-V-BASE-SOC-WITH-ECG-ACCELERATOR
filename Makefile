# Makefile for RISC-V SoC Firmware

# Local Toolchain Path (Extracted to project folder)
TOOLCHAIN_PATH = $(CURDIR)/../riscv-toolchain/xpack-riscv-none-elf-gcc-13.2.0-2/bin/
CROSS_COMPILE = $(TOOLCHAIN_PATH)riscv-none-elf-
CC = $(CROSS_COMPILE)gcc
OBJCOPY = $(CROSS_COMPILE)objcopy
OBJDUMP = $(CROSS_COMPILE)objdump

# RV32I Architecture (no multiplication/compressed instructions in this core)
CFLAGS = -march=rv32i -mabi=ilp32 -O2 -nostdlib -ffreestanding -Wall
LDFLAGS = -T link.ld -lgcc

TARGET = firmware
SRCS = start.S main.c

all: $(TARGET).hex

$(TARGET).elf: $(SRCS) link.ld
	$(CC) $(CFLAGS) $(SRCS) -o $@ $(LDFLAGS)

$(TARGET).bin: $(TARGET).elf
	$(OBJCOPY) -O binary $< $@

$(TARGET).hex: $(TARGET).bin
	python bin2hex.py $< $@

clean:
	if exist $(TARGET).elf del /f /q $(TARGET).elf
	if exist $(TARGET).bin del /f /q $(TARGET).bin
	if exist $(TARGET).hex del /f /q $(TARGET).hex

disasm: $(TARGET).elf
	$(OBJDUMP) -D $< > $(TARGET).dis

.PHONY: all clean disasm
