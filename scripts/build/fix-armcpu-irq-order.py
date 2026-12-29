#!/usr/bin/env python3
"""Install CPU 0's interrupt handler before ml_processor_register() in ArmCpu.cpp. Usage: fix-armcpu-irq-order.py FILE

Same change as patches/0002-armcpu-irq-init-order.patch of brucekomike/hackintosh-sfa14-x1e, without the parts that
Snapdragon-Hackintosh's own ArmCpu-x1e-16cpus.patch already makes (they made that patch fail after prepare-tree.sh).
Without it the kernel panics early at boot (_sleh_irq). Safe to run again; stops without writing if the code differs.
"""
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
s = path.read_bytes().decode()
REG = re.compile(r'  perfmon_interrupt_handler_func pmi = nullptr;\n'
                 r'  kern_return_t status = ml_processor_register \(&info, &machProcessor, &ipi_handler, &pmi\);\n'
                 r'  if \(status != KERN_SUCCESS\) \{ panic \("ArmCpu: CPU %u registration failed: %d", logicalId, status\); \}\n')
DONE, CTRL = '  armcpu_registered = 1;\n', '  gController = controller;\n'
hits = list(REG.finditer(s))
if len(hits) != 1 or s.count(DONE) != 1 or s.count(CTRL) != 1:
    sys.exit(f"{path}: unexpected code (register {len(hits)}, done {s.count(DONE)}, controller {s.count(CTRL)}); nothing changed")
if hits[0].start() > s.index(CTRL):
    print(f"{path}: already fixed")
    sys.exit(0)
if 'enableCPUInterrupt' not in s[hits[0].end():s.index(CTRL)]:
    sys.exit(f"{path}: the interrupt handler is not installed before gController; nothing changed")
block = hits[0].group(0)
s = s.replace(block, '', 1).replace(DONE, '', 1)
s = s.replace(CTRL, CTRL + '  // ml_processor_register() boots the processor (initCPU, GIC, timer): the handler above must be installed first.\n' + block + DONE, 1)
path.write_bytes(s.encode())
print(f"{path}: fixed")
