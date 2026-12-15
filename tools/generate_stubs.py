#!/usr/bin/env python3
"""Build position-independent x64 stubs and emit a C++ header (GNU as/binutils)."""
import pathlib, subprocess, tempfile, re, shutil
root=pathlib.Path(__file__).resolve().parents[1]
(root/'build').mkdir(exist_ok=True)
source=(root/'src/district_hashes.txt').read_text().splitlines()
hashes=[(line.split()[0], ' '.join(line.split()[1:])) for line in source if line.strip()]
assert len(hashes)==48 and len({h for h,n in hashes})==48
asm=['.intel_syntax noprefix','.text']
def emit(s): asm.extend(s.strip().splitlines())
def match(reg,label):
    for h,n in hashes: emit(f'cmp {reg}, 0x{h}\nje {label} # {n}')
emit('''stub_a:
    pushfq
    lock inc DWORD PTR [rip+a_hits]
    mov DWORD PTR [rip+a_hash], ebx
    popfq
    mov bpl, BYTE PTR [r15+0x10]
    and bpl, 1
    pushfq
    jz a_done
    lock inc DWORD PTR [rip+a_already]
    cmp DWORD PTR [rip+enabled], 0
    je a_done''')
match('ebx','a_match')
emit('''jmp a_done
a_match:
    lock inc DWORD PTR [rip+a_override]
    mov DWORD PTR [rip+a_matched], ebx
    xor bpl,bpl
a_done:
    popfq
    jmp QWORD PTR [rip+a_resume]
.p2align 4
stub_b:
    pushfq
    lock inc DWORD PTR [rip+b_hits]
    mov DWORD PTR [rip+b_hash], ecx
    cmp DWORD PTR [rip+enabled],0
    je b_vanilla_path
    test r15,r15
    jz b_vanilla_path
    test BYTE PTR [r15+0x10],1
    jz b_vanilla_path''')
match('ecx','b_match')
emit('''jmp b_vanilla_path
b_match:
    lock inc DWORD PTR [rip+b_skip]
    mov DWORD PTR [rip+b_skipped],ecx
    popfq
    mov eax,1
    ret
b_vanilla_path:
    lock inc DWORD PTR [rip+b_original]
    popfq
    jmp QWORD PTR [rip+setter]
.p2align 4
stub_c:
    jnz c_pass
    pushfq
    push rax
    lock inc DWORD PTR [rip+c_reject]
    mov eax,[rsi]
    mov DWORD PTR [rip+c_hash],eax
    pop rax
    popfq
    jmp QWORD PTR [rip+c_exit]
c_pass:
    jmp QWORD PTR [rip+c_resume]
.p2align 4
stub_d:
    pushfq
    lock inc DWORD PTR [rip+d_defer]
    mov eax,[rsi]
    mov DWORD PTR [rip+d_hash],eax
    popfq
    mov rax,QWORD PTR [rip+timer_ptr]
    mov eax,[rax]
    jmp QWORD PTR [rip+d_resume]
.p2align 4
stub_e:
    pushfq
    push rax
    lock inc DWORD PTR [rip+e_fallback]
    mov eax,[rsi]
    mov DWORD PTR [rip+e_hash],eax
    pop rax
    popfq
    mov DWORD PTR [rcx+0x13f8],0
    jmp QWORD PTR [rip+e_resume]
.org 0x1000,0xcc
''')
ptrs=['a_resume','setter','c_exit','c_resume','timer_ptr','d_resume','e_resume']
ctrs=['enabled','a_hits','a_already','a_override','a_hash','a_matched','b_hits','b_skip','b_original','b_hash','b_skipped','c_reject','c_hash','d_defer','d_hash','e_fallback','e_hash']
for n in ptrs: emit(f'{n}: .quad 0')
for n in ctrs: emit(f'{n}: .long 0')
(root/'src/stubs.S').write_text('\n'.join(asm)+'\n')
# Mark each interval with its transient stack depth. Mid-function entries need
# the game's unwind recipe as well as these extra pushes. B is a real callee.
marked=[]; regions=[]; depth=0; parent=True
for line in asm:
    if line.startswith('.org'): break
    if line.startswith('stub_'):
        depth=0; parent=line!='stub_b:'
    if line=='b_vanilla_path:': depth=8
    if line=='c_pass:': depth=0
    if line.endswith(':') and (line.startswith('stub_') or line in ['b_vanilla_path:', 'c_pass:']):
        label=f'unw_{len(regions)}'; marked.append(label+':'); regions.append((label,depth,parent))
    # CS is ignored for this memory operand in 64-bit mode. It deliberately
    # prevents Windows' epilogue recognizer treating an in-function transfer
    # as a tail call after the original frame had already been dismantled.
    # B is a real callee and its tail jump must retain normal epilogue semantics.
    if line.strip().startswith('jmp ') and (parent or 'QWORD PTR' not in line):
        marked.append('    .byte 0x2e')
    marked.append(line)
    op=line.strip()
    if op in ['pushfq','push rax','popfq','pop rax']:
        depth += 8 if op.startswith('push') else -8
        assert depth >= 0
        label=f'unw_{len(regions)}'; marked.append(label+':'); regions.append((label,depth,parent))
