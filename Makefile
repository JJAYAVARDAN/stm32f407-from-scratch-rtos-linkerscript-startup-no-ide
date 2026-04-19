cc=arm-none-eabi-gcc
MACH=cortex-m4
CFLAGS= -c -mcpu=$(MACH) -mthumb -mfloat-abi=soft -std=gnu11 -O0
LDFLAGS = -mcpu=$(MACH) -mthumb -mfloat-abi=soft --specs=nano.specs -T stm32_ls.ld -Wl,-Map=final.map

LDFLAGS_SH = -mcpu=$(MACH) -mthumb -mfloat-abi=soft --specs=rdimon.specs -T stm32_ls.ld -Wl,-Map=final.map

OBJCOPY := arm-none-eabi-objcopy 

semi:main.o led.o startupp_stm.o final_sh.elf syscalls.o

all:main.o led.o startupp_stm.o final.elf syscalls.o
main.o:main.c
	$(cc) $(CFLAGS) -o $@ $^
#$^ -> denotes dependency $@ -> denotes target
led.o:led.c
	$(cc) $(CFLAGS) -o $@ $^

syscalls.o:syscalls.c
	$(cc) $(CFLAGS) -o $@ $^

startupp_stm.o:startupp_stm.c 
	$(cc) $(CFLAGS) -o $@ $^


final.elf: main.o led.o startupp_stm.o syscalls.o
	$(cc) $(LDFLAGS) -o $@ $^


final_sh.elf: main.o led.o startupp_stm.o 
	$(cc) $(LDFLAGS_SH) -o $@ $^


clean:
	del /Q *.o *.elf *.map *.hex 2>nul

load:
	openocd -f board/stm32f4discovery.cfg



