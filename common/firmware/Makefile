CC      = riscv64-unknown-elf-gcc
OBJCOPY = riscv64-unknown-elf-objcopy
OBJDUMP = riscv64-unknown-elf-objdump

CFLAGS  = -march=rv32i -mabi=ilp32 -Os -Wall -Wextra -ffreestanding -nostdlib
LDFLAGS = -T link.ld -nostdlib -lgcc

SRCS = start.S main.c

all: firmware.hex firmware.lst

firmware.elf: $(SRCS) link.ld
	$(CC) $(CFLAGS) $(LDFLAGS) $(SRCS) -o $@

firmware.bin: firmware.elf
	$(OBJCOPY) -O binary $< $@

firmware.hex: firmware.bin
	python3 -c 'd=open("firmware.bin","rb").read(); d+=b"\x00"*((4-len(d)%4)%4); words=[int.from_bytes(d[i:i+4],"little") for i in range(0,len(d),4)]; words+=[0]*(4096-len(words)); open("firmware.hex","w").write("\n".join(f"{w:08x}" for w in words)+"\n")'

firmware.lst: firmware.elf
	$(OBJDUMP) -d -S $< > $@

clean:
	rm -f firmware.elf firmware.bin firmware.hex firmware.lst
