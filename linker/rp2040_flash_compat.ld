/* RP2040 flash linker script with compatibility aliases for FPC generated scripts.
 *
 * FPC's embedded linker response may still refer to a lowercase `ram` region.
 * Define both uppercase and lowercase names to keep ld quiet while preserving
 * the intended FLASH/XIP layout.
 */

MEMORY
{
    FLASH (rx)  : ORIGIN = 0x10000000, LENGTH = 2M
    flash (rx)  : ORIGIN = 0x10000000, LENGTH = 2M
    RAM   (rwx) : ORIGIN = 0x20000000, LENGTH = 264K
    ram   (rwx) : ORIGIN = 0x20000000, LENGTH = 264K
}

ENTRY(_reset_handler)

SECTIONS
{
    .boot2 : {
        __boot2_start = .;
        KEEP(*(.boot2))
        __boot2_end = .;
    } > FLASH

    ASSERT(__boot2_end - __boot2_start == 256, "Boot2 must be exactly 256 bytes")

    .text : ALIGN(4) {
        __text_start = .;
        KEEP(*(.vectors))
        KEEP(*(.init .init.*))
        *(.text)
        *(.text.*)
        *(.text.n_*)
        *(.rodata)
        *(.rodata.*)
        . = ALIGN(4);
        __text_end = .;
    } > FLASH

    .data : ALIGN(4) {
        __data_start = .;
        *(.data)
        *(.data.*)
        KEEP(*(.fpc .fpc.n_version .fpc.n_links))
        . = ALIGN(4);
        __data_end = .;
    } > RAM AT> FLASH

    __data_source = LOADADDR(.data);

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.bss)
        *(.bss.*)
        *(COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > RAM

    .stack (NOLOAD) : {
        . = ALIGN(8);
        __StackBottom = .;
        . = . + 4K;
        __StackTop = .;
    } > RAM

    _end = .;
}