marked.append('unw_end:')
marked += asm[asm.index('.org 0x1000,0xcc'):]
(root/'src/stubs.S').write_text('\n'.join(marked)+'\n')
llvm = shutil.which('llvm-objcopy') is not None
objcopy='llvm-objcopy' if llvm else 'objcopy'
objdump='llvm-objdump' if llvm else 'objdump'
nm='llvm-nm' if llvm else 'nm'
with tempfile.TemporaryDirectory() as tmp:
    o=pathlib.Path(tmp)/'stubs.o'; b=pathlib.Path(tmp)/'stubs.bin'
    command=['clang','-c','-target','x86_64-unknown-linux-gnu'] if llvm else ['as','--64']
    subprocess.run(command+[str(root/'src/stubs.S'),'-o',str(o)],check=True)
    rel=subprocess.check_output([objdump,'-r',str(o)],text=True)
    assert 'R_X86_64' not in rel, rel
    subprocess.run([objcopy,'-O','binary','-j','.text',str(o),str(b)],check=True)
    blob=b.read_bytes(); syms={}
    for l in subprocess.check_output([nm,'-n',str(o)],text=True).splitlines():
        a,t,n=l.split(); syms[n]=int(a,16)
    assert len(blob)<=8192 and all(syms[n]<4096 for n in ['stub_a','stub_b','stub_c','stub_d','stub_e'])
    code=blob[:4096].rstrip(b'\xcc')
    h=['#pragma once','// Generated by tools/generate_stubs.py. Do not edit by hand.','namespace stub {']
    for n in ['stub_a','stub_b','stub_c','stub_d','stub_e']+ptrs+ctrs: h.append(f'inline constexpr unsigned {n} = 0x{syms[n]:x};')
    h+=['inline constexpr unsigned char code[] = {']
    for i in range(0,len(code),16): h.append('    '+', '.join(f'0x{x:02x}' for x in code[i:i+16])+',')
    h+=['};','struct UnwindRegion { unsigned begin, end, stack; bool parent; };',
        'inline constexpr UnwindRegion unwind_regions[] = {']
    for i,(label,stack,parent) in enumerate(regions):
        end=syms[regions[i+1][0]] if i+1<len(regions) else syms['unw_end']
        if end>syms[label]: h.append(f'    {{0x{syms[label]:x}, 0x{end:x}, {stack}, {str(parent).lower()}}},')
    disassembly=subprocess.check_output([objdump,'-d','-Mintel',str(o)],text=True)
    instructions=[int(m.group(1),16) for line in disassembly.splitlines()
                  if (m:=re.match(r'^\s*([0-9a-f]+):\s+[0-9a-f]{2}\s',line)) and int(m.group(1),16)<syms['unw_end']]
    h+=['};','inline constexpr unsigned instructions[] = {']
    for i in range(0,len(instructions),12): h.append('    '+', '.join(hex(v) for v in instructions[i:i+12])+',')
    h+=['};','} // namespace stub','']
    (root/'src/stubs_generated.hpp').write_text('\n'.join(h))
    (root/'build/stubs.bin').write_bytes(blob)
    (root/'build/stubs_disassembly.txt').write_text(disassembly)
    print(f'{len(hashes)} hashes, {len(code)} bytes executable code; {len(blob)} bytes total; no relocations.')
