SHELL := /bin/sh
BUILD ?= /tmp/paddle
RTL := $(sort $(wildcard boat/*.v))
IVERILOG ?= iverilog
YOSYS ?= yosys
VVP ?= vvp
CASE ?= 1
.PHONY: test synth demo
$(BUILD):
	mkdir -p "$@"
$(BUILD)/%.vvp: tests/%.v $(RTL) | $(BUILD)
	$(IVERILOG) -g2012 -s $* -o "$@" $(RTL) "$<"
test: $(BUILD)/edges.vvp $(BUILD)/regatta.vvp
	$(VVP) "$(BUILD)/edges.vvp"
	$(VVP) "$(BUILD)/regatta.vvp" +all
demo: $(BUILD)/regatta.vvp
	$(VVP) "$<" +case=$(CASE) +vcd="$(BUILD)/race.vcd"
synth: | $(BUILD)
	$(YOSYS) -Q -q -l "$(BUILD)/synthesis.log" -p 'read_verilog $(RTL); hierarchy -check -top trainer; proc; opt; select -assert-none t:$$dlatch t:$$adlatch; check -assert; synth -top trainer -flatten; check -assert; select -assert-none t:$$_DLATCH_*; stat; write_json $(BUILD)/trainer.json'
	tail -n 32 "$(BUILD)/synthesis.log"
