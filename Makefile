# Pico Drone FPC examples build system

PICO_FPC_DIR ?= $(CURDIR)/third_party/pico-fpc

# Toolchain binaries
FPC ?= /Users/herux/fpcupdeluxe/fpc/bin/aarch64-darwin/ppcarm
PICOTOOL ?= /opt/homebrew/bin/picotool
FPC_RTL ?= /Users/herux/fpcupdeluxe/fpc/units/arm-embedded
ARM_TOOLCHAIN ?= /opt/arm-gnu-toolchain/bin

BUILD_DIR := build
BOOT_DIR := $(PICO_FPC_DIR)/src/boot
ARM_AS := $(ARM_TOOLCHAIN)/arm-none-eabi-as
ARM_LD := $(ARM_TOOLCHAIN)/arm-none-eabi-ld
FLASH_LINKER_SCRIPT := $(CURDIR)/linker/rp2040_flash_compat.ld
PICO_MOUNT ?= /Volumes/RPI-RP2
UPLOAD_METHOD ?= auto
FLASH_STARTUP ?= crt0
RECURSIVE_MAKE := $(MAKE) --no-print-directory

# Free Pascal unit search path
CORE_UNIT_PATH = \
	-Fu$(FPC_RTL) \
	-Fu$(PICO_FPC_DIR)/src/hardware \
	-Fu$(PICO_FPC_DIR)/src/pico \
	-Fu$(PICO_FPC_DIR)/src/wifi \
	-Fu$(CURDIR)/examples/oled_i2c

FPC_FLAGS = -Tembedded \
	-Cparmv6m \
	-O2 \
	-FD$(ARM_TOOLCHAIN) \
	-XX \
	-CX \
	$(CORE_UNIT_PATH) \
	-FE$(BUILD_DIR) \
	-FU$(BUILD_DIR)

.PHONY: build upload list_examples oled oled_flash upload_oled upload_oled_flash clean help check-pico-fpc
.SECONDARY: $(BUILD_DIR)/boot2.o $(BUILD_DIR)/crt0.o


$(BUILD_DIR)/.dir:
	@mkdir -p $(BUILD_DIR)
	@touch $@

check-pico-fpc:
	@if [ ! -d "$(PICO_FPC_DIR)" ]; then \
		echo "ERROR: pico-fpc tidak ditemukan di $(PICO_FPC_DIR)"; \
		echo "Saran: git submodule add https://github.com/herux/pico-fpc third_party/pico-fpc"; \
		exit 1; \
	fi

