# Fluxo minimo: lint + compilacao + simulacao (VCS)
# Uso: source /Tools/synopsys-scripts/snps.sh && make
#      make tudo   roda tudo: lint + simulacao (VCS) de todos os TBs, sintese (DC) e Formality
#      make sim-<testbench>   roda so um testbench (ex.: make sim-tb_minisoc_aes_subbytes_shiftrows)
SHELL         := /bin/bash
.SHELLFLAGS   := -o pipefail -c
.RECIPEPREFIX := >

LOGS = docs/reports/logs

# Cada testbench em tb/<nome>.sv, com a lista de RTL que ele usa
AES_SRCS = $(wildcard rtl/minisoc_aes/*.sv)

TESTS = tb_add_round_key tb_minisoc_aes_subbytes_shiftrows tb_minisoc_aes_round \
        tb_minisoc_aes_key_exp tb_minisoc_aes_dp tb_minisoc_spi tb_minisoc_aes_top tb_minisoc_top
SRCS_tb_add_round_key                  = rtl/minisoc_aes/minisoc_aes_add_round_key.sv
SRCS_tb_minisoc_aes_subbytes_shiftrows = $(AES_SRCS)
SRCS_tb_minisoc_aes_round              = $(AES_SRCS)
SRCS_tb_minisoc_aes_key_exp            = $(AES_SRCS)
SRCS_tb_minisoc_aes_dp                 = $(AES_SRCS)
SRCS_tb_minisoc_spi                    = rtl/minisoc_spi/minisoc_spi.sv rtl/minisoc_pll/minisoc_pll_mock.sv
SRCS_tb_minisoc_aes_top                = $(AES_SRCS) rtl/minisoc_mem/minisoc_memory.sv
SRCS_tb_minisoc_top                    = $(AES_SRCS) rtl/minisoc_mem/minisoc_memory.sv \
                                         rtl/minisoc_spi/minisoc_spi.sv rtl/minisoc_pll/minisoc_pll_mock.sv rtl/minisoc_top.sv

VCS = vcs -full64 -sverilog -timescale=1ns/1ps

.PHONY: vectors fm-diag tudo all check-env lint sim semana02 semana03 semana04 semana05 semana06 semana07 syn fm clean
all: lint sim

check-env:
> @command -v vcs >/dev/null || { echo "ERRO: rode 'source /Tools/synopsys-scripts/snps.sh'"; exit 1; }

tudo: all syn fm
> @echo ">> TUDO OK: simulacao, sintese e Formality"

lint: $(TESTS:%=lint-%)
sim:  $(TESTS:%=sim-%)
> @echo ">> FLUXO OK"

semana02: lint-tb_minisoc_aes_subbytes_shiftrows sim-tb_minisoc_aes_subbytes_shiftrows
semana03: lint-tb_minisoc_aes_round sim-tb_minisoc_aes_round
semana04: lint-tb_minisoc_aes_key_exp sim-tb_minisoc_aes_key_exp lint-tb_minisoc_aes_dp sim-tb_minisoc_aes_dp
semana05: lint-tb_minisoc_spi sim-tb_minisoc_spi
semana06: lint-tb_minisoc_aes_top sim-tb_minisoc_aes_top
semana07: lint-tb_minisoc_top sim-tb_minisoc_top

# semana 8: sintese (Design Compiler), semana 9: equivalencia RTL x netlist (Formality)
syn:
> @command -v dc_shell >/dev/null || { echo "ERRO: dc_shell nao encontrado"; exit 1; }
> @mkdir -p syn/reports syn/results syn/logs
> dc_shell -f syn/run_dc.tcl | tee syn/logs/dc.log
> @! grep -q '^Error' syn/logs/dc.log || { echo "ERRO: dc_shell reportou Error (veja syn/logs/dc.log)"; exit 1; }

fm:
> @command -v fm_shell >/dev/null || { echo "ERRO: fm_shell nao encontrado"; exit 1; }
> @test -f syn/results/minisoc_top_netlist.v || { echo "ERRO: rode make syn antes"; exit 1; }
> @mkdir -p formal/reports formal/logs
> fm_shell -f formal/run_fm.tcl | tee formal/logs/fm.log
> @grep -q 'FORMALITY: SUCCEEDED' formal/logs/fm.log || { echo "ERRO: Formality falhou (veja formal/logs/fm.log)"; exit 1; }

lint-%: check-env
> @test -n "$(SRCS_$*)" || { echo "ERRO: nenhum RTL mapeado para $*"; exit 1; }
> @mkdir -p $(LOGS)
> $(VCS) +lint=all,noVCDE -top $* $(SRCS_$*) tb/$*.sv -o lint_simv_$* | tee $(LOGS)/$*_lint.log

sim-%: check-env
> @test -n "$(SRCS_$*)" || { echo "ERRO: nenhum RTL mapeado para $*"; exit 1; }
> @mkdir -p $(LOGS)
> $(VCS) -top $* $(SRCS_$*) tb/$*.sv -o simv_$* | tee $(LOGS)/$*_compile.log
> ./simv_$* -no_save | tee $(LOGS)/$*_sim.log
> @grep -q "TEST PASSED" $(LOGS)/$*_sim.log

# modelo de referencia em Python: gera tb/vectors/aes_top.hex (ja versionado)
vectors:
> python3 tb/ref/aes_ref.py

# semana 9, exercicio de diagnostico: injeta um erro no RTL (CTR soma 2) e roda o Formality
fm-diag:
> @test -f syn/results/minisoc_top_netlist.v || { echo "ERRO: rode make syn antes"; exit 1; }
> @mkdir -p formal/diag formal/reports/diag formal/logs
> sed "s/ctr_q <= ctr_q + 64'd1;/ctr_q <= ctr_q + 64'd2;   \/\/ ERRO DE PROPOSITO (fm-diag)/" \
>   rtl/minisoc_aes/minisoc_aes_top.sv > formal/diag/minisoc_aes_top.sv
> @grep -q "ERRO DE PROPOSITO" formal/diag/minisoc_aes_top.sv || { echo "ERRO: sed nao achou a linha do contador"; exit 1; }
> fm_shell -f formal/run_fm_diag.tcl | tee formal/logs/fm_diag.log

clean:
> rm -rf simv* lint_simv* csrc ucli.key *.vpd *.fsdb WORK FM_WORK* fm_shell_command*.log formality*.log command.log default.svf