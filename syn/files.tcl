# RTL lido pela sintese e pelo Formality (PLL e memoria entram como caixa-preta)
set RTL_FILES [list \
  rtl/minisoc_aes/minisoc_aes_sbox.sv \
  rtl/minisoc_aes/minisoc_aes_inv_sbox.sv \
  rtl/minisoc_aes/minisoc_aes_sub_bytes.sv \
  rtl/minisoc_aes/minisoc_aes_inv_sub_bytes.sv \
  rtl/minisoc_aes/minisoc_aes_shift_rows.sv \
  rtl/minisoc_aes/minisoc_aes_inv_shift_rows.sv \
  rtl/minisoc_aes/minisoc_aes_mix_columns.sv \
  rtl/minisoc_aes/minisoc_aes_inv_mix_columns.sv \
  rtl/minisoc_aes/minisoc_aes_add_round_key.sv \
  rtl/minisoc_aes/minisoc_aes_key_exp.sv \
  rtl/minisoc_aes/minisoc_aes_dp.sv \
  rtl/minisoc_aes/minisoc_aes_top.sv \
  rtl/minisoc_spi/minisoc_spi.sv \
  syn/bb/minisoc_bb.sv \
  rtl/minisoc_top.sv \
]
set TOP minisoc_top
set LIB_DIR  /Tools/PDK/SAED32/EDK_Digital/lib/stdcell_rvt/db_nldm
set LIB_NAME saed32rvt_tt1p05v25c.db
