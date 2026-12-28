$ErrorActionPreference = 'Stop'
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    if (-not (Test-Path work)) {
        vlib work
        if ($LASTEXITCODE -ne 0) {throw 'Cannot create simulation library'}
    }
    vlog -sv rtl/am_source.v rtl/iq_core.v rtl/iq_am.v rtl/touch_bus.v rtl/touch_panel.v rtl/controls.sv rtl/display.sv rtl/scope.sv sim/tb.sv sim/scope_tb.sv sim/demo_tb.sv
    if ($LASTEXITCODE -ne 0) {throw 'Verilog compilation failed'}
    vsim -batch -do "do sim/run.do" -l sim/demo.log work.demo_tb
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -Path sim/demo.log -Pattern 'PASS: demo' -Quiet)) {throw 'Demo test failed'}
    vsim -batch -do "do sim/run.do" -l sim/scope.log work.scope_tb
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -Path sim/scope.log -Pattern 'PASS: bounce' -Quiet)) {throw 'Scope test failed'}
    vsim -batch -do "do sim/run.do" -l sim/batch.log work.tb
    if ($LASTEXITCODE -ne 0 -or -not (Select-String -Path sim/batch.log -Pattern 'PASS: AM recovery' -Quiet)) {
        throw 'Simulation failed. See sim/batch.log'
    }
} finally {
    Pop-Location
}