build: $(BUILD_DIR)/.dir check-pico-fpc
	@if [ -z "$(filter-out $@,$(MAKECMDGOALS))" ]; then \
		echo "Usage: make build <example_id|example_id_flash>"; \
		echo "Example: make build oled_i2c/oled_i2c_log"; \
		echo "Example: make build oled_i2c/oled_i2c_log_flash"; \
		exit 1; \
	fi
	@TARGET="$(filter-out $@,$(MAKECMDGOALS))"; \
	case "$$TARGET" in \
		oled) TARGET="oled_i2c/oled_i2c_log" ;; \
		oled_flash) TARGET="oled_i2c/oled_i2c_log_flash" ;; \
	esac; \
	PROGRAM="$$TARGET"; \
	MODE="ram"; \
	SOURCE_KIND="pas"; \
	case "$$PROGRAM" in \
		*_flash) MODE="flash"; PROGRAM="$${PROGRAM%_flash}" ;; \
	esac; \
	MATCHES=""; \
	if [ -f "examples/$$PROGRAM.pas" ]; then \
		MATCHES="examples/$$PROGRAM.pas"; \
		SOURCE_KIND="pas"; \
	elif [ -f "examples/$$PROGRAM.S" ]; then \
		MATCHES="examples/$$PROGRAM.S"; \
		SOURCE_KIND="asm"; \
	else \
		MATCHES="$$(find examples -type f \( -name "$$(basename "$$PROGRAM").pas" -o -name "$$(basename "$$PROGRAM").S" \))"; \
	fi; \
	COUNT="$$(printf '%s\n' "$$MATCHES" | sed '/^$$/d' | wc -l | tr -d ' ')"; \
	if [ "$$COUNT" = "0" ]; then \
		echo "Error: example $$PROGRAM.pas tidak ditemukan di folder examples/."; \
		exit 1; \
	fi; \
	if [ "$$COUNT" != "1" ]; then \
		echo "Error: identifier $$PROGRAM ambigu. Gunakan path relatif dari folder examples/:"; \
		printf '%s\n' "$$MATCHES"; \
		exit 1; \
	fi; \
	EXAMPLE_PATH="$$MATCHES"; \
	EXAMPLE_DIR="$$(dirname "$$EXAMPLE_PATH")"; \
	PROGRAM_FILE="$$(basename "$$PROGRAM")"; \
	echo "Compiling $$EXAMPLE_PATH ($$MODE mode)..."; \
	if [ "$$SOURCE_KIND" = "asm" ] && [ "$$MODE" != "flash" ]; then \
		echo "Error: assembly examples saat ini hanya didukung untuk mode flash."; \
		exit 1; \
	fi; \
	if [ "$$SOURCE_KIND" = "asm" ] && [ "$$MODE" = "flash" ]; then \
		$(RECURSIVE_MAKE) $(BUILD_DIR)/boot2.o; \
		$(ARM_AS) -mcpu=cortex-m0plus -mthumb -o $(BUILD_DIR)/$$PROGRAM_FILE.o "$$EXAMPLE_PATH"; \
		$(ARM_LD) -T $(FLASH_LINKER_SCRIPT) -o $(BUILD_DIR)/$$PROGRAM_FILE.elf \
			$(BUILD_DIR)/boot2.o $(BUILD_DIR)/$$PROGRAM_FILE.o; \
	elif [ "$$MODE" = "flash" ]; then \
		$(RECURSIVE_MAKE) $(BUILD_DIR)/boot2.o $(BUILD_DIR)/$(FLASH_STARTUP).o; \
		$(FPC) $(FPC_FLAGS) -Fu"$$EXAMPLE_DIR" \
			-k"--script=$(FLASH_LINKER_SCRIPT)" \
			-k"$(CURDIR)/$(BUILD_DIR)/boot2.o" \
			-k"$(CURDIR)/$(BUILD_DIR)/$(FLASH_STARTUP).o" \
			-k"--allow-multiple-definition" \
			-k"--noinhibit-exec" \
			"$$EXAMPLE_PATH"; \
	else \
		$(FPC) $(FPC_FLAGS) -Fu"$$EXAMPLE_DIR" \
			-k"--script=$(PICO_FPC_DIR)/rp2040_memory.ld" \
			-k"--noinhibit-exec" \
			"$$EXAMPLE_PATH"; \
	fi; \
	echo "Converting to UF2..."; \
	mkdir -p "$(BUILD_DIR)/$$(dirname "$$TARGET")"; \
	$(PICOTOOL) uf2 convert $(BUILD_DIR)/$$PROGRAM_FILE.elf $(BUILD_DIR)/$$TARGET.uf2 --family rp2040; \
	echo "Done: $(BUILD_DIR)/$$TARGET.uf2"

