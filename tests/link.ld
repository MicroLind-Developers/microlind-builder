/* Code in ROM at $E000, data in RAM at $C000. */
SECTIONS
{
  . = 0xE000;
  .text : { *(.text) *(.rodata) }
  . = 0xC000;
  .data : { *(.data) }
  .bss (NOLOAD) : { *(.bss) }
}