upload: $(BUILD_DIR)/.dir check-pico-fpc
	@TARGET="$(filter-out $@,$(MAKECMDGOALS))"; \
	if [ -z "$$TARGET" ]; then \
		echo "Usage: make upload <example_id|example_id_flash>"; \
		echo "Example: make upload oled_i2c/oled_i2c_log"; \
		echo "Example: make upload oled_i2c/oled_i2c_log_flash"; \
		exit 1; \
	fi; \
	case "$$TARGET" in \
		oled) TARGET="oled_i2c/oled_i2c_log" ;; \
		oled_flash) TARGET="oled_i2c/oled_i2c_log_flash" ;; \
	esac; \
	$(RECURSIVE_MAKE) build $$TARGET; \
	PROGRAM="$$TARGET"; \
	case "$$PROGRAM" in \
		*_flash) PROGRAM="$${PROGRAM%_flash}" ;; \
	esac; \
	PROGRAM_FILE="$$(basename "$$PROGRAM")"; \
	if [ "$(UPLOAD_METHOD)" = "picotool" ] || { [ "$(UPLOAD_METHOD)" = "auto" ] && $(PICOTOOL) info >/dev/null 2>&1; }; then \
		echo "Uploading $(BUILD_DIR)/$$PROGRAM_FILE.elf with picotool..."; \
		$(PICOTOOL) load -x -v $(BUILD_DIR)/$$PROGRAM_FILE.elf -t elf; \
		echo "Done. Pico loaded via picotool."; \
	elif [ -d "$(PICO_MOUNT)" ]; then \
		echo "Uploading $(BUILD_DIR)/$$TARGET.uf2 to $(PICO_MOUNT)..."; \
		cp $(BUILD_DIR)/$$TARGET.uf2 $(PICO_MOUNT)/; \
		sync; \
		if command -v diskutil >/dev/null 2>&1; then \
			diskutil eject "$(PICO_MOUNT)" >/dev/null 2>&1 || true; \
		fi; \
		echo "Done. Pico copy flushed and BOOTSEL volume ejected."; \
	else \
		echo "Error: Pico not found via picotool or at $(PICO_MOUNT). Hold BOOTSEL and reconnect USB."; \
		exit 1; \
	fi

list_examples:
	@find examples \( -type f -name '*.pas' -o -type f -name '*.S' \) | while read file; do \
		if [ "$${file##*.}" = "S" ] || grep -qi '^program[[:space:]]' "$$file"; then \
			echo "$$file" | sed 's#^examples/##' | sed 's#\.pas$$##'; \
		fi; \
	done | sort

oled:
	@$(RECURSIVE_MAKE) build oled_i2c_log

oled_flash:
	@$(RECURSIVE_MAKE) build oled_i2c_log_flash

upload_oled:
	@$(RECURSIVE_MAKE) upload oled_i2c_log

upload_oled_flash:
	@$(RECURSIVE_MAKE) upload oled_i2c_log_flash

$(BUILD_DIR)/boot2.o: $(BOOT_DIR)/boot2.S | $(BUILD_DIR)/.dir
	@echo "Assembling boot2..."
	$(ARM_AS) -mcpu=cortex-m0plus -mthumb -o $@ $<

$(BUILD_DIR)/crt0.o: $(BOOT_DIR)/crt0.S | $(BUILD_DIR)/.dir
	@echo "Assembling crt0..."
	$(ARM_AS) -mcpu=cortex-m0plus -mthumb -o $@ $<

clean:
	rm -rf $(BUILD_DIR)

help:
	@echo "Targets:"
	@echo "  make build <example_id>        Build example from examples/"
	@echo "  make build <example_id>_flash  Build example in FLASH mode"
	@echo "  make upload <example_id>       Build and upload RAM-mode UF2"
	@echo "  make upload <example_id>_flash Build and upload FLASH-mode UF2"
	@echo "  make list_examples         List available program names"
	@echo "  make oled                  Alias for make build oled_i2c_log"
	@echo "  make oled_flash            Alias for make build oled_i2c_log_flash"
	@echo "  make clean     Remove build artifacts"
	@echo ""
	@echo "Config:"
	@echo "  PICO_FPC_DIR=$(PICO_FPC_DIR)"
	@echo "  FPC_RTL=$(FPC_RTL)"
	@echo "  ARM_TOOLCHAIN=$(ARM_TOOLCHAIN)"
	@echo "  PICO_MOUNT=$(PICO_MOUNT)"
	@echo "  UPLOAD_METHOD=$(UPLOAD_METHOD)"
	@echo "  FLASH_STARTUP=$(FLASH_STARTUP)"

ifneq ($(filter build upload,$(MAKECMDGOALS)),)
%:
	@:
endif
